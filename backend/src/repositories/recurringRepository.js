const { query, withTransaction } = require('../config/db');
const ApiError = require('../utils/ApiError');
const { toDateOnly } = require('../utils/dates');

function toRecurring(row) {
  return {
    id: row.id,
    userId: row.user_id,
    walletId: row.wallet_id,
    type: row.type,
    amount: Number(row.amount),
    category: row.category,
    categoryId: row.category_id ?? null,
    description: row.description,
    paymentMethod: row.payment_method,
    frequency: row.frequency,
    nextRunDate: toDateOnly(row.next_run_date),
    endDate: toDateOnly(row.end_date),
    autoCreate: row.auto_create === true,
    lastRunDate: toDateOnly(row.last_run_date),
    active: row.active === true,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

async function list(walletId) {
  const { rows } = await query(
    `SELECT * FROM recurring_operations
     WHERE wallet_id = $1 AND active = TRUE
     ORDER BY next_run_date ASC, created_at ASC`,
    [walletId]
  );
  return rows.map(toRecurring);
}

async function findById(walletId, id) {
  const { rows } = await query(
    'SELECT * FROM recurring_operations WHERE id = $1 AND wallet_id = $2 LIMIT 1',
    [id, walletId]
  );
  return rows[0] ? toRecurring(rows[0]) : null;
}

async function create({ userId, walletId, ...data }) {
  const { rows } = await query(
    `INSERT INTO recurring_operations
       (user_id, wallet_id, type, amount, category, category_id, description,
        payment_method, frequency, next_run_date, end_date, auto_create)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
     RETURNING *`,
    [
      userId,
      walletId,
      data.type,
      data.amount,
      data.category,
      data.categoryId ?? null,
      data.description ?? null,
      data.paymentMethod ?? null,
      data.frequency,
      data.nextRunDate,
      data.endDate ?? null,
      data.autoCreate === true,
    ]
  );
  return toRecurring(rows[0]);
}

async function update({ walletId, id, ...data }) {
  const { rows } = await query(
    `UPDATE recurring_operations SET
       type = $3, amount = $4, category = $5, category_id = $6,
       description = $7, payment_method = $8, frequency = $9,
       next_run_date = $10, end_date = $11, auto_create = $12,
       updated_at = now()
     WHERE id = $1 AND wallet_id = $2
     RETURNING *`,
    [
      id,
      walletId,
      data.type,
      data.amount,
      data.category,
      data.categoryId ?? null,
      data.description ?? null,
      data.paymentMethod ?? null,
      data.frequency,
      data.nextRunDate,
      data.endDate ?? null,
      data.autoCreate === true,
    ]
  );
  if (!rows[0]) throw ApiError.notFound('Opération récurrente introuvable');
  return toRecurring(rows[0]);
}

async function remove(walletId, id) {
  const { rowCount } = await query(
    'DELETE FROM recurring_operations WHERE id = $1 AND wallet_id = $2',
    [id, walletId]
  );
  if (rowCount === 0) throw ApiError.notFound('Opération récurrente introuvable');
  return { deleted: true };
}

/** Enregistre l'exécution : date du jour + prochaine échéance. */
async function markRun({ walletId, id, runDate, nextRunDate, active }) {
  return withTransaction(async (client) => {
    const { rows } = await client.query(
      `UPDATE recurring_operations SET
         last_run_date = $3, next_run_date = $4, active = $5, updated_at = now()
       WHERE id = $1 AND wallet_id = $2
       RETURNING *`,
      [id, walletId, runDate, nextRunDate, active]
    );
    if (!rows[0]) throw ApiError.notFound('Opération récurrente introuvable');
    return toRecurring(rows[0]);
  });
}

module.exports = { toRecurring, list, findById, create, update, remove, markRun };
