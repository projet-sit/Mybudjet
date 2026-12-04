const db = require('../config/db');
const ApiError = require('../utils/ApiError');

/**
 * Dashboard summary for admin panel.
 * Provides comprehensive metrics about the MyBudget platform.
 * 
 * NOTE: All financial data separates MyBudjet subscription revenues
 * from enterprise customer transaction volumes. Never mixed.
 */
async function getDashboardSummary() {
  try {
    // Users metrics
    const [usersResult] = await db.query(`
      SELECT 
        COUNT(*) AS total_users,
        COUNT(CASE WHEN status = 'actif' THEN 1 END) AS active_users,
        COUNT(CASE WHEN status = 'suspendu' THEN 1 END) AS suspended_users,
        COUNT(CASE WHEN created_at >= NOW() - INTERVAL '1 day' THEN 1 END) AS new_users_today,
        COUNT(CASE WHEN created_at >= NOW() - INTERVAL '1 week' THEN 1 END) AS new_users_this_week,
        COUNT(CASE WHEN created_at >= NOW() - INTERVAL '1 month' THEN 1 END) AS new_users_this_month
      FROM users
    `);

    // Enterprises metrics
    const [enterprisesResult] = await db.query(`
      SELECT 
        COUNT(*) AS total_companies,
        COUNT(CASE WHEN status = 'active' THEN 1 END) AS active_companies,
        COUNT(CASE WHEN status = 'suspended' THEN 1 END) AS suspended_companies,
        COUNT(CASE WHEN subscription_status = 'trial' THEN 1 END) AS trials_in_progress,
        COUNT(CASE WHEN subscription_status = 'active' THEN 1 END) AS active_subscriptions,
        COUNT(CASE WHEN subscription_status = 'canceled' THEN 1 END) AS canceled_subscriptions,
        COUNT(CASE WHEN subscription_status = 'expired' THEN 1 END) AS expired_subscriptions
      FROM enterprise_profiles
    `);

    // Subscription revenue (MyBudjet only - not enterprise transactions)
    const [revenueResult] = await db.query(`
      SELECT 
        COALESCE(SUM(amount_xof), 0) AS total_revenue,
        COUNT(*) AS transaction_count
      FROM transactions
      WHERE category = 'subscription_revenue'
      AND occurred_on >= NOW() - INTERVAL '1 month'
    `);

    // Enterprise transaction volume (separate - not MyBudjet revenue)
    const [enterpriseVolumeResult] = await db.query(`
      SELECT 
        COALESCE(SUM(amount_xof), 0) AS total_enterprise_volume,
        COUNT(*) AS enterprise_transaction_count
      FROM enterprise_transactions
      WHERE occurred_on >= NOW() - INTERVAL '1 month'
    `);

    // Account status breakdown
    const [accountStatusResult] = await db.query(`
      SELECT 
        status,
        COUNT(*) AS count
      FROM admins
      GROUP BY status
    `);

    // Recent activity (last 10 admin actions)
    const [recentActivityResult] = await db.query(`
      SELECT id, action, target_type, target_id, created_at, ip_address
      FROM admin_audit_log
      ORDER BY created_at DESC
      LIMIT 10
    `);

    // Active subscriptions count
    const [activeSubsResult] = await db.query(`
      SELECT COUNT(*) AS active_subscription_count
      FROM enterprise_subscriptions
      WHERE status = 'active'
    `);

    // Total users count from users table
    const totalUsers = usersResult.rows[0]?.total_users || 0;

    return {
      users: {
        total: totalUsers,
        active: usersResult.rows[0]?.active_users || 0,
        suspended: usersResult.rows[0]?.suspended_users || 0,
        newToday: usersResult.rows[0]?.new_users_today || 0,
        newThisWeek: usersResult.rows[0]?.new_users_this_week || 0,
        newThisMonth: usersResult.rows[0]?.new_users_this_month || 0,
      },
      companies: {
        total: enterprisesResult.rows[0]?.total_companies || 0,
        active: enterprisesResult.rows[0]?.active_companies || 0,
        suspended: enterprisesResult.rows[0]?.suspended_companies || 0,
        trialsInProgress: enterprisesResult.rows[0]?.trials_in_progress || 0,
        activeSubscriptions: enterprisesResult.rows[0]?.active_subscriptions || 0,
        canceledSubscriptions: enterprisesResult.rows[0]?.canceled_subscriptions || 0,
        expiredSubscriptions: enterprisesResult.rows[0]?.expired_subscriptions || 0,
      },
      revenues: {
        mybudjetSubscriptionRevenue: Number(revenueResult.rows[0]?.total_revenue || 0),
        mybudjetTransactionCount: Number(revenueResult.rows[0]?.transaction_count || 0),
        // Enterprise transaction volume - separate from MyBudjet revenue
        enterpriseTransactionVolume: Number(enterpriseVolumeResult.rows[0]?.total_enterprise_volume || 0),
        enterpriseTransactionCount: Number(enterpriseVolumeResult.rows[0]?.enterprise_transaction_count || 0),
      },
      accountStatus: accountStatusResult.rows || [],
      recentActivity: recentActivityResult.rows || [],
      activeSubscriptions: activeSubsResult.rows[0]?.active_subscription_count || 0,
    };
  } catch (error) {
    console.error('Error getting dashboard summary:', error);
    throw error;
  }
}

module.exports = { getDashboardSummary };