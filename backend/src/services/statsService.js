const walletService = require('./walletService');
const statsRepository = require('../repositories/statsRepository');
const periodRepository = require('../repositories/periodRepository');
const ApiError = require('../utils/ApiError');
const { localMonthStartIso, localYearStartIso, todayIso, periodRange } = require('../utils/dates');

function selectedRange(query = {}) {
  if (query.dateFrom === undefined && query.dateTo === undefined) return null;
  const type = query.periodType;
  const { isValidDateOnly } = require('../utils/dates');
  if (!['weekly', 'monthly'].includes(type) || !isValidDateOnly(query.dateFrom) || !isValidDateOnly(query.dateTo)) {
    throw ApiError.validation('Période de consultation invalide');
  }
  const expected = periodRange(type, query.dateFrom);
  if (expected.startDate !== query.dateFrom || expected.endDate !== query.dateTo) {
    throw ApiError.validation('Les dates ne correspondent pas à la période sélectionnée');
  }
  return { periodType: type, dateFrom: query.dateFrom, dateTo: query.dateTo };
}

/** Phase 6 — tableau de bord. */
async function dashboard(uid, walletId, query = {}) {
  const wallet = await walletService.getWallet(uid, walletId);
  const range = selectedRange(query);
  let totals;
  let series;
  let latest;
  if (range) {
    [totals, series, latest] = await Promise.all([
      statsRepository.totalsBetween(wallet.id, range.dateFrom, range.dateTo),
      statsRepository.dailyExpensesSeries(wallet.id, 7, undefined, range),
      statsRepository.latest(wallet.id, 5, undefined, range),
    ]);
  } else {
    const activePeriod = (await periodRepository.getInfo(wallet.id)).period;
    [totals, series, latest] = await Promise.all([
      statsRepository.totals(wallet.id, activePeriod.id),
      statsRepository.dailyExpensesSeries(wallet.id, 7, activePeriod.id),
      statsRepository.latest(wallet.id, 5, activePeriod.id),
    ]);
  }

  const initialAmount = wallet.initialAmount;
  const budget = initialAmount + totals.incomes;
  const percentUsed = budget > 0 ? Math.round((totals.expenses / budget) * 100) : 0;

  return {
    wallet: {
      id: wallet.id,
      name: wallet.name,
      currency: wallet.currency,
      initialAmount,
      balance: wallet.balance,
    },
    totals: {
      expenses: totals.expenses,
      incomes: totals.incomes,
      transactions: totals.count || 0,
      percentUsed,
    },
    weeklySeries: series,
    latestTransactions: latest,
  };
}

/** Phase 8 — statistiques. */
async function stats(uid, walletId, query = {}) {
  const wallet = await walletService.getWallet(uid, walletId);
  const range = selectedRange(query);
  const period = range
    ? range.periodType === 'weekly' ? 'week' : 'month'
    : ['day', 'week', 'month', 'year', 'all'].includes(query.period) ? query.period : 'month';

  // Frontières de période à minuit heure locale (Bénin), pas en UTC.
  // Les statistiques lisent TOUTES les périodes, y compris les archivées
  // (les périodes archivées conservent leurs transactions).
  const iso = (d) => d.toISOString().slice(0, 10);
  let dateTo = range?.dateTo || todayIso();
  let dateFrom;
  if (range) dateFrom = range.dateFrom;
  else if (period === 'day') dateFrom = dateTo;
  else if (period === 'week') {
    const range = periodRange('weekly', dateTo);
    dateFrom = range.startDate;
    dateTo = range.endDate;
  }
  else if (period === 'month') dateFrom = localMonthStartIso();
  else if (period === 'year') dateFrom = localYearStartIso();
  else dateFrom = '1970-01-01';

  const days = ['day', 'week'].includes(period) ? 7 : period === 'month' ? 30 : 365;

  const [totals, series, categories, periodTotals, prevTotals, monthlySeries] = await Promise.all([
    range
      ? statsRepository.totalsBetween(wallet.id, dateFrom, dateTo)
      : statsRepository.totals(wallet.id),
    statsRepository.dailyExpensesSeries(
      wallet.id,
      days,
      undefined,
      range || (period === 'week' ? { dateFrom, dateTo } : undefined),
    ),
    statsRepository.byCategory(wallet.id, { dateFrom, dateTo, type: 'expense' }),
    statsRepository.totalsBetween(wallet.id, dateFrom, dateTo),
    range ? Promise.resolve({ expenses: 0, incomes: 0 }) : (() => {
      if (period === 'month') {
        // Mois civil précédent complet.
        const [year, month] = dateFrom.split('-').map(Number);
        const prev = new Date(Date.UTC(year, month - 2, 1));
        const prevFrom = iso(prev);
        const prevEnd = new Date(Date.UTC(year, month - 1, 0));
        return statsRepository.totalsBetween(wallet.id, prevFrom, iso(prevEnd));
      }
      if (period === 'year') {
        const year = Number(dateFrom.slice(0, 4));
        return statsRepository.totalsBetween(wallet.id, `${year - 1}-01-01`, `${year - 1}-12-31`);
      }
      const from = new Date(dateFrom);
      const span = Math.max(1, Math.round((new Date(dateTo) - from) / 86400000) + 1);
      const prevFrom = iso(new Date(from.getTime() - span * 86400000));
      const prevTo = iso(new Date(from.getTime() - 86400000));
      return statsRepository.totalsBetween(wallet.id, prevFrom, prevTo);
    })(),
    range ? Promise.resolve([]) : statsRepository.monthlySeries(wallet.id, 6),
  ]);

  const dayCount = Math.max(1, Math.round((new Date(dateTo) - new Date(dateFrom)) / 86400000) + 1);
  const averageDaily = Math.round(periodTotals.expenses / dayCount);

  const catTotal = categories.reduce((s, c) => s + c.total, 0);
  const byCategory = categories.map((c) => ({
    ...c,
    percent: catTotal > 0 ? Math.round((c.total / catTotal) * 100) : 0,
  }));

  return {
    wallet: { id: wallet.id, name: wallet.name, currency: wallet.currency },
    period,
    dateFrom,
    dateTo,
    totals: {
      allTimeExpenses: totals.expenses,
      allTimeIncomes: totals.incomes,
      periodExpenses: periodTotals.expenses,
      periodIncomes: periodTotals.incomes,
      periodSavings: periodTotals.savings || 0,
      previousPeriodExpenses: prevTotals.expenses,
      previousPeriodIncomes: prevTotals.incomes,
      averageDaily,
    },
    dailySeries: series,
    byCategory,
    monthlySeries,
  };
}

module.exports = { dashboard, stats };
