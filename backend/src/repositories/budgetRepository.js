const { query } = require('../config/db');
const ApiError = require('../utils/ApiError');
const walletService = require('../services/walletService');
const periodRepository = require('./periodRepository');
const { todayIso, monthEnd } = require('../utils/dates');

const MONTH_RE = /^\d{4}-(0[1-9]|1[0-2])$/;

function normalizeMonth(raw) {
  if (typeof raw === 'string' && MONTH_RE.test(raw.trim())) {
    return raw.trim();
  }
  return todayIso().slice(0, 7);
}

function toBudget(row) {
  return {
    id: row.id,
    userId: row.user_id,
    walletId: row.wallet_id,
    category: row.category,
    limitAmount: Number(row.limit_amount),
    period: row.period,
    month: row.month || todayIso().slice(0, 7),
    createdAt: row.created_at,
  };
}

async function create(uid, walletId, body) {
  await walletService.getWallet(uid, walletId); // isolation
  const category = String(body.category || '').trim();
  const limit = Number(body.limitAmount);
  const month = normalizeMonth(body.month);

  if (!category) throw ApiError.validation('Catégorie requise', { field: 'category' });
  if (!Number.isInteger(limit) || limit <= 0) {
    throw ApiError.validation('La limite doit être un entier positif', { field: 'limitAmount' });
  }

  const existing = await query(
    'SELECT id FROM budgets WHERE wallet_id = $1 AND category = $2 AND month = $3',
    [walletId, category, month]
  );
  if (existing.rows.length > 0) {
    throw ApiError.conflict(
      'BUDGET_EXISTS',
      `Un budget existe déjà pour ${category} sur ${month}`
    );
  }

  const { rows } = await query(
    `INSERT INTO budgets (user_id, wallet_id, category, limit_amount, period, month)
     VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
    [uid, walletId, category, limit, body.period || 'monthly', month]
  );
  return toBudget(rows[0]);
}

async function list(uid, walletId, { withProgress = false, month, dateFrom, dateTo } = {}) {
  await walletService.getWallet(uid, walletId);
  const targetMonth = normalizeMonth(month);

  const { rows } = await query(
    `SELECT * FROM budgets
     WHERE wallet_id = $1 AND month = $2
     ORDER BY created_at ASC`,
    [walletId, targetMonth]
  );
  const budgets = rows.map(toBudget);

  if (!withProgress) return { budgets, month: targetMonth };

  const start = dateFrom && /^\d{4}-\d{2}-\d{2}$/.test(dateFrom)
    ? dateFrom
    : `${targetMonth}-01`;
  const end = dateTo && /^\d{4}-\d{2}-\d{2}$/.test(dateTo)
    ? dateTo
    : monthEnd(start);

  const activePeriod = (await periodRepository.getInfo(walletId)).period;
  const spentRows = await query(
    `SELECT category, SUM(amount) AS spent
     FROM transactions
     WHERE wallet_id = $1 AND period_id = $2 AND type = 'expense' AND date >= $3 AND date <= $4
     GROUP BY category`,
    [walletId, activePeriod.id, start, end]
  );
  const spentMap = new Map(spentRows.rows.map((r) => [r.category, Number(r.spent)]));

  return {
    budgets: budgets.map((b) => {
      const spent = spentMap.get(b.category) || 0;
      return {
        ...b,
        spent,
        remaining: Math.max(0, b.limitAmount - spent),
        percent: Math.round((spent / b.limitAmount) * 100),
        alertLevel:
          spent / b.limitAmount >= 1
            ? 100
            : spent / b.limitAmount >= 0.8
              ? 80
              : spent / b.limitAmount >= 0.5
                ? 50
                : 0,
      };
    }),
    month: targetMonth,
    dateFrom: start,
    dateTo: end,
  };
}

async function update(uid, walletId, budgetId, body) {
  await walletService.getWallet(uid, walletId);
  const limit = Number(body.limitAmount);
  if (!Number.isInteger(limit) || limit <= 0) {
    throw ApiError.validation('La limite doit être un entier positif', { field: 'limitAmount' });
  }
  const { rows } = await query(
    `UPDATE budgets SET limit_amount = $3, updated_at = now()
     WHERE id = $1 AND wallet_id = $2 RETURNING *`,
    [budgetId, walletId, limit]
  );
  if (rows.length === 0) throw ApiError.notFound('Budget introuvable');
  return toBudget(rows[0]);
}

async function remove(uid, walletId, budgetId) {
  await walletService.getWallet(uid, walletId);
  const { rowCount } = await query(
    'DELETE FROM budgets WHERE id = $1 AND wallet_id = $2',
    [budgetId, walletId]
  );
  if (rowCount === 0) throw ApiError.notFound('Budget introuvable');
  return { deleted: true };
}

module.exports = { create, list, update, remove, normalizeMonth };
