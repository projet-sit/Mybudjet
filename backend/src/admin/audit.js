const db = require('../config/db');

const SECRET_KEY = /(pass(word)?|token|secret|backup|cookie|authorization|totp|api.?key|card)/i;

function redact(value, depth = 0) {
  if (depth > 5) return '[truncated]';
  if (Array.isArray(value)) return value.slice(0, 100).map((item) => redact(item, depth + 1));
  if (!value || typeof value !== 'object') {
    if (typeof value === 'string') return value.slice(0, 1000);
    return value;
  }
  return Object.fromEntries(Object.entries(value).slice(0, 100).map(([key, item]) => [
    key,
    SECRET_KEY.test(key) ? '[redacted]' : redact(item, depth + 1),
  ]));
}

async function writeAudit({ adminId = null, action, targetType = null, targetId = null, before = null, after = null, ip = '', userAgent = '' }) {
  await db.query(
    `INSERT INTO admin_audit_log
      (admin_id, action, target_type, target_id, before_data, after_data, ip_address, user_agent)
     VALUES ($1,$2,$3,$4,$5::jsonb,$6::jsonb,$7,$8)`,
    [adminId, action, targetType, targetId, before == null ? null : JSON.stringify(redact(before)), after == null ? null : JSON.stringify(redact(after)), String(ip).slice(0, 64), String(userAgent).slice(0, 512)]
  );
}

module.exports = { writeAudit, redact };
