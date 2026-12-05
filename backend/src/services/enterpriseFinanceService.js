const db = require('../config/db');
const ApiError = require('../utils/ApiError');

/**
 * Financier de l'espace entreprise : comptes professionnels et transactions
 * (revenus / dépenses). Toutes les requêtes sont rattachées au profil
 * d'entreprise résolu depuis l'utilisateur connecté — aucune donnée de
 * l'espace personnel n'est lue ni écrite ici (tables dédiées, isolation
 * stricte par profile_id).
 *
 * Règles d'argent :
 * - montants en BIGINT entiers (jamais de flottants) ;
 * - le solde d'un compte ne passe jamais sous zéro (409 INSUFFICIENT_BALANCE) ;
 * - toute mutation de transaction ou de compte se fait dans une transaction
 *   PostgreSQL (withTransaction) avec verrouillage des lignes concernées.
 */
const TYPES = new Set(['income', 'expense']);
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DEFAULT_ACCOUNT_NAME = 'Caisse principale';

// ---------------------------------------------------------------- validation

function text(value, max, field, required = false) {
  const result = String(value ?? '').trim();
  if (required && !result) throw ApiError.validation(`${field} est requis`);
  if (result.length > max) throw ApiError.validation(`${field} est trop long`);
  return result;
}

function integer(value, field, min = 0, max = 1_000_000_000_000) {
  const number = Number(value);
  if (!Number.isSafeInteger(number) || number < min || number > max) {
    throw ApiError.validation(`${field} doit être un entier valide`);
  }
  return number;
}

function date(value, field, required = false) {
  if (!value && !required) return null;
  const result = String(value ?? '');
  const parsed = new Date(`${result}T00:00:00Z`);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(result) || Number.isNaN(parsed.valueOf())
      || parsed.toISOString().slice(0, 10) !== result) {
    throw ApiError.validation(`${field} doit être une date valide au format AAAA-MM-JJ`);
  }
  return result;
}

function uuid(value, field) {
  const result = String(value ?? '');
  if (!UUID_RE.test(result)) throw ApiError.validation(`${field} est invalide`);
  return result;
}

function type(value) {
  const result = String(value ?? '');
  if (!TYPES.has(result)) throw ApiError.validation("Type invalide ('income' ou 'expense')");
  return result;
}

/** Compte : nom requis, montant initial entier ≥ 0. */
function normalizeAccountInput(input = {}) {
  return {
    name: text(input.name, 100, 'Nom du compte', true),
    initialAmount: input.initialAmount === undefined || input.initialAmount === null || input.initialAmount === ''
      ? 0
      : integer(input.initialAmount, 'Montant initial'),
  };
}

/** Transaction complète : compte, type, montant, libellé, dates. */
function normalizeTransactionInput(input = {}) {
  return {
    accountId: uuid(input.accountId, 'Compte'),
    type: type(input.type),
    amount: integer(input.amount, 'Montant', 1),
    label: text(input.label, 180, 'Libellé', true),
    category: text(input.category, 80, 'Catégorie'),
    occurredOn: date(input.occurredOn, 'Date'),
    documentId: input.documentId === undefined || input.documentId === null || input.documentId === ''
      ? null
      : uuid(input.documentId, 'Document'),
  };
}

/** Patch partiel : seuls les champs fournis sont validés et appliqués. */
function normalizeTransactionPatch(input = {}) {
  const patch = {};
  if (input.accountId !== undefined) patch.accountId = uuid(input.accountId, 'Compte');
  if (input.type !== undefined) patch.type = type(input.type);
  if (input.amount !== undefined) patch.amount = integer(input.amount, 'Montant', 1);
  if (input.label !== undefined) patch.label = text(input.label, 180, 'Libellé', true);
  if (input.category !== undefined) patch.category = text(input.category, 80, 'Catégorie');
  if (input.occurredOn !== undefined) patch.occurredOn = date(input.occurredOn, 'Date', true);
  if (input.documentId !== undefined) {
    patch.documentId = input.documentId === null || input.documentId === ''
      ? null
      : uuid(input.documentId, 'Document');
  }
  return patch;
}

/** Patch de compte : renommage seul. */
function normalizeAccountPatch(input = {}) {
  const patch = {};
  if (input.name !== undefined) patch.name = text(input.name, 100, 'Nom du compte', true);
  return patch;
}

// --------------------------------------------------------------------- DTOs

