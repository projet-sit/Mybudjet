const { query } = require('../config/db');
const { toTransaction } = require('./transactionRepository');

/** Totaux + séries pour le tableau de bord (Phase 6) et les statistiques (Phase 8). */

async function totals(walletId, periodId) {
  const { rows } = await query(
    `SELECT
       COALESCE(SUM(CASE WHEN type = 'expense' THEN amount END), 0) AS expenses,
       COALESCE(SUM(CASE WHEN type = 'income' THEN amount END), 0) AS incomes,
       COALESCE(SUM(CASE WHEN type = 'savings' THEN amount END), 0) AS savings,
       COUNT(*) AS count
     FROM transactions
     WHERE wallet_id = $1 ${periodId ? 'AND period_id = $2' : ''}`,
    periodId ? [walletId, periodId] : [walletId]
  );
  const r = rows[0];
  return {
    expenses: Number(r.expenses),
    incomes: Number(r.incomes),
    savings: Number(r.savings),
    count: Number(r.count),
  };
}

/** Série journalière (dépenses) sur N derniers jours (heure locale du Bénin), jours vides inclus. */
async function dailyExpensesSeries(walletId, days = 7, periodId, range) {
  const { localDaysAgoIso, todayIso } = require('../utils/dates');
  const startIso = range?.dateFrom || localDaysAgoIso(days - 1);
  const endIso = range?.dateTo || todayIso();
  const params = [walletId, startIso];
  let dateClause = '';
  if (range?.dateTo) {
    params.push(endIso);
    dateClause = `AND date <= $${params.length}::date`;
  }
  let periodClause = '';
  if (periodId) {
    params.push(periodId);
    periodClause = `AND period_id = $${params.length}`;
  }
  const { rows } = await query(
    `SELECT date AS day, SUM(amount) AS expenses
     FROM transactions
     WHERE wallet_id = $1 AND type = 'expense' AND date >= $2::date ${dateClause} ${periodClause}
     GROUP BY date`,
    params
  );
  const byDay = new Map();
  for (const r of rows) {
    const key = new Date(r.day).toISOString().slice(0, 10);
    byDay.set(key, Number(r.expenses));
  }
  const result = [];
  const start = new Date(`${startIso}T00:00:00Z`);
  const end = new Date(`${endIso}T00:00:00Z`);
  for (let d = start; d <= end; d = new Date(d.getTime() + 86400000)) {
    const key = d.toISOString().slice(0, 10);
    result.push({ date: key, expenses: byDay.get(key) || 0 });
  }
  return result;
}

/** Répartition par catégorie (dépenses) sur une période. */
async function byCategory(walletId, { dateFrom, dateTo, type = 'expense' } = {}) {
  const conditions = ['wallet_id = $1', 'type = $2'];
  const params = [walletId, type];
  if (dateFrom) {
    params.push(dateFrom);
    conditions.push(`date >= $${params.length}`);
  }
  if (dateTo) {
    params.push(dateTo);
    conditions.push(`date <= $${params.length}`);
  }
  const { rows } = await query(
    `SELECT category, SUM(amount) AS total, COUNT(*) AS count
     FROM transactions WHERE ${conditions.join(' AND ')}
     GROUP BY category_id, category ORDER BY total DESC`,
    params
  );
  return rows.map((r) => ({ category: r.category, total: Number(r.total), count: Number(r.count) }));
}

/** Dernières transactions (tableau de bord). */
async function latest(walletId, limit = 5, periodId, range) {
  const params = [walletId];
  const conditions = ['wallet_id = $1'];
  let periodClause = '';
  if (periodId) {
    params.push(periodId);
    periodClause = ` AND period_id = $${params.length}`;
  }
  if (range) {
    params.push(range.dateFrom, range.dateTo);
    conditions.push(`date >= $${params.length - 1}::date AND date <= $${params.length}::date`);
  }
  params.push(limit);
  const { rows } = await query(
    `SELECT * FROM transactions WHERE ${conditions.join(' AND ')} ${periodClause}
     ORDER BY date DESC, created_at DESC LIMIT $${params.length}`,
    params
  );
  return rows.map(toTransaction);
}

/** Série mensuelle (dépenses et revenus) sur les N derniers mois (heure locale du Bénin). */
async function monthlySeries(walletId, months = 6) {
  const { localIsoParts } = require('../utils/dates');
  const now = localIsoParts();
  // Premier jour du mois il y a (months-1) mois, heure locale.
  let y = now.year;
  let m = now.month - (months - 1);
  while (m <= 0) {
    m += 12;
    y -= 1;
  }
  const startIso = `${y}-${String(m).padStart(2, '0')}-01`;
  const endIso = `${now.year}-${String(now.month).padStart(2, '0')}-${String(now.day).padStart(2, '0')}`;
  const { rows } = await query(
    `SELECT date AS day,
            COALESCE(SUM(amount) FILTER (WHERE type = 'expense'), 0) AS expenses,
            COALESCE(SUM(amount) FILTER (WHERE type = 'income'), 0) AS incomes
     FROM transactions
     WHERE wallet_id = $1 AND date >= $2::date AND date <= $3::date
       AND type IN ('expense', 'income')
     GROUP BY date`,
    [walletId, startIso, endIso]
  );
  const byMonth = new Map();
  for (const r of rows) {
    const month = new Date(r.day).toISOString().slice(0, 7);
    const bucket = byMonth.get(month) || { expenses: 0, incomes: 0 };
    bucket.expenses += Number(r.expenses);
    bucket.incomes += Number(r.incomes);
    byMonth.set(month, bucket);
  }
  const result = [];
  for (let i = months - 1; i >= 0; i--) {
    let yy = y;
    let mm = m + i;
    while (mm > 12) {
      mm -= 12;
      yy += 1;
    }
    const key = `${yy}-${String(mm).padStart(2, '0')}`;
    const value = byMonth.get(key) || { expenses: 0, incomes: 0 };
    result.push({ month: key, expenses: value.expenses, incomes: value.incomes });
  }
  return result;
}

/** Période : totaux entre deux dates. */
async function totalsBetween(walletId, dateFrom, dateTo) {
  const { rows } = await query(
    `SELECT
       COALESCE(SUM(CASE WHEN type = 'expense' THEN amount END), 0) AS expenses,
       COALESCE(SUM(CASE WHEN type = 'income' THEN amount END), 0) AS incomes,
       COALESCE(SUM(CASE WHEN type = 'savings' THEN amount END), 0) AS savings,
       COUNT(*) AS count
     FROM transactions
     WHERE wallet_id = $1 AND date >= $2 AND date <= $3`,
    [walletId, dateFrom, dateTo]
  );
  return {
    expenses: Number(rows[0].expenses),
    incomes: Number(rows[0].incomes),
    savings: Number(rows[0].savings),
    count: Number(rows[0].count),
  };
}

module.exports = {
  totals,
  dailyExpensesSeries,
  byCategory,
  latest,
  totalsBetween,
  monthlySeries,
};
