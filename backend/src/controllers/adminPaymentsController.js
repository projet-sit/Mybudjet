const db = require('../config/db');
const ApiError = require('../utils/ApiError');

/**
 * Payments supervision for admin panel.
 * Displays MyBudjet subscription payments and enterprise SasPay transactions
 * strictly separated - never mix enterprise transactions as MyBudjet revenue.
 */
async function getPaymentsSupervision(filters = {}) {
  try {
    const {
      period = 'all', // all, today, this_week, this_month, this_year
      type = 'all', // all, mybudjet, enterprise, successful, failed, pending
      search = '',
      page = 1,
      pageSize = 50,
    } = filters;

    const offset = (page - 1) * pageSize;
    const whereClause = [];
    const whereValues = [];
    let countCondition = '';
    let dataCondition = '';

    // Time period filtering
    const now = new Date();
    switch (period) {
      case 'today':
        whereClause.push('occurred_on >= $' + (whereValues.length + 1));
        whereValues.push(now.startOf('day'));
        break;
      case 'this_week':
        whereClause.push('occurred_on >= $' + (whereValues.length + 1));
        whereValues.push(now.startOf('week'));
        break;
      case 'this_month':
        whereClause.push('occurred_on >= $' + (whereValues.length + 1));
        whereValues.push(now.startOf('month'));
        break;
      case 'this_year':
        whereClause.push('occurred_on >= $' + (whereValues.length + 1));
        whereValues.push(now.startOf('year'));
        break;
    }

    // Type filtering - separate MyBudjet from enterprise
    if (type === 'mybudjet') {
      whereClause.push('category = \'subscription_revenue\'');
    } else if (type === 'enterprise') {
      whereClause.push('type = \'enterprise_transactions\'');
    } else if (type === 'successful') {
      whereClause.push('status = \'success\'');
    } else if (type === 'failed') {
      whereClause.push('status = \'failed\'');
    } else if (type === 'pending') {
      whereClause.push('status = \'pending\'');
    }

    // Search filtering
    if (search) {
      whereClause.push('(reference ILIKE $' + (whereValues.length + 1) + ' OR user_email ILIKE $' + (whereValues.length + 2) + ')');
      whereValues.push(`%${search}%`);
      whereValues.push(`%${search}%`);
    }

    // Build final WHERE clause
    const whereString = whereClause.length > 0 ? 'WHERE ' + whereClause.join(' AND ') : '';

    // Count query
    const [countResult] = await db.query(
      `SELECT COUNT(*) AS total ${whereString}`,
      whereValues
    );
    const total = Number(countResult.rows[0]?.total || 0);

    // Data query
    const [dataResult] = await db.query(
      `SELECT id, type, category, amount_xof, currency, reference, status, 
              occurred_on, created_at, user_email, profile_id,
              CASE WHEN type = 'enterprise_transactions' THEN 'enterprise' ELSE 'mybudjet' END as source
       FROM payments
       ${whereString}
       ORDER BY occurred_on DESC
       LIMIT $${whereValues.length + 1} OFFSET $${whereValues.length + 2}`,
      [...whereValues, pageSize, offset]
    );

    const transactions = dataResult.rows.map(row => ({
      id: row.id,
      source: row.source,
      type: row.type,
      category: row.category,
      amount: Number(row.amount_xof),
      currency: row.currency || 'XOF',
      reference: row.reference || '-',
      status: row.status || 'unknown',
      date: row.occurred_on || row.created_at,
      userEmail: row.user_email || '-',
      profileId: row.profile_id || '-',
    }));

    return {
      transactions,
      total,
      page,
      pageSize,
      totalPages: Math.ceil(total / pageSize),
    };
  } catch (error) {
    console.error('Error getting payments supervision:', error);
    throw error;
  }
}

/**
 * Get payment statistics summary
 */
async function getPaymentStatistics(filters = {}) {
  try {
    const { period = 'all' } = filters;
    const now = new Date();
    const whereValues = [];

    let dateCondition = '';
    switch (period) {
      case 'today':
        dateCondition = 'occurred_on >= $' + (whereValues.length + 1);
        whereValues.push(now.startOf('day'));
        break;
      case 'this_week':
        dateCondition = 'occurred_on >= $' + (whereValues.length + 1);
        whereValues.push(now.startOf('week'));
        break;
      case 'this_month':
        dateCondition = 'occurred_on >= $' + (whereValues.length + 1);
        whereValues.push(now.startOf('month'));
        break;
      case 'this_year':
        dateCondition = 'occurred_on >= $' + (whereValues.length + 1);
        whereValues.push(now.startOf('year'));
        break;
    }

    const whereString = dateCondition ? 'WHERE ' + dateCondition : '';

    // MyBudjet subscription revenue stats
    const [mybudjetStats] = await db.query(
      `SELECT 
         COUNT(*) AS transaction_count,
         COALESCE(SUM(amount_xof), 0) AS total_amount
       FROM payments
       WHERE category = 'subscription_revenue' ${whereString}`,
      whereValues
    );

    // Enterprise transaction stats
    const [enterpriseStats] = await db.query(
      `SELECT 
         COUNT(*) AS transaction_count,
         COALESCE(SUM(amount_xof), 0) AS total_amount
       FROM payments
       WHERE type = 'enterprise_transactions' ${whereString}`,
      whereValues
    );

    // Success/failure breakdown
    const [successBreakdown] = await db.query(
      `SELECT status, COUNT(*) AS count, COALESCE(SUM(amount_xof), 0) AS total_amount
       FROM payments
       ${whereString}
       GROUP BY status`,
      whereValues
    );

    // Daily evolution (last 30 days by default)
    const [dailyEvolution] = await db.query(
      `SELECT 
         occurred_on::date AS date,
         COUNT(*) AS count,
         COALESCE(SUM(amount_xof), 0) AS total_amount
       FROM payments
       WHERE occurred_on >= NOW() - INTERVAL '30 days'
       GROUP BY occurred_on::date
       ORDER BY occurred_on::date`,
      []
    );

    return {
      mybudjet: {
        transactionCount: Number(mybudjetStats.rows[0]?.transaction_count || 0),
        totalAmount: Number(mybudjetStats.rows[0]?.total_amount || 0),
      },
      enterprise: {
        transactionCount: Number(enterpriseStats.rows[0]?.transaction_count || 0),
        totalAmount: Number(enterpriseStats.rows[0]?.total_amount || 0),
      },
      successBreakdown: successBreakdown.rows || [],
      dailyEvolution: dailyEvolution.rows || [],
    };
  } catch (error) {
    console.error('Error getting payment statistics:', error);
    throw error;
  }
}

module.exports = { getPaymentsSupervision, getPaymentStatistics };