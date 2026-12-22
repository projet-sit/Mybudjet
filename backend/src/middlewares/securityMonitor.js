const db = require('../config/db');
const { isIP } = require('node:net');
const { recordSecurityEvent, fingerprintAccount } = require('../services/securityEventService');
const { classifyUserAgent, detectRequestSignals, classifyResponse } = require('../services/securityDetection');

const blockedIps = new Map();
const requestsByIp = new Map();
const WINDOW_MS = 5 * 60 * 1000;
const REQUEST_ALERT_THRESHOLD = 300;
const BRUTE_FORCE_THRESHOLD = 10;
let lastBlockRefresh = 0;
let refreshingBlocks = null;

function normalizeIp(value) {
  return String(value || '').replace(/^::ffff:/i, '').slice(0, 64);
}

function isLoginPath(req) {
  return /(?:^|\/)auth\/login$/.test(String(req.originalUrl || req.path || '').split('?')[0]);
}

function bestEffortEvent(event) {
  void recordSecurityEvent(event).catch(() => {});
}

async function recordCompletedRequest(event) {
  const stored = await recordSecurityEvent(event);
  if (!event.userId || !['financial_delete', 'financial_write'].includes(event.type)) return;
  const budgetMutation = event.type === 'financial_write' && /\/budgets(?:\/|$)/i.test(event.path || '');
  if (event.type !== 'financial_delete' && !budgetMutation) return;
  const pattern = event.type === 'financial_delete' ? 'financial_delete' : 'financial_write';
  const count = await db.query(
    `SELECT count(*)::int AS count FROM security_events
     WHERE user_id=$1 AND event_type=$2 AND occurred_at >= now()-interval '5 minutes'`, [event.userId, pattern]
  );
  const limit = event.type === 'financial_delete' ? 10 : 25;
  if (Number(count.rows[0]?.count || 0) < limit) return;
  const previous = await db.query(
    `SELECT id FROM security_events WHERE user_id=$1 AND event_type='suspicious_financial_activity'
      AND occurred_at >= now()-interval '15 minutes' LIMIT 1`, [event.userId]
  );
  if (previous.rows[0]) return;
  await recordSecurityEvent({
    ...event, type: 'suspicious_financial_activity', severity: 'HIGH', outcome: 'review_required',
    details: { requestCount: Number(count.rows[0].count), windowMinutes: 5, detector: pattern === 'financial_delete' ? 'bulk_deletion' : 'repeated_budget_changes' },
  });
  return stored;
}

async function refreshActiveBlocks(force = false) {
  if (refreshingBlocks) return refreshingBlocks;
  if (!force && Date.now() - lastBlockRefresh < 15_000) return;
  refreshingBlocks = (async () => {
    try {
      const result = await db.query('SELECT ip_address,expires_at FROM security_ip_blocks WHERE expires_at > now() AND unblocked_at IS NULL');
      const active = new Set();
      for (const row of result.rows) {
        const ip = normalizeIp(row.ip_address);
        const expiresAt = new Date(row.expires_at).getTime();
        if (ip && expiresAt > Date.now()) {
          active.add(ip);
          blockedIps.set(ip, expiresAt);
        }
      }
      for (const ip of blockedIps.keys()) if (!active.has(ip)) blockedIps.delete(ip);
      lastBlockRefresh = Date.now();
    } catch (_) {
      // Monitoring must remain fail-open when the security store is unavailable.
    }
  })();
  try { await refreshingBlocks; } finally { refreshingBlocks = null; }
}

function cleanupMaps() {
  const now = Date.now();
  for (const [ip, expiry] of blockedIps) if (expiry <= now) blockedIps.delete(ip);
  for (const [ip, data] of requestsByIp) if (now - data.windowStart > WINDOW_MS) requestsByIp.delete(ip);
}
const cleanupTimer = setInterval(cleanupMaps, 60_000);
cleanupTimer.unref?.();

