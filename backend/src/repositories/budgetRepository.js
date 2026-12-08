const { query, withTransaction } = require('../config/db');
const ApiError = require('../utils/ApiError');
const walletService = require('../services/walletService');
const periodRepository = require('./periodRepository');
const categoryRepository = require('./categoryRepository');

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

function toBudget(row) {
  return {
    id: row.id,
    userId: row.user_id,
    walletId: row.wallet_id,
    category: row.category,
    categoryId: row.category_id ?? null,
    limitAmount: Number(row.limit_amount),
    period: row.period,
    periodType: row.period_type ?? row.period ?? 'monthly',
    startDate: row.start_date ? String(row.start_date).slice(0, 10) : null,
    endDate: row.end_date ? String(row.end_date).slice(0, 10) : null,
    status: row.status ?? 'active',
    isRecurring: Boolean(row.is_recurring),
    carryOver: Boolean(row.carry_over),
    createdAt: row.created_at,
  };
}

function normalizePeriodType(value) {
  if (value === 'weekly' || value === 'monthly' || value === 'custom') {
    return value;
  }
  return 'monthly';
}

function defaultPeriodRange(periodType) {
  const now = new Date();
  const y = now.getUTCFullYear();
  const m = now.getUTCMonth();
  if (periodType === 'weekly') {
    const day = now.getUTCDay();
    const diffToMon = day === 0 ? -6 : 1 - day;
    const start = new Date(Date.UTC(y, m, now.getUTCDate() + diffToMon));
    const end = new Date(Date.UTC(y, m, now.getUTCDate() + diffToMon + 6));
    return {
      startDate: start.toISOString().slice(0, 10),
      endDate: end.toISOString().slice(0, 10),
    };
  }
  const start = new Date(Date.UTC(y, m, 1));
  const end = new Date(Date.UTC(y, m + 1, 0));
  return {
    startDate: start.toISOString().slice(0, 10),
    endDate: end.toISOString().slice(0, 10),
  };
}

async function create(uid, walletId, body) {
  await walletService.getWallet(uid, walletId); // isolation
  const limit = Number(body.limitAmount);
  if (!Number.isInteger(limit) || limit <= 0) {
    throw ApiError.validation('La limite doit être un entier positif', { field: 'limitAmount' });
  }

  const periodType = normalizePeriodType(body.periodType || body.period);
  const fallback = defaultPeriodRange(periodType);
  const startDate = DATE_RE.test(body.startDate || '') ? body.startDate : fallback.startDate;
  const endDate = DATE_RE.test(body.endDate || '') ? body.endDate : fallback.endDate;
  if (startDate > endDate) {
    throw ApiError.validation('La date de début doit précéder la date de fin', { field: 'startDate' });
  }

  const cat = await categoryRepository.resolve(uid, 'expense', {
    categoryId: body.categoryId,
    category: body.category,
  });

  const existing = await query(
    `SELECT id FROM budgets
     WHERE wallet_id = $1
       AND status = 'active'
       AND period_type = $2
       AND start_date = $3
       AND end_date = $4
       AND (category_id = $5 OR (category_id IS NULL AND category = $6))`,
    [walletId, periodType, startDate, endDate, cat.id, cat.name]
  );
  if (existing.rows.length > 0) {
    throw ApiError.conflict('BUDGET_EXISTS', `Un budget existe déjà pour ${cat.name} sur cette période`);
  }

  const { rows } = await query(
    `INSERT INTO budgets (
       user_id, wallet_id, category, category_id, limit_amount,
       period, period_type, start_date, end_date, status, is_recurring, carry_over
     )
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, 'active', $10, $11) RETURNING *`,
    [
      uid,
      walletId,
      cat.name,
      cat.id,
      limit,
      periodType,
      periodType,
      startDate,
      endDate,
      Boolean(body.isRecurring),
      Boolean(body.carryOver),
    ]
  );
  return toBudget(rows[0]);
}

