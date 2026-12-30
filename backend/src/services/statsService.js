const walletService = require('./walletService');
const statsRepository = require('../repositories/statsRepository');
const periodRepository = require('../repositories/periodRepository');
const {
  localMonthStartIso,
  localYearStartIso,
  localDaysAgoIso,
  todayIso,
  monthEnd,
} = require('../utils/dates');

const MONTH_RE = /^\d{4}-(0[1-9]|1[0-2])$/;

/** Phase 6 — tableau de bord (isolable par mois YYYY-MM, strictement sur la période active). */
async function dashboard(uid, walletId, { month } = {}) {
  const wallet = await walletService.getWallet(uid, walletId);
  const activePeriod = (await periodRepository.getInfo(wallet.id)).period;

  if (typeof month === 'string' && MONTH_RE.test(month.trim())) {
    const targetMonth = month.trim();
    const dateFrom = `${targetMonth}-01`;
    const dateTo = monthEnd(dateFrom);
    const currentMonth = todayIso().slice(0, 7);
    const isCurrentMonth = targetMonth === currentMonth;

    const [rangeTotals, rangeSeries, latest] = await Promise.all([
      statsRepository.totalsBetween(wallet.id, dateFrom, dateTo, activePeriod.id),
      statsRepository.dailySeriesBetween(wallet.id, dateFrom, dateTo, activePeriod.id),
      statsRepository.latestBetween(wallet.id, dateFrom, dateTo, 5, activePeriod.id),
    ]);

    const initialAmount = isCurrentMonth ? wallet.initialAmount : 0;
    const budget = initialAmount + rangeTotals.incomes;
    const percentUsed = budget > 0 ? Math.round((rangeTotals.expenses / budget) * 100) : 0;

    return {
      month: targetMonth,
      dateFrom,
      dateTo,
      wallet: {
        id: wallet.id,
        name: wallet.name,
        currency: wallet.currency,
        initialAmount,
        balance: isCurrentMonth ? wallet.balance : rangeTotals.incomes - rangeTotals.expenses,
      },
      totals: {
        expenses: rangeTotals.expenses,
        incomes: rangeTotals.incomes,
        transactions: rangeTotals.count,
        percentUsed,
      },
      weeklySeries: rangeSeries,
      latestTransactions: latest,
    };
  }

  const [totals, series, latest] = await Promise.all([
    statsRepository.totals(wallet.id, activePeriod.id),
    statsRepository.dailyExpensesSeries(wallet.id, 7, activePeriod.id),
    statsRepository.latest(wallet.id, 5, activePeriod.id),
  ]);

  const initialAmount = wallet.initialAmount;
  const budget = initialAmount + totals.incomes;
  const percentUsed = budget > 0 ? Math.round((totals.expenses / budget) * 100) : 0;

  return {
    month: todayIso().slice(0, 7),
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
      transactions: totals.count,
      percentUsed,
    },
    weeklySeries: series,
    latestTransactions: latest,
  };
}

/** Phase 8 — statistiques (isolables par mois YYYY-MM, période active uniquement). */
async function stats(uid, walletId, query = {}) {
  const wallet = await walletService.getWallet(uid, walletId);
  const activePeriod = (await periodRepository.getInfo(wallet.id)).period;
  const period = ['day', 'week', 'month', 'year', 'all'].includes(query.period) ? query.period : 'month';
  const rawMonth = typeof query.month === 'string' && MONTH_RE.test(query.month.trim())
    ? query.month.trim()
    : null;

  const iso = (d) => d.toISOString().slice(0, 10);
  let dateFrom;
  let dateTo = todayIso();

  if (period === 'month' && rawMonth) {
    dateFrom = `${rawMonth}-01`;
    dateTo = monthEnd(dateFrom);
  } else if (period === 'day') {
    dateFrom = dateTo;
  } else if (period === 'week') {
    dateFrom = localDaysAgoIso(6);
  } else if (period === 'month') {
    dateFrom = localMonthStartIso();
    dateTo = monthEnd(dateFrom);
  } else if (period === 'year') {
    if (rawMonth) {
      const year = rawMonth.slice(0, 4);
      dateFrom = `${year}-01-01`;
      dateTo = `${year}-12-31`;
    } else {
      dateFrom = localYearStartIso();
    }
  } else {
    dateFrom = '1970-01-01';
  }

  const seriesStart = period === 'all' ? localDaysAgoIso(29) : dateFrom;

  const [totals, series, categories, periodTotals, prevTotals, monthlySeries] = await Promise.all([
    statsRepository.totals(wallet.id, activePeriod.id),
    statsRepository.dailySeriesBetween(wallet.id, seriesStart, dateTo, activePeriod.id),
    statsRepository.byCategory(wallet.id, { dateFrom, dateTo, type: 'expense', periodId: activePeriod.id }),
    statsRepository.totalsBetween(wallet.id, dateFrom, dateTo, activePeriod.id),
    (() => {
      if (period === 'month') {
        const [year, month] = dateFrom.split('-').map(Number);
        const prev = new Date(Date.UTC(year, month - 2, 1));
        const prevFrom = iso(prev);
        const prevEnd = new Date(Date.UTC(year, month - 1, 0));
        return statsRepository.totalsBetween(wallet.id, prevFrom, iso(prevEnd), activePeriod.id);
      }
      if (period === 'year') {
        const year = Number(dateFrom.slice(0, 4));
        return statsRepository.totalsBetween(wallet.id, `${year - 1}-01-01`, `${year - 1}-12-31`, activePeriod.id);
      }
      const from = new Date(dateFrom);
      const span = Math.max(1, Math.round((new Date(dateTo) - from) / 86400000) + 1);
      const prevFrom = iso(new Date(from.getTime() - span * 86400000));
      const prevTo = iso(new Date(from.getTime() - 86400000));
      return statsRepository.totalsBetween(wallet.id, prevFrom, prevTo, activePeriod.id);
    })(),
    statsRepository.monthlySeries(wallet.id, 6, activePeriod.id),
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
    month: rawMonth || dateFrom.slice(0, 7),
    dateFrom,
    dateTo,
    totals: {
      allTimeExpenses: totals.expenses,
      allTimeIncomes: totals.incomes,
      periodExpenses: periodTotals.expenses,
      periodIncomes: periodTotals.incomes,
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
