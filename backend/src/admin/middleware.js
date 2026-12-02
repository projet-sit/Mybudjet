const jwt = require('jsonwebtoken');
const crypto = require('node:crypto');
const { readAdminConfig } = require('./config');
const { hmacHex, safeEqualHex } = require('./security');
const db = require('../config/db');
const { writeAudit } = require('./audit');

function sendError(res, status, code) {
  return res.status(status).json({ success: false, error: { code } });
}

async function rejectChallenge(req, res, status, code) {
  const ip = String(req.ip || '').replace(/^::ffff:/, '').slice(0, 64);
  try {
    await writeAudit({ action: 'auth.challenge.rejected', targetType: 'route', targetId: String(req.originalUrl || req.path).slice(0, 128), ip, userAgent: req.get('user-agent') });
  } catch (_) { return sendError(res, 500, 'ADMIN_AUDIT_UNAVAILABLE'); }
  return sendError(res, status, code);
}

function cookieValue(req, name) {
  const raw = req.headers.cookie || '';
  for (const part of raw.split(';')) {
    const [key, ...value] = part.trim().split('=');
    if (key === name) {
      try { return decodeURIComponent(value.join('=')); } catch (_) { return null; }
    }
  }
  return null;
}

async function adminReady(_req, res, next) {
  const config = readAdminConfig();
  if (!config.enabled) return sendError(res, 503, 'ADMIN_NOT_CONFIGURED');
  const address = String(_req.ip || '').replace(/^::ffff:/, '');
  if (config.ipAllowlist.length && !config.ipAllowlist.includes(address)) {
    try {
      await writeAudit({ action: 'auth.access.ip_denied', targetType: 'ip', targetId: address, ip: address, userAgent: _req.get('user-agent') });
    } catch (_) { return sendError(res, 500, 'ADMIN_AUDIT_UNAVAILABLE'); }
    return sendError(res, 403, 'ADMIN_IP_DENIED');
  }
  return next();
}

async function csrfDoubleSubmit(req, res, next) {
  const cookie = cookieValue(req, 'admin_csrf');
  const header = req.get('x-admin-csrf');
  if (!cookie || !header || !safeEqualHex(
    crypto.createHash('sha256').update(cookie).digest('hex'),
    crypto.createHash('sha256').update(header).digest('hex')
  )) {
    const ip = String(req.ip || '').replace(/^::ffff:/, '').slice(0, 64);
    try {
      await writeAudit({ action: 'auth.csrf.rejected', targetType: 'route', targetId: String(req.originalUrl || req.path).slice(0, 128), ip, userAgent: req.get('user-agent') });
    } catch (_) { return sendError(res, 500, 'ADMIN_AUDIT_UNAVAILABLE'); }
    return sendError(res, 403, 'CSRF_INVALID');
  }
  req.adminCsrfToken = cookie;
  next();
}

async function verifyChallenge(req, res, next) {
  try {
    const config = readAdminConfig();
    const bearer = String(req.headers.authorization || '').match(/^Bearer\s+(.+)$/i);
    if (!bearer) return rejectChallenge(req, res, 401, 'AUTH_REQUIRED');
    const decoded = jwt.verify(bearer[1], config.jwtSecret, {
      audience: 'admin-challenge', issuer: config.issuer, algorithms: ['HS256'],
    });
    if (!['totp_login', 'totp_setup'].includes(decoded.purpose) || !decoded.jti || !decoded.sub) return rejectChallenge(req, res, 401, 'AUTH_INVALID');
    req.adminChallenge = { token: bearer[1], id: decoded.jti, adminId: decoded.sub, purpose: decoded.purpose };
    next();
  } catch (_) { return rejectChallenge(req, res, 401, 'AUTH_INVALID'); }
}

async function authenticateAdmin(req, res, next) {
  try {
    const config = readAdminConfig();
    const match = String(req.headers.authorization || '').match(/^Bearer\s+(.+)$/i);
    if (!match) return sendError(res, 401, 'AUTH_REQUIRED');
    const claims = jwt.verify(match[1], config.jwtSecret, {
      audience: 'admin', issuer: config.issuer, algorithms: ['HS256'],
    });
    if (!claims.sid || !claims.sub) return sendError(res, 401, 'AUTH_INVALID');
    const result = await db.query(
      `SELECT s.id, s.admin_id, s.last_activity_at, s.last_totp_verified_at, s.expires_at, a.email, a.role, a.status
       FROM admin_sessions s JOIN admins a ON a.id=s.admin_id
       WHERE s.id=$1 AND s.admin_id=$2 AND s.revoked_at IS NULL`, [claims.sid, claims.sub]
    );
    const session = result.rows[0];
    if (!session || session.status !== 'actif' || new Date(session.expires_at) <= new Date() || Date.now() - new Date(session.last_activity_at).getTime() > config.idleTtlSeconds * 1000) {
      if (session) await db.query('UPDATE admin_sessions SET revoked_at=now() WHERE id=$1 AND revoked_at IS NULL', [session.id]);
      return sendError(res, 401, 'SESSION_EXPIRED');
    }
    await db.query('UPDATE admin_sessions SET last_activity_at=now() WHERE id=$1', [session.id]);
    req.admin = { id: session.admin_id, email: session.email, role: session.role, sessionId: session.id, totpVerifiedAt: Math.floor(new Date(session.last_totp_verified_at).getTime() / 1000) };
    next();
  } catch (_) { return sendError(res, 401, 'AUTH_INVALID'); }
}

function requireAdminRole(...roles) {
  return (req, res, next) => {
    if (!req.admin) return sendError(res, 401, 'AUTH_REQUIRED');
    if (req.admin.role !== 'super_admin' && !roles.includes(req.admin.role)) return sendError(res, 403, 'PERMISSION_DENIED');
    next();
  };
}

function requireRecentTotp(maxAgeSeconds = 300) {
  return (req, res, next) => {
    const seconds = Number(req.admin && req.admin.totpVerifiedAt);
    if (!seconds || Date.now() / 1000 - seconds > maxAgeSeconds) return sendError(res, 403, 'TOTP_REAUTH_REQUIRED');
    next();
  };
}

module.exports = { adminReady, csrfDoubleSubmit, verifyChallenge, authenticateAdmin, requireAdminRole, requireRecentTotp, cookieValue, sendError };
