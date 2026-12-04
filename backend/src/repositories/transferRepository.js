const { withTransaction } = require('../config/db');
const ApiError = require('../utils/ApiError');
const { toDateOnly } = require('../utils/dates');
const periodRepository = require('./periodRepository');
const { toTransaction } = require('./transactionRepository');
const { toWallet } = require('./walletRepository');

/**
 * Transfert entre deux comptes du MÊME utilisateur.
 *
 * Écriture strictement atomique : une paire de transactions liées
 * (`transfer_out` côté source, `transfer_in` côté destination) partage le même
 * `transfer_id`. Elle n'est JAMAIS comptée comme revenu ni comme dépense :
 * seul le solde des deux comptes change.
 *
 * Le paramètre `transferId` (UUID fourni par le client) rend l'opération
 * idempotente : rejouer la même requête ne crée pas de second transfert.
 */
async function createTransfer({
  userId,
  fromWalletId,
  toWalletId,
  amount,
  description,
  date,
  time,
  transferId,
}) {
  if (fromWalletId === toWalletId) {
    throw ApiError.validation('Choisis deux comptes différents pour un transfert', {
      field: 'toWalletId',
    });
  }
  if (!Number.isInteger(amount) || amount <= 0) {
    throw ApiError.validation('Le montant du transfert doit être un entier positif', {
      field: 'amount',
    });
  }

  return withTransaction(async (client) => {
    // Verrouillage déterministe (ordre des identifiants) pour éviter tout interblocage.
    const ids = [fromWalletId, toWalletId].sort();
    const locked = await client.query(
      'SELECT * FROM wallets WHERE id = ANY($1::uuid[]) ORDER BY id FOR UPDATE',
      [ids]
    );
    if (locked.rows.length !== 2) {
      throw ApiError.notFound('Compte introuvable');
    }
    const fromRow = locked.rows.find((r) => r.id === fromWalletId);
    const toRow = locked.rows.find((r) => r.id === toWalletId);
    if (fromRow.user_id !== userId || toRow.user_id !== userId) {
      throw ApiError.forbidden('Ces comptes ne t’appartiennent pas');
    }
    if (fromRow.currency !== toRow.currency) {
      throw ApiError.validation(
        'Un transfert direct exige deux comptes dans la même devise',
        { field: 'toWalletId' }
      );
    }

    // Rejeu idempotent : on renvoie le transfert déjà enregistré.
    if (transferId) {
      const existing = await client.query(
        'SELECT * FROM transactions WHERE transfer_id = $1 ORDER BY type DESC',
        [transferId]
      );
      if (existing.rows.length > 0) {
        return {
          transferId,
          transactions: existing.rows.map(toTransaction),
          fromWallet: toWallet(fromRow),
          toWallet: toWallet(toRow),
          idempotent: true,
        };
      }
    }

    const available = Number(fromRow.balance) - Number(fromRow.savings_amount || 0);
    if (amount > available) {
      throw ApiError.conflict(
        'BALANCE_INSUFFICIENT',
        'Solde disponible insuffisant pour ce transfert',
        { available, requested: amount }
      );
    }

    const fromPeriod = await periodRepository.ensureActiveWithClient(client, fromRow);
    const toPeriod = await periodRepository.ensureActiveWithClient(client, toRow);
    const effectiveTransferId = transferId || null;

    const outRes = await client.query(
      `INSERT INTO transactions
         (wallet_id, period_id, type, amount, category, description, date, time,
          payment_method, client_id, transfer_id, counterpart_wallet_id)
       VALUES ($1, $2, 'transfer_out', $3, 'Transfert', $4, $5, $6, 'Virement', $7, $8, $9)
       RETURNING *`,
      [
        fromWalletId,
        fromPeriod.id,
        amount,
        description || null,
        date,
        time,
        transferId ? `${transferId}_out` : null,
        effectiveTransferId,
        toWalletId,
      ]
    );
    const inRes = await client.query(
      `INSERT INTO transactions
         (wallet_id, period_id, type, amount, category, description, date, time,
          payment_method, client_id, transfer_id, counterpart_wallet_id)
       VALUES ($1, $2, 'transfer_in', $3, 'Transfert', $4, $5, $6, 'Virement', $7, $8, $9)
       RETURNING *`,
      [
        toWalletId,
        toPeriod.id,
        amount,
        description || null,
        date,
        time,
        transferId ? `${transferId}_in` : null,
        effectiveTransferId,
        fromWalletId,
      ]
    );

    const fromUpdated = await client.query(
      'UPDATE wallets SET balance = balance - $2::bigint, updated_at = now() WHERE id = $1 RETURNING *',
      [fromWalletId, amount]
    );
    const toUpdated = await client.query(
      'UPDATE wallets SET balance = balance + $2::bigint, updated_at = now() WHERE id = $1 RETURNING *',
      [toWalletId, amount]
    );

    return {
      transferId: effectiveTransferId,
      transactions: [toTransaction(outRes.rows[0]), toTransaction(inRes.rows[0])],
      fromWallet: toWallet(fromUpdated.rows[0]),
      toWallet: toWallet(toUpdated.rows[0]),
      idempotent: false,
    };
  });
}

/**
 * Supprime un transfert et sa contrepartie, en restituant les soldes.
 * L'identifiant fourni peut être l'id d'une des deux écritures.
 */
async function deleteTransfer({ userId, txId }) {
  return withTransaction(async (client) => {
    const first = await client.query(
      'SELECT * FROM transactions WHERE id = $1 LIMIT 1',
      [txId]
    );
    if (!first.rows[0]) throw ApiError.notFound('Transfert introuvable');
    const tx = first.rows[0];
    if (tx.type !== 'transfer_out' && tx.type !== 'transfer_in') {
      throw ApiError.validation('Cette opération n’est pas un transfert');
    }

    const wallets = await client.query(
      'SELECT * FROM wallets WHERE id = ANY($1::uuid[]) ORDER BY id FOR UPDATE',
      [[tx.wallet_id, tx.counterpart_wallet_id]]
    );
    const owner = wallets.rows.find((w) => w.id === tx.wallet_id);
    if (!owner || owner.user_id !== userId) {
      throw ApiError.forbidden('Ce transfert ne t’appartient pas');
    }

    let rows;
    if (tx.transfer_id) {
      const res = await client.query(
        'SELECT * FROM transactions WHERE transfer_id = $1 FOR UPDATE',
        [tx.transfer_id]
      );
      rows = res.rows;
    } else {
      rows = [tx];
    }

    for (const row of rows) {
      const delta = row.type === 'transfer_out' ? Number(row.amount) : -Number(row.amount);
      await client.query(
        'UPDATE wallets SET balance = balance + $2::bigint, updated_at = now() WHERE id = $1',
        [row.wallet_id, delta]
      );
    }
    if (tx.transfer_id) {
      await client.query('DELETE FROM transactions WHERE transfer_id = $1', [tx.transfer_id]);
    } else {
      await client.query('DELETE FROM transactions WHERE id = $1', [txId]);
    }

    const refreshed = await client.query(
      'SELECT * FROM wallets WHERE id = ANY($1::uuid[])',
      [[tx.wallet_id, tx.counterpart_wallet_id]]
    );
    return {
      deleted: true,
      wallets: refreshed.rows.map(toWallet),
    };
  });
}

module.exports = { createTransfer, deleteTransfer };
