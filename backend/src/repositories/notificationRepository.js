const { query } = require('../config/db');

const THRESHOLDS = [
  { value: 50, severity: 'info', title: 'Budget à mi-parcours', text: 'La moitié du budget est utilisée.' },
  { value: 75, severity: 'warning', title: 'Budget bientôt atteint', text: 'Trois quarts du budget sont utilisés.' },
  { value: 90, severity: 'important', title: 'Budget presque atteint', text: '90 % du budget sont utilisés.' },
  { value: 100, severity: 'reached', title: 'Budget atteint', text: 'La limite de ce budget est atteinte.' },
  { value: 101, severity: 'exceeded', title: 'Budget dépassé', text: 'Les dépenses ont dépassé la limite de ce budget.' },
];

function toNotification(row) {
  return {
    id: row.id,
    walletId: row.wallet_id,
    budgetId: row.budget_id,
    periodType: row.period_type,
    periodStart: String(row.period_start).slice(0, 10),
    periodEnd: String(row.period_end).slice(0, 10),
    threshold: Number(row.threshold),
    severity: row.severity,
    title: row.title,
    message: row.message,
    createdAt: row.created_at,
    readAt: row.read_at,
  };
}

/** Runs inside the transaction that changed spending; the wallet row lock serializes crossings. */
async function evaluateBudgetThresholds(client, { walletId, userId, date }) {
  const budgets = await client.query(
    `SELECT id, category, category_id, limit_amount, period_type, start_date, end_date
     FROM budgets
     WHERE wallet_id = $1 AND user_id = $2 AND status = 'active'
       AND start_date <= $3 AND end_date >= $3
     ORDER BY id`,
    [walletId, userId, date],
  );
  const created = [];
  for (const budget of budgets.rows) {
    const spentResult = await client.query(
      `SELECT COALESCE(SUM(amount), 0) AS spent
       FROM transactions
       WHERE wallet_id = $1 AND type = 'expense'
         AND date >= $2 AND date <= $3
         AND (category_id = $4 OR (category_id IS NULL AND category = $5))`,
      [walletId, budget.start_date, budget.end_date, budget.category_id, budget.category],
    );
    const spent = BigInt(spentResult.rows[0].spent || 0);
    const limit = BigInt(budget.limit_amount);
    for (const threshold of THRESHOLDS) {
      const reached = threshold.value === 101
        ? spent > limit
        : spent * 100n >= limit * BigInt(threshold.value);
      if (!reached) continue;
      const { rows } = await client.query(
        `INSERT INTO notifications (
           user_id, wallet_id, budget_id, period_type, period_start, period_end,
           threshold, severity, title, message
         ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
         ON CONFLICT (budget_id, period_start, period_end, threshold) DO NOTHING
         RETURNING *`,
        [
          userId,
          walletId,
          budget.id,
          budget.period_type,
          budget.start_date,
          budget.end_date,
          threshold.value,
          threshold.severity,
          threshold.title,
          `« ${budget.category} » : ${threshold.text} ${spent.toLocaleString('fr-FR')} FCFA sur ${limit.toLocaleString('fr-FR')} FCFA.`,
        ],
      );
      if (rows[0]) created.push(toNotification(rows[0]));
    }
  }
  return created;
}

async function list(userId, { limit = 50, before } = {}) {
  const boundedLimit = Math.max(1, Math.min(100, Number(limit) || 50));
  const params = [userId];
  let cursor = '';
  if (before) {
    params.push(before);
    cursor = `AND created_at < $${params.length}`;
  }
  params.push(boundedLimit);
  const { rows } = await query(
    `SELECT * FROM notifications WHERE user_id = $1 ${cursor}
     ORDER BY created_at DESC, id DESC LIMIT $${params.length}`,
    params,
  );
  const unread = await query(
    'SELECT COUNT(*) AS count FROM notifications WHERE user_id = $1 AND read_at IS NULL',
    [userId],
  );
  return { notifications: rows.map(toNotification), unreadCount: Number(unread.rows[0].count) };
}

async function markRead(userId, notificationId) {
  const { rows } = await query(
    `UPDATE notifications SET read_at = COALESCE(read_at, now())
     WHERE id = $1 AND user_id = $2 RETURNING *`,
    [notificationId, userId],
  );
  return rows[0] ? toNotification(rows[0]) : null;
}

async function remove(userId, notificationId) {
  const { rowCount } = await query(
    'DELETE FROM notifications WHERE id = $1 AND user_id = $2',
    [notificationId, userId],
  );
  return rowCount > 0;
}

module.exports = { evaluateBudgetThresholds, list, markRead, remove, toNotification };