async function list(uid, walletId, { withProgress = false, periodType, dateFrom, dateTo } = {}) {
  await walletService.getWallet(uid, walletId);

  const conditions = ['wallet_id = $1', "status = 'active'"];
  const params = [walletId];
  let idx = 2;

  if (periodType && ['weekly', 'monthly', 'custom'].includes(periodType)) {
    conditions.push(`period_type = $${idx++}`);
    params.push(periodType);
  }
  if (dateFrom && DATE_RE.test(dateFrom) && dateTo && DATE_RE.test(dateTo)) {
    conditions.push(`(start_date IS NULL OR (start_date <= $${idx} AND end_date >= $${idx + 1}))`);
    params.push(dateTo, dateFrom);
    idx += 2;
  }

  const { rows } = await query(
    `SELECT * FROM budgets WHERE ${conditions.join(' AND ')} ORDER BY created_at ASC`,
    params
  );
  const budgets = rows.map(toBudget);

  if (!withProgress) return { budgets };

  if (!dateFrom || !DATE_RE.test(dateFrom) || !dateTo || !DATE_RE.test(dateTo)) {
    const active = await periodRepository.getInfo(walletId);
    dateFrom = active.period.startDate;
    dateTo = active.period.endDate;
  }

  const spentRows = await query(
    `SELECT category_id, category, SUM(amount) AS spent
     FROM transactions
     WHERE wallet_id = $1
       AND type = 'expense'
       AND date >= $2
       AND date <= $3
     GROUP BY category_id, category`,
    [walletId, dateFrom, dateTo]
  );
  const spentById = new Map();
  const spentByName = new Map();
  for (const r of spentRows.rows) {
    if (r.category_id) spentById.set(r.category_id, Number(r.spent));
    spentByName.set(r.category, Number(r.spent));
  }

  return {
    budgets: budgets.map((b) => {
      const spent = (b.categoryId && spentById.get(b.categoryId)) ?? spentByName.get(b.category) ?? 0;
      return {
        ...b,
        spent,
        remaining: Math.max(0, b.limitAmount - spent),
        percent: b.limitAmount > 0 ? Math.round((spent / b.limitAmount) * 100) : 0,
        alertLevel: spent / b.limitAmount >= 1 ? 100 : spent / b.limitAmount >= 0.8 ? 80 : spent / b.limitAmount >= 0.5 ? 50 : 0,
      };
    }),
    dateFrom,
    dateTo,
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

async function summary(uid, walletId, { periodType, dateFrom, dateTo } = {}) {
  await walletService.getWallet(uid, walletId);
  if (!dateFrom || !DATE_RE.test(dateFrom) || !dateTo || !DATE_RE.test(dateTo)) {
    const fallback = defaultPeriodRange(normalizePeriodType(periodType));
    dateFrom = fallback.startDate;
    dateTo = fallback.endDate;
  }

  const txAgg = await query(
    `SELECT
       COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0) AS total_income,
       COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0) AS total_expense,
       COUNT(*) AS tx_count
     FROM transactions
     WHERE wallet_id = $1 AND date >= $2 AND date <= $3`,
    [walletId, dateFrom, dateTo]
  );

  const row = txAgg.rows[0] || {};
  const totalIncome = Number(row.total_income || 0);
  const totalExpense = Number(row.total_expense || 0);
  const transactionCount = Number(row.tx_count || 0);

  const { budgets } = await list(uid, walletId, {
    withProgress: true,
    periodType,
    dateFrom,
    dateTo,
  });

  const totalBudget = budgets.reduce((acc, b) => acc + b.limitAmount, 0);
  const budgetSpent = budgets.reduce((acc, b) => acc + b.spent, 0);
  const budgetRemaining = Math.max(0, totalBudget - budgetSpent);
  const budgetPercent = totalBudget > 0 ? Math.round((budgetSpent / totalBudget) * 100) : 0;

  return {
    dateFrom,
    dateTo,
    periodType: normalizePeriodType(periodType),
    totalIncome,
    totalExpense,
    balance: totalIncome - totalExpense,
    totalBudget,
    budgetSpent,
    budgetRemaining,
    budgetPercent,
    transactionCount,
    budgets,
  };
}

async function carryOverRecurring(uid, walletId, { periodType, startDate, endDate }) {
  await walletService.getWallet(uid, walletId);
  const type = normalizePeriodType(periodType);
  if (!DATE_RE.test(startDate || '') || !DATE_RE.test(endDate || '') || startDate > endDate) {
    throw ApiError.validation('Intervalle de dates invalide pour la reconduction');
  }

  const { rows: recurring } = await query(
    `SELECT DISTINCT ON (category) *
     FROM budgets
     WHERE wallet_id = $1 AND status = 'active' AND period_type = $2 AND is_recurring = true
       AND (end_date IS NULL OR end_date < $3)
     ORDER BY category, end_date DESC NULLS LAST`,
    [walletId, type, startDate]
  );

  const created = [];
  for (const b of recurring) {
    const exists = await query(
      `SELECT id FROM budgets
       WHERE wallet_id = $1 AND status = 'active' AND period_type = $2
         AND start_date = $3 AND end_date = $4 AND category = $5`,
      [walletId, type, startDate, endDate, b.category]
    );
    if (exists.rows.length > 0) continue;

    const { rows } = await query(
      `INSERT INTO budgets (
         user_id, wallet_id, category, category_id, limit_amount,
         period, period_type, start_date, end_date, status, is_recurring, carry_over
       )
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, 'active', true, $10) RETURNING *`,
      [uid, walletId, b.category, b.category_id, b.limit_amount, type, type, startDate, endDate, b.carry_over]
    );
    created.push(toBudget(rows[0]));
  }
  return { created, count: created.length };
}

module.exports = { create, list, update, remove, summary, carryOverRecurring };
