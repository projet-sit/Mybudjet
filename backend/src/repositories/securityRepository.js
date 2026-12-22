const db = require('../config/db');

async function getSummary() {
  const [events, blocks, queue] = await Promise.all([
    db.query(
      `SELECT event_type,severity,count(*)::int AS count FROM security_events
       WHERE occurred_at >= now()-interval '24 hours' GROUP BY event_type,severity`
    ),
    db.query('SELECT count(*)::int AS count FROM security_ip_blocks WHERE unblocked_at IS NULL AND expires_at > now()'),
    db.query("SELECT count(*)::int AS pending FROM security_alert_outbox WHERE status IN ('pending','sending')"),
  ]);
  const byType = Object.fromEntries(events.rows.map((row) => [row.event_type, Number(row.count)]));
  const bySeverity = Object.fromEntries(events.rows.reduce((map, row) => map.set(row.severity, (map.get(row.severity) || 0) + Number(row.count)), new Map()));
  return {
    connections: (byType.new_login || 0) + (byType.unusual_login || 0),
    unusualConnections: byType.unusual_login || 0,
    failedLogins: byType.authentication_failed || 0,
    threats: Object.entries(bySeverity).filter(([severity]) => ['HIGH', 'CRITICAL'].includes(severity)).reduce((sum, [, count]) => sum + count, 0),
    automatedActivity: byType.automated_activity || 0,
    criticalIncidents: bySeverity.CRITICAL || 0,
    blockedIps: Number(blocks.rows[0]?.count || 0),
    pendingNotifications: Number(queue.rows[0]?.pending || 0),
  };
}

async function listEvents({ page = 1, pageSize = 50, type, severity, outcome, from, to } = {}) {
  const values = [];
  const filters = [];
  if (type) { values.push(type); filters.push(`event_type=$${values.length}`); }
  if (severity) { values.push(severity); filters.push(`severity=$${values.length}`); }
  if (outcome) { values.push(outcome); filters.push(`outcome=$${values.length}`); }
  if (from) { values.push(from); filters.push(`occurred_at >= $${values.length}`); }
  if (to) { values.push(to); filters.push(`occurred_at <= $${values.length}`); }
  const where = filters.length ? `WHERE ${filters.join(' AND ')}` : '';
  const count = await db.query(`SELECT count(*)::int AS count FROM security_events ${where}`, values);
  const pageValues = [...values, pageSize, (page - 1) * pageSize];
  const rows = await db.query(
    `SELECT id,event_type AS type,severity,source,user_id AS "userId",
            ip_address AS ip,country_code AS country,user_agent AS "userAgent",http_method AS method,
            route_path AS path,http_status AS status,outcome,details,occurred_at AS "occurredAt"
     FROM security_events ${where} ORDER BY occurred_at DESC,id DESC
     LIMIT $${pageValues.length - 1} OFFSET $${pageValues.length}`,
    pageValues
  );
  return { rows: rows.rows, total: Number(count.rows[0]?.count || 0), page, pageSize };
}

async function listBlocks({ activeOnly = false, limit = 100 } = {}) {
  const result = await db.query(
    `SELECT id,ip_address AS ip,reason,attempt_count AS attempts,expires_at AS "expiresAt",
            created_at AS "createdAt",unblocked_at AS "unblockedAt"
     FROM security_ip_blocks ${activeOnly ? 'WHERE unblocked_at IS NULL AND expires_at > now()' : ''}
     ORDER BY created_at DESC LIMIT $1`, [limit]
  );
  return result.rows;
}

async function activeBlock(ip) {
  const result = await db.query(
    'SELECT id,ip_address,reason,attempt_count,expires_at FROM security_ip_blocks WHERE ip_address=$1 AND unblocked_at IS NULL AND expires_at > now() ORDER BY created_at DESC LIMIT 1',
    [ip]
  );
  return result.rows[0] || null;
}

async function requestUnblock({ ip, chatId }) {
  if (!(await activeBlock(ip))) return null;
  const result = await db.query(
    `INSERT INTO security_admin_actions(action_type,ip_address,telegram_chat_id,expires_at)
     VALUES('unblock_ip',$1,$2,now()+interval '5 minutes') RETURNING id,expires_at`, [ip, String(chatId)]
  );
  return result.rows[0] || null;
}

async function confirmUnblock({ requestId, chatId }) {
  return db.withTransaction(async (tx) => {
    const result = await tx.query(
      `SELECT id,ip_address,status,expires_at FROM security_admin_actions
       WHERE id=$1 AND action_type='unblock_ip' AND telegram_chat_id=$2 FOR UPDATE`,
      [requestId, String(chatId)]
    );
    const action = result.rows[0];
    if (!action || action.status !== 'pending') return { status: 'invalid' };
    if (new Date(action.expires_at) <= new Date()) {
      await tx.query("UPDATE security_admin_actions SET status='expired' WHERE id=$1", [action.id]);
      return { status: 'expired' };
    }
    const updated = await tx.query(
      `UPDATE security_ip_blocks SET unblocked_at=now()
       WHERE ip_address=$1 AND unblocked_at IS NULL AND expires_at > now() RETURNING id`, [action.ip_address]
    );
    if (!updated.rows[0]) return { status: 'not_blocked' };
    await tx.query("UPDATE security_admin_actions SET status='completed',confirmed_at=now(),completed_at=now() WHERE id=$1", [action.id]);
    return { status: 'completed', ip: action.ip_address, blockId: updated.rows[0].id };
  });
}

async function recordManualBlock({ ip, reason, minutes, attempts = 0 }) {
  return db.withTransaction(async (tx) => {
    await tx.query('UPDATE security_ip_blocks SET unblocked_at=now() WHERE ip_address=$1 AND unblocked_at IS NULL AND expires_at <= now()', [ip]);
    const result = await tx.query(
      `INSERT INTO security_ip_blocks(ip_address,reason,attempt_count,expires_at)
       VALUES($1,$2,$3,now()+($4 * interval '1 minute')) RETURNING id,expires_at`,
      [ip, reason, attempts, minutes]
    );
    return result.rows[0] || null;
  });
}

async function unblockByAdmin({ blockId, adminId }) {
  const result = await db.query(
    `UPDATE security_ip_blocks SET unblocked_at=now(),unblocked_by=$2
     WHERE id=$1 AND unblocked_at IS NULL AND expires_at > now() RETURNING ip_address`,
    [blockId, adminId]
  );
  return result.rows[0] || null;
}

module.exports = { getSummary, listEvents, listBlocks, activeBlock, requestUnblock, confirmUnblock, recordManualBlock, unblockByAdmin };
