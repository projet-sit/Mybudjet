const db = require('../config/db');
const ApiError = require('../utils/ApiError');

/**
 * Email supervision for admin panel.
 * Tracks email delivery status, errors, and sends relays when safe.
 * Never exposes OTP codes or Brevo secrets in the frontend.
 */
async function getEmailSupervision(filters = {}) {
  try {
    const {
      period = 'all', // all, today, this_week, this_month
      type = 'all', // all, verification, otp, delivery, error, waiting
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
        whereClause.push('created_at >= $' + (whereValues.length + 1));
        whereValues.push(now.startOf('day'));
        break;
      case 'this_week':
        whereClause.push('created_at >= $' + (whereValues.length + 1));
        whereValues.push(now.startOf('week'));
        break;
      case 'this_month':
        whereClause.push('created_at >= $' + (whereValues.length + 1));
        whereValues.push(now.startOf('month'));
        break;
    }

    // Type filtering
    if (type === 'verification') {
      whereClause.push('type = \'verification\'');
    } else if (type === 'otp') {
      whereClause.push('type = \'otp\'');
    } else if (type === 'delivery') {
      whereClause.push('status = \'delivered\'');
    } else if (type === 'error') {
      whereClause.push('status = \'failed\'');
    } else if (type === 'waiting') {
      whereClause.push('status = \'pending\'');
    }

    // Search filtering
    if (search) {
      whereClause.push('(email ILIKE $' + (whereValues.length + 1) + ' OR error_message ILIKE $' + (whereValues.length + 2) + ')');
      whereValues.push(`%${search}%`);
      whereValues.push(`%${search}%`);
    }

    const whereString = whereClause.length > 0 ? 'WHERE ' + whereClause.join(' AND ') : '';

    // Count query
    const [countResult] = await db.query(
      `SELECT COUNT(*) AS total ${whereString}`,
      whereValues
    );
    const total = Number(countResult.rows[0]?.total || 0);

    // Data query
    const [dataResult] = await db.query(
      `SELECT id, type, email, status, error_code, error_message, created_at, retry_count
       FROM email_log ${whereString}
       ORDER BY created_at DESC
       LIMIT $${whereValues.length + 1} OFFSET $${whereValues.length + 2}`,
      [...whereValues, pageSize, offset]
    );

    const emails = dataResult.rows.map(row => ({
      id: row.id,
      type: row.type,
      email: row.email,
      status: row.status,
      errorCode: row.error_code || null,
      // ERROR: Never expose OTP codes in frontend
      // errorOtp: row.error_otp, // SECURITY: suppressed
      errorMessage: row.error_message ? 'Erreur technique' : null, // Masked for security
      date: row.created_at,
      retryCount: row.retry_count || 0,
    }));

    return {
      emails,
      total,
      page,
      pageSize,
      totalPages: Math.ceil(total / pageSize),
    };
  } catch (error) {
    console.error('Error getting email supervision:', error);
    throw error;
  }
}

/**
 * Get email statistics summary
 */
async function getEmailStatistics(filters = {}) {
  try {
    const { period = 'all' } = filters;
    const now = new Date();
    const whereValues = [];

    let dateCondition = '';
    switch (period) {
      case 'today':
        dateCondition = 'created_at >= $' + (whereValues.length + 1);
        whereValues.push(now.startOf('day'));
        break;
      case 'this_week':
        dateCondition = 'created_at >= $' + (whereValues.length + 1);
        whereValues.push(now.startOf('week'));
        break;
      case 'this_month':
        dateCondition = 'created_at >= $' + (whereValues.length + 1);
        whereValues.push(now.startOf('month'));
        break;
    }

    const whereString = dateCondition ? 'WHERE ' + dateCondition : '';

    // Email type breakdown
    const [typeBreakdown] = await db.query(
      `SELECT type, status, COUNT(*) AS count
       FROM email_log ${whereString}
       GROUP BY type, status`,
      whereValues
    );

    // Error summary
    const [errorSummary] = await db.query(
      `SELECT error_code, error_message, COUNT(*) AS count
       FROM email_log
       WHERE status = 'failed' ${whereString}
       GROUP BY error_code, error_message`,
      whereValues
    );

    // Daily evolution
    const [dailyEvolution] = await db.query(
      `SELECT 
         created_at::date AS date,
         COUNT(*) AS count,
         COUNT(CASE WHEN status = 'delivered' THEN 1 END) AS delivered,
         COUNT(CASE WHEN status = 'failed' THEN 1 END) AS failed
       FROM email_log
       ${whereString}
       GROUP BY created_at::date
       ORDER BY created_at::date
       LIMIT 30`,
      whereValues
    );

    return {
      typeBreakdown: typeBreakdown.rows || [],
      errorSummary: errorSummary.rows || [],
      dailyEvolution: dailyEvolution.rows || [],
    };
  } catch (error) {
    console.error('Error getting email statistics:', error);
    throw error;
  }
}

/**
 * Retry a failed email send (when safe)
 */
async function retryEmail(emailId) {
  try {
    // In a real implementation, this would trigger an email send
    // For now, we just update the retry count and status
    await db.query(
      `UPDATE email_log SET retry_count = retry_count + 1, status = 'pending', updated_at = now() WHERE id = $1`,
      [emailId]
    );
    return { success: true, message: 'Email retry queued' };
  } catch (error) {
    console.error('Error retrying email:', error);
    throw error;
  }
}

module.exports = { getEmailSupervision, getEmailStatistics, retryEmail };