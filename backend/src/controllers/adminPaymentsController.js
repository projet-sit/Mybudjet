const db = require('../config/db');

/**
 * Supervision des paiements de la plateforme (console admin).
 *
 * Deux sources strictement séparées :
 * - `mybudjet` : paiements d'abonnement MyBudget (table subscription_payments) ;
 * - `enterprise` : opérations du carnet d'entreprise (enterprise_transactions).
 *
 * Les revenus d'abonnement ne mélangent jamais les opérations métier des
 * entreprises. Les montants restent des entiers XOF.
 */

function periodStart(period) {
  const now = new Date();
  const start = new Date(now.getTime());
  switch (period) {
    case 'today':
      start.setHours(0, 0, 0, 0);
      return start;
    case 'this_week': {
      const day = (start.getDay() + 6) % 7; // lundi = 0
      start.setHours(0, 0, 0, 0);
      start.setDate(start.getDate() - day);
      return start;
    }
    case 'this_month':
      start.setHours(0, 0, 0, 0);
      start.setDate(1);
      return start;
    case 'this_year':
      start.setHours(0, 0, 0, 0);
      start.setMonth(0, 1);
      return start;
    default:
      return null;
  }
}

const UNIFIED_CTE = `
  WITH unified AS (
    SELECT sp.id::text AS id,
           'mybudjet' AS source,
           'subscription' AS kind,
           sp.amount_xof AS amount_xof,
           sp.currency AS currency,
           COALESCE(sp.transaction_reference, sp.provider_reference) AS reference,
           CASE WHEN sp.status = 'paid' THEN 'success' ELSE sp.status END AS status,
           COALESCE(sp.paid_at, sp.created_at) AS occurred_on,
           sp.created_at AS created_at,
           u.email AS user_email,
           sp.profile_id::text AS profile_id
      FROM subscription_payments sp
      JOIN users u ON u.id = sp.user_id
    UNION ALL
    SELECT et.id::text AS id,
           'enterprise' AS source,
           et.type AS kind,
           et.amount_xof AS amount_xof,
           'XOF' AS currency,
           et.label AS reference,
           'success' AS status,
           et.occurred_on::timestamptz AS occurred_on,
           et.created_at AS created_at,
           u.email AS user_email,
           et.profile_id::text AS profile_id
      FROM enterprise_transactions et
      JOIN enterprise_profiles ep ON ep.id = et.profile_id
      JOIN users u ON u.id = ep.user_id
  )
`;

function buildFilters(filters) {
  const where = [];
  const values = [];

  const start = periodStart(filters.period);
  if (start) {
    values.push(start);
    where.push(`occurred_on >= $${values.length}`);
  }

  switch (filters.type) {
    case 'mybudjet':
      where.push("source = 'mybudjet'");
      break;
    case 'enterprise':
      where.push("source = 'enterprise'");
      break;
    case 'successful':
      where.push("status = 'success'");
      break;
    case 'failed':
      where.push("status IN ('failed', 'cancelled', 'expired')");
      break;
    case 'pending':
      where.push("status = 'pending'");
      break;
    default:
      break;
  }

  if (filters.search) {
    values.push(`%${filters.search}%`);
    where.push(`(COALESCE(reference, '') ILIKE $${values.length} OR COALESCE(user_email, '') ILIKE $${values.length})`);
  }

  return { where, values };
}

async function getPaymentsSupervision(filters = {}) {
  const page = Math.max(Number(filters.page) || 1, 1);
  const pageSize = Math.min(Math.max(Number(filters.pageSize) || 50, 1), 100);
  const offset = (page - 1) * pageSize;
  const { where, values } = buildFilters(filters);
  const whereString = where.length ? `WHERE ${where.join(' AND ')}` : '';

  const count = await db.query(
    `${UNIFIED_CTE} SELECT COUNT(*)::int AS total FROM unified ${whereString}`,
    values,
  );
  const total = Number(count.rows[0]?.total || 0);

  const data = await db.query(
    `${UNIFIED_CTE}
     SELECT id, source, kind, amount_xof, currency, reference, status,
            occurred_on, created_at, user_email, profile_id
       FROM unified
       ${whereString}
      ORDER BY occurred_on DESC NULLS LAST
      LIMIT $${values.length + 1} OFFSET $${values.length + 2}`,
    [...values, pageSize, offset],
  );

  return {
    transactions: data.rows.map((row) => ({
      id: row.id,
      source: row.source,
      type: row.kind,
      amount: Number(row.amount_xof),
      currency: row.currency || 'XOF',
      reference: row.reference || '-',
      status: row.status || 'unknown',
      date: row.occurred_on || row.created_at,
      userEmail: row.user_email || '-',
      profileId: row.profile_id || '-',
    })),
    total,
    page,
    pageSize,
    totalPages: Math.ceil(total / pageSize),
  };
}

async function getPaymentStatistics(filters = {}) {
  const start = periodStart(filters.period);
  const params = start ? [start] : [];
  const dateClause = start ? 'AND created_at >= $1' : '';
  const dateClauseOccurred = start ? 'AND occurred_on >= $1' : '';

  const mybudjet = await db.query(
    `SELECT COUNT(*)::int AS transaction_count,
            COALESCE(SUM(amount_xof), 0) AS total_amount
       FROM subscription_payments
      WHERE status = 'paid' ${dateClause}`,
    params,
  );

  const enterprise = await db.query(
    `SELECT COUNT(*)::int AS transaction_count,
            COALESCE(SUM(amount_xof), 0) AS total_amount
       FROM enterprise_transactions
      WHERE type = 'income' ${dateClauseOccurred}`,
    params,
  );

  const breakdown = await db.query(
    `${UNIFIED_CTE}
     SELECT status, COUNT(*)::int AS count, COALESCE(SUM(amount_xof), 0) AS total_amount
       FROM unified
      ${start ? 'WHERE occurred_on >= $1' : ''}
      GROUP BY status`,
    params,
  );

  const daily = await db.query(
    `${UNIFIED_CTE}
     SELECT occurred_on::date AS date, COUNT(*)::int AS count,
            COALESCE(SUM(amount_xof), 0) AS total_amount
       FROM unified
      WHERE occurred_on >= NOW() - INTERVAL '30 days'
        AND status = 'success'
      GROUP BY occurred_on::date
      ORDER BY occurred_on::date`,
    [],
  );

  return {
    mybudjet: {
      transactionCount: Number(mybudjet.rows[0]?.transaction_count || 0),
      totalAmount: Number(mybudjet.rows[0]?.total_amount || 0),
    },
    enterprise: {
      transactionCount: Number(enterprise.rows[0]?.transaction_count || 0),
      totalAmount: Number(enterprise.rows[0]?.total_amount || 0),
    },
    successBreakdown: breakdown.rows.map((row) => ({
      status: row.status,
      count: Number(row.count),
      totalAmount: Number(row.total_amount),
    })),
    dailyEvolution: daily.rows.map((row) => ({
      date: row.date,
      count: Number(row.count),
      totalAmount: Number(row.total_amount),
    })),
  };
}

module.exports = { getPaymentsSupervision, getPaymentStatistics, periodStart };
