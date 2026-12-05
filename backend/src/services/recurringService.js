const db = require('../config/db');
const ApiError = require('../utils/ApiError');
const walletService = require('./walletService');
const transactionService = require('./transactionService');
const categoryRepository = require('../repositories/categoryRepository');

const TYPES = new Set(['expense', 'income']);
const FREQUENCIES = new Set(['daily', 'weekly', 'monthly', 'yearly']);
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

function validDate(value, field, optional = false) {
  if ((value === undefined || value === null || value === '') && optional) return null;
  const date = String(value ?? '');
  const parsed = new Date(`${date}T00:00:00.000Z`);
  if (!DATE_RE.test(date) || Number.isNaN(parsed.valueOf()) || parsed.toISOString().slice(0, 10) !== date) {
    throw ApiError.validation(`${field} doit être une date valide au format AAAA-MM-JJ`);
  }
  return date;
}

function dto(row) {
  const nextRunDate = new Date(row.next_run_date).toISOString().slice(0, 10);
  return {
    id: row.id,
    walletId: row.wallet_id,
    type: row.type,
    amount: Number(row.amount),
    category: row.category,
    categoryId: row.category_id,
    description: row.description,
    paymentMethod: row.payment_method,
    frequency: row.frequency,
    nextRunDate,
    endDate: row.end_date ? new Date(row.end_date).toISOString().slice(0, 10) : null,
    autoCreate: false,
    lastRunDate: row.last_run_date ? new Date(row.last_run_date).toISOString().slice(0, 10) : null,
    active: row.active,
    due: nextRunDate <= new Date().toISOString().slice(0, 10),
  };
}

function normalize(body = {}) {
  const type = String(body.type ?? '');
  if (!TYPES.has(type)) throw ApiError.validation("Type invalide ('expense' ou 'income')");
  const amount = Number(body.amount);
  if (!Number.isSafeInteger(amount) || amount <= 0) throw ApiError.validation('Montant invalide');
  const frequency = String(body.frequency ?? '');
  if (!FREQUENCIES.has(frequency)) throw ApiError.validation('Fréquence invalide');
  const categoryId = body.categoryId == null || body.categoryId === '' ? null : String(body.categoryId);
  if (categoryId && !/^[0-9a-f-]{36}$/i.test(categoryId)) throw ApiError.validation('Identifiant de catégorie invalide');
  const category = String(body.category ?? '').trim();
  if (!categoryId && (!category || category.length > 30)) throw ApiError.validation('Catégorie requise (30 caractères maximum)');
  const description = String(body.description ?? '').trim().slice(0, 200) || null;
  const paymentMethod = String(body.paymentMethod ?? '').trim().slice(0, 30) || null;
  return {
    type, amount, categoryId, category, description, paymentMethod, frequency,
    nextRunDate: validDate(body.nextRunDate, 'Prochaine échéance'),
    endDate: validDate(body.endDate, 'Date de fin', true),
  };
}

async function list(uid, walletId) {
  await walletService.getWallet(uid, walletId);
  const { rows } = await db.query(
    `SELECT * FROM recurring_operations
      WHERE user_id = $1 AND wallet_id = $2 AND active = TRUE
      ORDER BY next_run_date ASC, created_at ASC`,
    [uid, walletId],
  );
  return { operations: rows.map(dto) };
}

async function create(uid, walletId, body) {
  await walletService.getWallet(uid, walletId);
  const input = normalize(body);
  if (input.endDate && input.endDate < input.nextRunDate) {
    throw ApiError.validation('La date de fin doit être égale ou postérieure à la prochaine échéance');
  }
  const category = await categoryRepository.resolve(uid, input.type, {
    categoryId: input.categoryId,
    category: input.category,
  });
  const { rows } = await db.query(
    `INSERT INTO recurring_operations
      (user_id, wallet_id, type, amount, category, category_id, description,
       payment_method, frequency, next_run_date, end_date)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)
     RETURNING *`,
    [uid, walletId, input.type, input.amount, category.name, category.id,
      input.description, input.paymentMethod, input.frequency, input.nextRunDate, input.endDate],
  );
  return { operation: dto(rows[0]) };
}

async function remove(uid, walletId, operationId) {
  await walletService.getWallet(uid, walletId);
  const { rowCount } = await db.query(
    `DELETE FROM recurring_operations
      WHERE id = $1 AND user_id = $2 AND wallet_id = $3`,
    [operationId, uid, walletId],
  );
  if (!rowCount) throw ApiError.notFound('Opération récurrente introuvable');
  return { deleted: true };
}

function advanceDate(value, frequency) {
  const date = new Date(`${value}T00:00:00.000Z`);
  if (frequency === 'daily') date.setUTCDate(date.getUTCDate() + 1);
  if (frequency === 'weekly') date.setUTCDate(date.getUTCDate() + 7);
  if (frequency === 'monthly') {
    const day = date.getUTCDate();
    date.setUTCDate(1);
    date.setUTCMonth(date.getUTCMonth() + 1);
    const lastDay = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + 1, 0)).getUTCDate();
    date.setUTCDate(Math.min(day, lastDay));
  }
  if (frequency === 'yearly') {
    const month = date.getUTCMonth();
    const day = date.getUTCDate();
    date.setUTCDate(1);
    date.setUTCFullYear(date.getUTCFullYear() + 1);
    date.setUTCMonth(month);
    const lastDay = new Date(Date.UTC(date.getUTCFullYear(), month + 1, 0)).getUTCDate();
    date.setUTCDate(Math.min(day, lastDay));
  }
  return date.toISOString().slice(0, 10);
}

async function run(uid, walletId, operationId, body) {
  const wallet = await walletService.getWallet(uid, walletId);
  const runDate = validDate(body.date, 'Date de l’opération');
  const { rows } = await db.query(
    `SELECT * FROM recurring_operations
      WHERE id = $1 AND user_id = $2 AND wallet_id = $3 AND active = TRUE`,
    [operationId, uid, walletId],
  );
  const operation = rows[0];
  if (!operation) throw ApiError.notFound('Opération récurrente introuvable');
  const scheduledDate = new Date(operation.next_run_date).toISOString().slice(0, 10);
  if (runDate !== scheduledDate) throw ApiError.conflict('RECURRING_DATE_MISMATCH', 'Cette échéance a déjà été traitée ou la date ne correspond plus');

  const category = await categoryRepository.resolve(uid, operation.type, {
    categoryId: operation.category_id,
    category: operation.category,
  });
  const clientId = `recurring_${operation.id}_${runDate}`;
  const created = await transactionService.create(uid, wallet.id, {
    type: operation.type,
    amount: Number(operation.amount),
    category: category.name,
    categoryId: category.id,
    description: operation.description,
    date: runDate,
    paymentMethod: operation.payment_method,
    clientId,
  });

  const nextRunDate = advanceDate(runDate, operation.frequency);
  const active = !operation.end_date || nextRunDate <= new Date(operation.end_date).toISOString().slice(0, 10);
  await db.query(
    `UPDATE recurring_operations
        SET last_run_date = $1, next_run_date = $2, active = $3, updated_at = now()
      WHERE id = $4 AND user_id = $5 AND wallet_id = $6
        AND (last_run_date IS NULL OR last_run_date < $1)`,
    [runDate, nextRunDate, active, operationId, uid, walletId],
  );
  return { transaction: created.transaction, wallet: created.wallet };
}

module.exports = { list, create, remove, run };