function requestMeta(req) {
  const userAgent = String(req.get('user-agent') || '').slice(0, 512);
  const bot = classifyUserAgent(userAgent);
  return {
    userId: req.uid || req.user?.id || null,
    ip: normalizeIp(req.ip || req.socket?.remoteAddress),
    country: null,
    userAgent,
    method: req.method,
    path: req.path,
    botClassification: bot.classification,
    accountFingerprint: isLoginPath(req)
      ? fingerprintAccount(req.body?.phone || req.body?.email)
      : null,
  };
}

async function securityMonitor(req, res, next) {
  const meta = requestMeta(req);
  req.securityContext = meta;
  req._security = { ip: meta.ip, ua: meta.userAgent, path: meta.path, method: meta.method, bot: meta.botClassification };
  await refreshActiveBlocks();
  const blockedUntil = blockedIps.get(meta.ip);
  if (blockedUntil && blockedUntil > Date.now()) {
    return res.status(429).json({ success: false, error: { code: 'SECURITY_TEMPORARY_BLOCK' } });
  }
  if (isLoginPath(req) && isIP(meta.ip)) {
    try {
      const active = await db.query(
        'SELECT expires_at FROM security_ip_blocks WHERE ip_address=$1 AND expires_at > now() AND unblocked_at IS NULL ORDER BY created_at DESC LIMIT 1',
        [meta.ip]
      );
      if (active.rows[0]) {
        const expiry = new Date(active.rows[0].expires_at).getTime();
        blockedIps.set(meta.ip, expiry);
        return res.status(429).json({ success: false, error: { code: 'SECURITY_TEMPORARY_BLOCK' } });
      }
    } catch (_) {}
  }
  if (isLoginPath(req) && meta.accountFingerprint) {
    try {
      const recent = await db.query(
        `SELECT count(*)::int AS count FROM security_events
         WHERE event_type='authentication_failed' AND account_fingerprint=$1
           AND occurred_at >= now()-interval '15 minutes'`, [meta.accountFingerprint]
      );
      const attempts = Number(recent.rows[0]?.count || 0);
      if (attempts >= 3) {
        await new Promise((resolve) => setTimeout(resolve, Math.min(6000, 250 * (2 ** Math.min(attempts - 3, 5)))));
      }
    } catch (_) {
      // This per-account delay is an additional control; global rate limiting remains active.
    }
  }

  const current = Date.now();
  let requestWindow = requestsByIp.get(meta.ip);
  if (!requestWindow || current - requestWindow.windowStart > WINDOW_MS) {
    requestWindow = { count: 0, windowStart: current, alerted: false };
    requestsByIp.set(meta.ip, requestWindow);
  }
  requestWindow.count++;
  if (requestWindow.count >= REQUEST_ALERT_THRESHOLD && !requestWindow.alerted) {
    requestWindow.alerted = true;
    bestEffortEvent({
      ...meta, type: 'automated_activity', severity: 'WARNING', outcome: 'observed',
      details: { requestCount: requestWindow.count, windowMinutes: 5, botClassification: meta.botClassification },
    });
  }

  for (const signal of detectRequestSignals({ method: req.method, path: req.path, query: req.query, body: req.body })) {
    bestEffortEvent({
      ...meta, type: signal.type, severity: signal.severity, outcome: 'probe_detected',
      details: { detector: 'request_pattern' },
    });
  }

  res.once('finish', () => {
    const result = classifyResponse({ method: req.method, path: req.path, status: res.statusCode });
    if (result) {
      const details = ['financial_read', 'financial_write', 'financial_delete'].includes(result.type)
        ? { routeClass: 'financial_api' }
        : result.type === 'backend_error' ? { statusCode: res.statusCode } : {};
      void recordCompletedRequest({ ...requestMeta(req), ...result, status: res.statusCode, details }).catch(() => {});
    }
  });
  return next();
}

