const express = require('express');
const { isIP } = require('node:net');
const { z } = require('zod');
const securityRepository = require('../repositories/securityRepository');
const { recordSecurityEvent } = require('../services/securityEventService');
const { getSecurityAlertWorkerStatus } = require('../services/securityAlertWorker');
const { adminReady, authenticateAdmin, requireAdminRole, requireRecentTotp, csrfDoubleSubmit, sendError } = require('./middleware');
const { writeAudit } = require('./audit');
const { blockedIps } = require('../middlewares/securityMonitor');
const db = require('../config/db');

const router = express.Router();
const filtersSchema = z.object({
  page: z.coerce.number().int().min(1).max(1_000_000).default(1),
  pageSize: z.coerce.number().int().min(1).max(100).default(50),
  type: z.string().trim().min(1).max(64).optional(),
  severity: z.enum(['INFORMATION', 'WARNING', 'HIGH', 'CRITICAL']).optional(),
  outcome: z.string().trim().min(1).max(24).optional(),
  from: z.string().datetime({ offset: true }).optional(),
  to: z.string().datetime({ offset: true }).optional(),
}).strict();
const blockSchema = z.object({
  ip: z.string().trim().refine((value) => isIP(value) !== 0),
  minutes: z.number().int().min(1).max(1440),
  reason: z.enum(['manual_review', 'compromised_source', 'abuse_confirmed']),
}).strict();
const uuidSchema = z.string().uuid();

router.use(adminReady, authenticateAdmin, requireAdminRole('super_admin'));

router.get('/security/summary', async (_req, res) => {
  try { return res.json(await securityRepository.getSummary()); }
  catch (_) { return sendError(res, 503, 'SECURITY_DATA_UNAVAILABLE'); }
});

router.get('/security/health', async (_req, res) => {
  try {
    const [database, queue, recent] = await Promise.all([
      db.ping().then(() => 'available').catch(() => 'unavailable'),
      db.query(`SELECT count(*) FILTER(WHERE status IN ('pending','sending'))::int AS pending,
                       count(*) FILTER(WHERE status='failed')::int AS failed,
                       min(created_at) FILTER(WHERE status IN ('pending','sending')) AS oldest
                FROM security_alert_outbox`),
      db.query('SELECT max(occurred_at) AS last_event FROM security_events'),
    ]);
    return res.json({ database, notifications: { ...queue.rows[0], worker: getSecurityAlertWorkerStatus() }, lastEventAt: recent.rows[0]?.last_event || null });
  } catch (_) { return sendError(res, 503, 'SECURITY_HEALTH_UNAVAILABLE'); }
});

router.get('/security/events', async (req, res) => {
  const parsed = filtersSchema.safeParse(req.query);
  if (!parsed.success) return sendError(res, 400, 'INVALID_QUERY');
  try { return res.json(await securityRepository.listEvents(parsed.data)); }
  catch (_) { return sendError(res, 503, 'SECURITY_DATA_UNAVAILABLE'); }
});

router.get('/security/blocks', async (req, res) => {
  const activeOnly = req.query.active === 'true';
  if (req.query.active !== undefined && !['true', 'false'].includes(req.query.active)) return sendError(res, 400, 'INVALID_QUERY');
  try { return res.json({ rows: await securityRepository.listBlocks({ activeOnly, limit: 100 }) }); }
  catch (_) { return sendError(res, 503, 'SECURITY_DATA_UNAVAILABLE'); }
});

router.post('/security/blocks', csrfDoubleSubmit, requireRecentTotp(), async (req, res) => {
  const parsed = blockSchema.safeParse(req.body);
  if (!parsed.success) return sendError(res, 400, 'INVALID_INPUT');
  const { ip, minutes, reason } = parsed.data;
  try {
    if (await securityRepository.activeBlock(ip)) return sendError(res, 409, 'IP_ALREADY_BLOCKED');
    const block = await securityRepository.recordManualBlock({ ip, reason, minutes });
    const verified = block && await securityRepository.activeBlock(ip);
    if (!verified || verified.id !== block.id) {
      await recordSecurityEvent({ type: 'protection_failed', severity: 'CRITICAL', source: 'admin', ip, outcome: 'not_confirmed', details: { detector: 'manual_ip_block' } });
      return sendError(res, 503, 'BLOCK_NOT_CONFIRMED');
    }
    blockedIps.set(ip, new Date(block.expires_at).getTime());
    await recordSecurityEvent({ type: 'manual_ip_block', severity: 'WARNING', source: 'admin', ip, outcome: 'blocked', details: { blockMinutes: minutes, detector: reason } });
    await writeAudit({ adminId: req.admin.id, action: 'security.ip.blocked', targetType: 'ip', targetId: ip, after: { blockId: block.id, expiresAt: block.expires_at, reason }, ip: req.ip, userAgent: req.get('user-agent') });
    return res.status(201).json({ id: block.id, ip, expiresAt: block.expires_at, status: 'blocked' });
  } catch (_) { return sendError(res, 503, 'SECURITY_ACTION_FAILED'); }
});

router.post('/security/blocks/:id/unblock', csrfDoubleSubmit, requireRecentTotp(), async (req, res) => {
  const id = uuidSchema.safeParse(req.params.id);
  if (!id.success) return sendError(res, 400, 'INVALID_INPUT');
  try {
    const unblocked = await securityRepository.unblockByAdmin({ blockId: id.data, adminId: req.admin.id });
    if (!unblocked) return sendError(res, 404, 'ACTIVE_BLOCK_NOT_FOUND');
    blockedIps.delete(unblocked.ip_address);
    await recordSecurityEvent({ type: 'manual_unblock', severity: 'WARNING', source: 'admin', ip: unblocked.ip_address, outcome: 'confirmed' });
    await writeAudit({ adminId: req.admin.id, action: 'security.ip.unblocked', targetType: 'ip', targetId: unblocked.ip_address, ip: req.ip, userAgent: req.get('user-agent') });
    return res.json({ ip: unblocked.ip_address, status: 'unblocked' });
  } catch (_) { return sendError(res, 503, 'SECURITY_ACTION_FAILED'); }
});

module.exports = router;
