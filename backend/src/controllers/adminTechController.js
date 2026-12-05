const db = require('../config/db');
const { spawn } = require('child_process');
const crypto = require('node:crypto');

/**
 * Technical supervision for admin panel.
 * Platform status, API health, service availability.
 * Never exposes secrets, keys, or environment variables.
 */
async function getPlatformStatus() {
  try {
    // Database connectivity check
    const dbResult = await db.query(
      'SELECT 1 AS connected, current_database() AS database_name, current_user AS database_user'
    );

    // Check admin system health
    const adminCountResult = await db.query(
      'SELECT COUNT(*) AS total_admins FROM admins WHERE status = \'actif\''
    );

    const activeAdmins = adminCountResult.rows[0]?.total_admins || 0;

    // Check recent admin activity (last 24h)
    const recentAdminActivity = await db.query(
      `SELECT COUNT(*) AS active_sessions
       FROM admin_sessions
       WHERE revoked_at IS NULL
         AND expires_at > NOW()
         AND last_activity_at > NOW() - INTERVAL '24 hours'`
    );

    // Check pending subscriptions
    const pendingSubsResult = await db.query(`
      SELECT COUNT(*) AS pending_subscriptions
      FROM enterprise_subscriptions
      WHERE status = 'active'
    `);

    // Check database connection pool status
    const poolInfoResult = await db.query(`
      SELECT COUNT(*)::int AS active_connections
      FROM pg_stat_activity
      WHERE datname = current_database()
    `);

    // Get subscription plans count
    const plansResult = await db.query(
      'SELECT COUNT(*) AS total_plans FROM subscription_plans WHERE is_active = true'
    );

    // Get recent audit log count (last 24h)
    const recentAudit = await db.query(
      `SELECT COUNT(*) AS audit_entries_24h
       FROM admin_audit_log
       WHERE created_at > NOW() - INTERVAL '24 hours'`
    );

    // Calculate health indicators
    const dbHealth = dbResult.rows[0]?.connected ? 'operationnel' : 'dégradé';
    
    const adminHealth = activeAdmins > 0 ? 'operationnel' : 'attention_necessaire';
    
    const subscriptionHealth = pendingSubsResult.rows[0]?.pending_subscriptions > 0 
      ? 'degradé' 
      : 'operationnel';

    return {
      database: {
        status: dbHealth,
        name: dbResult.rows[0]?.database_name || 'unknown',
        activeAdmins: activeAdmins,
        activeConnections: Number(poolInfoResult.rows[0]?.active_connections || 0),
      },
      administration: {
        status: adminHealth,
        activeAdmins,
        recentActivity: Number(recentAdminActivity.rows[0]?.active_sessions || 0),
      },
      subscriptions: {
        status: subscriptionHealth,
        activeCount: Number(pendingSubsResult.rows[0]?.pending_subscriptions || 0),
        totalPlans: Number(plansResult.rows[0]?.total_plans || 0),
      },
      audit: {
        entries24h: Number(recentAudit.rows[0]?.audit_entries_24h || 0),
      },
      timestamp: new Date().toISOString(),
    };
  } catch (error) {
    console.error('Error getting platform status:', error);
    // Return minimal safe status on error
    return {
      database: { status: 'indisponible', error: 'Unable to check' },
      administration: { status: 'indisponible', activeAdmins: 0 },
      subscriptions: { status: 'indisponible', activeCount: 0, totalPlans: 0 },
      audit: { entries24h: 0 },
      timestamp: new Date().toISOString(),
    };
  }
}

/**
 * API health check
 */
async function apiHealthCheck() {
  try {
    const dbResult = await db.query('SELECT 1 AS healthy');
    return {
      api: 'healthy',
      database: 'healthy',
      timestamp: new Date().toISOString(),
    };
  } catch (error) {
    return {
      api: 'degraded',
      database: 'unhealthy',
      error: error.message,
      timestamp: new Date().toISOString(),
    };
  }
}

/**
 * Get system resource usage (safe, no secrets)
 */
async function getSystemUsage() {
  try {
    // Get database size info
    const dbSize = await db.query(`
      SELECT 
        pg_size_pretty(pg_database_size(current_database())) AS database_size,
        pg_database_size(current_database()) AS database_size_bytes
    `);

    // Get table counts
    const tableCounts = await db.query(`
      SELECT 
        schemaname,
        tablename,
        n_live_tup AS live_tuples
      FROM pg_tables 
      JOIN pg_stat_user_tables USING (schemaname, tablename)
      WHERE schemaname = 'public'
      ORDER BY n_live_tup DESC
      LIMIT 10
    `);

    return {
      databaseSize: dbSize.rows[0]?.database_size || 'unknown',
      topTables: tableCounts.rows || [],
    };
  } catch (error) {
    console.error('Error getting system usage:', error);
    return { error: 'Unable to retrieve' };
  }
}

module.exports = { getPlatformStatus, apiHealthCheck, getSystemUsage };