function recordAuthFailure(req, res, next) {
  res.once('finish', () => {
    if (res.statusCode !== 401) return;
    const meta = req.securityContext || requestMeta(req);
    if (!isIP(meta.ip)) return;
    void recordSecurityEvent({
      ...meta, type: 'authentication_failed', severity: 'INFORMATION', outcome: 'failure', status: res.statusCode,
      details: { routeClass: 'auth', botClassification: meta.botClassification },
    }).then(async () => {
      const failures = await db.query(
        `SELECT count(*)::int AS count FROM security_events
         WHERE event_type='authentication_failed' AND ip_address=$1 AND occurred_at >= now()-interval '5 minutes'`,
        [meta.ip]
      );
      if (Number(failures.rows[0]?.count || 0) < BRUTE_FORCE_THRESHOLD) return;
      const accountCount = await db.query(
        `SELECT count(DISTINCT account_fingerprint)::int AS count FROM security_events
         WHERE event_type='authentication_failed' AND ip_address=$1 AND account_fingerprint IS NOT NULL
           AND occurred_at >= now()-interval '5 minutes'`, [meta.ip]
      );
      const distinctTargets = Number(accountCount.rows[0]?.count || 0);
      const automatedSource = meta.botClassification === 'unverified_automation';
      if (distinctTargets < 5 && !automatedSource) {
        const previouslyAlerted = await db.query(
          `SELECT id FROM security_events WHERE event_type='brute_force' AND ip_address=$1
             AND occurred_at >= now()-interval '5 minutes' LIMIT 1`, [meta.ip]
        );
        if (!previouslyAlerted.rows[0]) {
          await recordSecurityEvent({
            ...meta, type: 'brute_force', severity: 'HIGH', outcome: 'mitigated',
            details: { attempts: Number(failures.rows[0].count), windowMinutes: 5, detector: 'rate_limit_and_progressive_delay', botClassification: meta.botClassification },
          });
        }
        return;
      }
      const active = await db.query('SELECT id,expires_at FROM security_ip_blocks WHERE ip_address=$1 AND unblocked_at IS NULL AND expires_at > now()', [meta.ip]);
      if (active.rows[0]) { blockedIps.set(meta.ip, new Date(active.rows[0].expires_at).getTime()); return; }
      await db.query('UPDATE security_ip_blocks SET unblocked_at=now() WHERE ip_address=$1 AND unblocked_at IS NULL AND expires_at <= now()', [meta.ip]);
      const inserted = await db.query(
        `INSERT INTO security_ip_blocks(ip_address,reason,attempt_count,expires_at)
         VALUES($1,'brute_force',$2,now()+interval '15 minutes') RETURNING id,expires_at`,
        [meta.ip, Number(failures.rows[0].count)]
      );
      if (!inserted.rows[0]) throw new Error('temporary_block_not_created');
      const expiresAt = new Date(inserted.rows[0].expires_at).getTime();
      blockedIps.set(meta.ip, expiresAt);
      const verified = await db.query(
        'SELECT id FROM security_ip_blocks WHERE id=$1 AND ip_address=$2 AND expires_at > now() AND unblocked_at IS NULL',
        [inserted.rows[0].id, meta.ip]
      );
      if (!verified.rows[0]) {
        await recordSecurityEvent({
          ...meta, type: 'protection_failed', severity: 'CRITICAL', outcome: 'not_confirmed',
          details: { attempts: Number(failures.rows[0].count), windowMinutes: 5, detector: 'brute_force_block' },
        });
        return;
      }
      await recordSecurityEvent({
        ...meta, type: distinctTargets >= 5 ? 'credential_stuffing' : 'brute_force',
        severity: 'HIGH', outcome: 'blocked',
        details: { attempts: Number(failures.rows[0].count), windowMinutes: 5, blockMinutes: 15, botClassification: meta.botClassification },
      });
    }).catch(async () => {
      try {
        await recordSecurityEvent({
          ...meta, type: 'protection_failed', severity: 'CRITICAL', outcome: 'not_confirmed',
          details: { detector: 'brute_force_block' },
        });
      } catch (_) {}
    });
  });
  return next();
}

module.exports = { securityMonitor, recordAuthFailure, refreshActiveBlocks, blockedIps, requestsByIp };