function toDateOnly(value) {
  if (!value) return null;
  return new Date(value).toISOString().slice(0, 10);
}

function accountDto(row) {
  return {
    id: row.id,
    name: row.name,
    initialAmount: Number(row.initial_amount),
    balance: Number(row.balance),
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function transactionDto(row) {
  return {
    id: row.id,
    accountId: row.account_id,
    type: row.type,
    amountXof: Number(row.amount_xof),
    label: row.label,
    category: row.category || '',
    occurredOn: toDateOnly(row.occurred_on),
    documentId: row.document_id || null,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

// ------------------------------------------------------------------ accès

/** Profil d'entreprise de l'utilisateur (409 s'il n'existe pas encore). */
async function requireProfile(userId, client = db, lock = false) {
  const { rows } = await client.query(
    `SELECT * FROM enterprise_profiles WHERE id = $1 OR user_id = $1 ORDER BY (id = $1) DESC LIMIT 1${lock ? ' FOR UPDATE' : ''}`,
    [userId],
  );
  if (!rows[0]) {
    throw ApiError.conflict('ENTERPRISE_PROFILE_REQUIRED', "Complète d'abord le profil de ton entreprise");
  }
  return rows[0];
}

/** Compte appartenant au profil (verrouillé si en transaction). */
async function requireAccount(profileId, accountId, client, lock = false) {
  const { rows } = await client.query(
    `SELECT * FROM enterprise_accounts WHERE id = $1 AND profile_id = $2${lock ? ' FOR UPDATE' : ''}`,
    [accountId, profileId],
  );
  if (!rows[0]) throw ApiError.notFound('Compte introuvable');
  return rows[0];
}

/**
 * Applique un delta au solde du compte, en refusant tout solde négatif.
 * L'account doit déjà être verrouillé (FOR UPDATE) par l'appelant.
 */
async function applyBalance(client, accountId, delta) {
  const { rows } = await client.query(
    `UPDATE enterprise_accounts
        SET balance = balance + $1, updated_at = now()
      WHERE id = $2 AND balance + $1 >= 0
      RETURNING *`,
    [delta, accountId],
  );
  if (!rows[0]) {
    throw ApiError.conflict('INSUFFICIENT_BALANCE', 'Solde insuffisant sur ce compte');
  }
  return rows[0];
}

async function requireDocument(profileId, documentId, client) {
  if (!documentId) return null;
  const { rows } = await client.query(
    'SELECT id FROM enterprise_documents WHERE id = $1 AND profile_id = $2',
    [documentId, profileId],
  );
  if (!rows[0]) throw ApiError.notFound('Document introuvable');
  return documentId;
}

// ---------------------------------------------------------------- comptes

async function listAccounts(userId) {
  return db.withTransaction(async (client) => {
    // Verrou du profil : la création du compte par défaut est sérialisée.
    const profile = await requireProfile(userId, client, true);
    const { rows } = await client.query(
      'SELECT * FROM enterprise_accounts WHERE profile_id = $1 ORDER BY created_at ASC, name ASC',
      [profile.id],
    );
    if (rows.length > 0) return rows.map(accountDto);

    // Premier accès : un compte par défaut (miroir du portefeuille personnel).
    const inserted = await client.query(
      `INSERT INTO enterprise_accounts (profile_id, name)
       VALUES ($1, $2)
       RETURNING *`,
      [profile.id, DEFAULT_ACCOUNT_NAME],
    );
    return [accountDto(inserted.rows[0])];
  });
}

async function createAccount(userId, input) {
  const data = normalizeAccountInput(input);
  return db.withTransaction(async (client) => {
    const profile = await requireProfile(userId, client, true);
    const { rows } = await client.query(
      `INSERT INTO enterprise_accounts (profile_id, name, initial_amount, balance)
       VALUES ($1, $2, $3, $3)
       RETURNING *`,
      [profile.id, data.name, data.initialAmount],
    );
    return accountDto(rows[0]);
  });
}

async function updateAccount(userId, id, input) {
  const patch = normalizeAccountPatch(input);
  return db.withTransaction(async (client) => {
    const profile = await requireProfile(userId, client, true);
    await requireAccount(profile.id, uuid(id, 'Compte'), client, true);
    if (Object.keys(patch).length === 0) {
      throw ApiError.validation('Aucune modification fournie');
    }
    const { rows } = await client.query(
      `UPDATE enterprise_accounts
          SET name = COALESCE($1, name), updated_at = now()
        WHERE id = $2 AND profile_id = $3
        RETURNING *`,
      [patch.name ?? null, id, profile.id],
    );
    return accountDto(rows[0]);
  });
}

async function deleteAccount(userId, id) {
  return db.withTransaction(async (client) => {
    const profile = await requireProfile(userId, client, true);
    await requireAccount(profile.id, uuid(id, 'Compte'), client, true);
    const { rows } = await client.query(
      'SELECT count(*)::int AS n FROM enterprise_transactions WHERE account_id = $1',
      [id],
    );
    if (Number(rows[0].n) > 0) {
      throw ApiError.conflict(
        'ACCOUNT_NOT_EMPTY',
        'Impossible de supprimer un compte qui contient des transactions',
      );
    }
    await client.query('DELETE FROM enterprise_accounts WHERE id = $1', [id]);
    return { deleted: true };
  });
}

// ----------------------------------------------------------- transactions

function buildFilters(profileId, query = {}) {
  const params = [profileId];
  const where = ['t.profile_id = $1'];
  if (query.accountId !== undefined && query.accountId !== '') {
    params.push(uuid(query.accountId, 'Compte'));
    where.push(`t.account_id = $${params.length}`);
  }
  if (query.type !== undefined && query.type !== '') {
    params.push(type(query.type));
    where.push(`t.type = $${params.length}`);
  }
  if (query.from) {
    params.push(date(query.from, 'Date de début', true));
    where.push(`t.occurred_on >= $${params.length}`);
  }
  if (query.to) {
    params.push(date(query.to, 'Date de fin', true));
    where.push(`t.occurred_on <= $${params.length}`);
  }
  return { where: where.join(' AND '), params };
}

async function listTransactions(userId, query = {}) {
  const profile = await requireProfile(userId);
  const limit = query.limit === undefined ? 50 : integer(query.limit, 'Limit', 1, 200);
  const offset = query.offset === undefined ? 0 : integer(query.offset, 'Offset', 0, 100_000);
  const { where, params } = buildFilters(profile.id, query);

  const list = await db.query(
    `SELECT t.* FROM enterprise_transactions t
      WHERE ${where}
      ORDER BY t.occurred_on DESC, t.created_at DESC
      LIMIT $${params.length + 1} OFFSET $${params.length + 2}`,
    [...params, limit, offset],
  );
  const agg = await db.query(
    `SELECT count(*)::int AS count,
            COALESCE(SUM(CASE WHEN t.type = 'income' THEN t.amount_xof ELSE 0 END), 0) AS income,
            COALESCE(SUM(CASE WHEN t.type = 'expense' THEN t.amount_xof ELSE 0 END), 0) AS expense
       FROM enterprise_transactions t
      WHERE ${where}`,
    params,
  );
  return {
    transactions: list.rows.map(transactionDto),
    summary: {
      count: Number(agg.rows[0].count),
      incomeXof: Number(agg.rows[0].income),
      expenseXof: Number(agg.rows[0].expense),
    },
  };
}

async function createTransaction(userId, input) {
  const data = normalizeTransactionInput(input);
  return db.withTransaction(async (client) => {
    const profile = await requireProfile(userId, client, true);
    await requireAccount(profile.id, data.accountId, client, true);
    await requireDocument(profile.id, data.documentId, client);
    // Revenu : +montant ; dépense : −montant (plafonné à zéro par applyBalance).
    const delta = data.type === 'income' ? data.amount : -data.amount;
    await applyBalance(client, data.accountId, delta);
    const { rows } = await client.query(
      `INSERT INTO enterprise_transactions
        (profile_id, account_id, type, amount_xof, label, category, occurred_on, document_id)
       VALUES ($1, $2, $3, $4, $5, $6, COALESCE($7::date, CURRENT_DATE), $8)
       RETURNING *`,
      [profile.id, data.accountId, data.type, data.amount, data.label,
       data.category, data.occurredOn, data.documentId],
    );
    return transactionDto(rows[0]);
  });
}

async function updateTransaction(userId, id, input) {
  const patch = normalizeTransactionPatch(input);
  return db.withTransaction(async (client) => {
    const profile = await requireProfile(userId, client, true);
    const txId = uuid(id, 'Transaction');
    const { rows } = await client.query(
      'SELECT * FROM enterprise_transactions WHERE id = $1 AND profile_id = $2 FOR UPDATE',
      [txId, profile.id],
    );
    if (!rows[0]) throw ApiError.notFound('Transaction introuvable');
    const current = rows[0];

    // Valeurs finales = état actuel + patch.
    const next = {
      accountId: patch.accountId ?? current.account_id,
      type: patch.type ?? current.type,
      amount: patch.amount ?? Number(current.amount_xof),
      label: patch.label ?? current.label,
      category: patch.category ?? current.category,
      occurredOn: patch.occurredOn ?? toDateOnly(current.occurred_on),
      documentId: patch.documentId !== undefined ? patch.documentId : (current.document_id || null),
    };
    await requireDocument(profile.id, next.documentId, client);

    // Verrouille les deux comptes (dans l'ordre des ids pour éviter les
    // deadlocks) avant de modifier les soldes.
    const lockIds = [current.account_id, next.accountId].sort();
    for (const accountId of lockIds) {
      await requireAccount(profile.id, accountId, client, true);
    }

    // Annule l'effet de l'ancien état, puis applique le nouveau.
    const oldDelta = current.type === 'income' ? Number(current.amount_xof) : -Number(current.amount_xof);
    await applyBalance(client, current.account_id, -oldDelta);
    const newDelta = next.type === 'income' ? next.amount : -next.amount;
    await applyBalance(client, next.accountId, newDelta);

    const { rows: updated } = await client.query(
      `UPDATE enterprise_transactions
          SET account_id = $1, type = $2, amount_xof = $3, label = $4,
              category = $5, occurred_on = $6, document_id = $7, updated_at = now()
        WHERE id = $8 AND profile_id = $9
        RETURNING *`,
      [next.accountId, next.type, next.amount, next.label,
       next.category, next.occurredOn, next.documentId, txId, profile.id],
    );
    return transactionDto(updated[0]);
  });
}

async function deleteTransaction(userId, id) {
  return db.withTransaction(async (client) => {
    const profile = await requireProfile(userId, client, true);
    const txId = uuid(id, 'Transaction');
    const { rows } = await client.query(
      'SELECT * FROM enterprise_transactions WHERE id = $1 AND profile_id = $2 FOR UPDATE',
      [txId, profile.id],
    );
    if (!rows[0]) throw ApiError.notFound('Transaction introuvable');
    const current = rows[0];

    await requireAccount(profile.id, current.account_id, client, true);
    // Inverse l'opération (un revenu retiré diminue le solde — refusé s'il
    // passerait sous zéro, la donnée reste alors cohérente).
    const delta = current.type === 'income' ? -Number(current.amount_xof) : Number(current.amount_xof);
    await applyBalance(client, current.account_id, delta);
    await client.query('DELETE FROM enterprise_transactions WHERE id = $1', [txId]);
    return { deleted: true };
  });
}

// ---------------------------------------------------------------- résumé

async function summary(userId) {
  const profile = await requireProfile(userId);
  const accounts = await db.query(
    `SELECT count(*)::int AS count, COALESCE(SUM(balance), 0) AS balance
       FROM enterprise_accounts WHERE profile_id = $1`,
    [profile.id],
  );
  const transactions = await db.query(
    `SELECT count(*)::int AS count,
            COALESCE(SUM(CASE WHEN type = 'income' THEN amount_xof ELSE 0 END), 0) AS income,
            COALESCE(SUM(CASE WHEN type = 'expense' THEN amount_xof ELSE 0 END), 0) AS expense
       FROM enterprise_transactions WHERE profile_id = $1`,
    [profile.id],
  );
  const income = Number(transactions.rows[0].income);
  const expense = Number(transactions.rows[0].expense);
  return {
    accountsCount: Number(accounts.rows[0].count),
    balanceXof: Number(accounts.rows[0].balance),
    incomeXof: income,
    expenseXof: expense,
    netXof: income - expense,
    transactionsCount: Number(transactions.rows[0].count),
  };
}

module.exports = {
  listAccounts,
  createAccount,
  updateAccount,
  deleteAccount,
  listTransactions,
  createTransaction,
  updateTransaction,
  deleteTransaction,
  summary,
  // Exported for focused unit coverage of the validation rules.
  normalizeAccountInput,
  normalizeTransactionInput,
  normalizeTransactionPatch,
  normalizeAccountPatch,
};
