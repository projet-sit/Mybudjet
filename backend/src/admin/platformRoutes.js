const express = require('express');
const { z } = require('zod');
const db = require('../config/db');
const { writeAudit } = require('./audit');
const { sendTelegram } = require('./alerts');
const { readAdminConfig } = require('./config');
const { adminReady, authenticateAdmin, requireAdminRole, requireRecentTotp, sendError } = require('./middleware');
const { getDashboardSummary } = require('../controllers/adminDashboardController');
const { getPaymentsSupervision, getPaymentStatistics } = require('../controllers/adminPaymentsController');
const { getEmailSupervision, getEmailStatistics, retryEmail } = require('../controllers/adminEmailController');
const { getPlatformStatus, apiHealthCheck, getSystemUsage } = require('../controllers/adminTechController');

const router = express.Router();
const listSchema = z.object({
  page: z.coerce.number().int().min(1).max(1_000_000).default(1),
  pageSize: z.coerce.number().int().min(1).max(100).default(25),
  search: z.string().trim().max(120).default(''),
  status: z.enum(['all', 'actif', 'suspendu']).default('all'),
  country: z.string().trim().regex(/^[A-Za-z]{0,2}$/).default(''),
  sortBy: z.enum(['createdAt', 'name', 'email', 'lastActivityAt', 'status', 'country', 'owner']).default('createdAt'),
  sortOrder: z.enum(['asc', 'desc']).default('desc'),
}).strict();

const peer = (req) => ({ ip: String(req.ip || '').replace(/^::ffff:/, '').slice(0, 64), userAgent: String(req.get('user-agent') || '').slice(0, 512) });
const csvCell = (value) => {
  let text = value instanceof Date ? value.toISOString() : String(value ?? '');
  if (/^[\s]*[=+@\-]/.test(text)) text = `'${text}`;
  return `"${text.replace(/"/g, '""')}"`;
};
function queryArgs(req, res) {
  const parsed = listSchema.safeParse(req.query);
  if (!parsed.success) { sendError(res, 400, 'INVALID_QUERY'); return null; }
  return parsed.data;
}

router.use(adminReady, authenticateAdmin);

router.get('/dashboard/summary', async (_req, res) => {
  try {
    const [users, newUsers, companies, suspendedUsers, suspendedCompanies] = await Promise.all([
      db.query('SELECT count(*)::int AS count FROM users'),
      db.query("SELECT count(*)::int AS count FROM users WHERE created_at >= now() - interval '30 days'"),
      db.query('SELECT count(*)::int AS count FROM enterprise_profiles'),
      db.query("SELECT count(*)::int AS count FROM users WHERE admin_status='suspendu'"),
      db.query("SELECT count(*)::int AS count FROM enterprise_profiles WHERE admin_status='suspendu'"),
    ]);
    res.json({ users: users.rows[0].count, newUsers: newUsers.rows[0].count, companies: companies.rows[0].count, suspendedUsers: suspendedUsers.rows[0].count, suspendedCompanies: suspendedCompanies.rows[0].count });
  } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

const userSort = { createdAt: 'u.created_at', name: 'u.display_name', email: 'u.email', lastActivityAt: 'u.last_activity_at', status: 'u.admin_status' };
const userColumns = ['id', 'name', 'email', 'phone', 'country', 'language', 'createdAt', 'lastActivityAt', 'status', 'appVersion', 'device'];
function userWhere(args) {
  const values = [];
  const filters = [];
  if (args.status !== 'all') { values.push(args.status); filters.push(`u.admin_status=$${values.length}`); }
  if (args.country) { values.push(args.country.toUpperCase()); filters.push(`upper(coalesce(u.country_code,''))=$${values.length}`); }
  if (args.search) { values.push(`%${args.search}%`); const n = values.length; filters.push(`(u.display_name ILIKE $${n} OR u.email ILIKE $${n} OR coalesce(u.phone,'') ILIKE $${n})`); }
  return { values, sql: filters.length ? `WHERE ${filters.join(' AND ')}` : '' };
}
function userRow(row) { return { id: row.id, name: row.name, email: row.email, phone: row.phone, country: row.country, language: row.language, createdAt: row.created_at, lastActivityAt: row.last_activity_at, status: row.admin_status === 'suspendu' ? 'suspended' : 'active', appVersion: row.app_version, device: row.device }; }

async function loadUsers(args) {
  const where = userWhere(args);
  const total = await db.query(`SELECT count(*)::int AS count FROM users u ${where.sql}`, where.values);
  const order = userSort[args.sortBy] || userSort.createdAt;
  const pageValues = [...where.values, args.pageSize, (args.page - 1) * args.pageSize];
  const result = await db.query(
    `SELECT u.id,u.display_name AS name,u.email,u.phone,u.country_code AS country,u.language,u.created_at,u.last_activity_at,u.admin_status,u.last_app_version AS app_version,u.last_device AS device
     FROM users u ${where.sql} ORDER BY ${order} ${args.sortOrder.toUpperCase()} NULLS LAST LIMIT $${pageValues.length - 1} OFFSET $${pageValues.length}`,
    pageValues
  );
  return { rows: result.rows.map(userRow), total: total.rows[0].count, page: args.page, pageSize: args.pageSize };
}
router.get('/users', requireAdminRole('support'), async (req, res) => {
  const args = queryArgs(req, res); if (!args) return;
  try { res.json(await loadUsers(args)); } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});
router.get('/users/export.csv', requireAdminRole('support'), async (req, res) => {
  const args = queryArgs(req, res); if (!args) return;
  try {
    const { values, sql } = userWhere(args);
    const result = await db.query(`SELECT u.display_name AS name,u.email,u.phone,u.country_code AS country,u.language,u.created_at,u.last_activity_at,u.admin_status,u.last_app_version AS app_version,u.last_device AS device FROM users u ${sql} ORDER BY u.created_at DESC LIMIT 5001`, values);
    if (result.rows.length > 5000) return sendError(res, 413, 'EXPORT_LIMIT_EXCEEDED');
    const headers = ['name','email','phone','country','language','createdAt','lastActivityAt','status','appVersion','device'];
    const rows = [headers, ...result.rows.map((row) => [row.name,row.email,row.phone,row.country,row.language,row.created_at,row.last_activity_at,row.admin_status,row.app_version,row.device])];
    await writeAudit({ adminId: req.admin.id, action: 'users.export.csv', targetType: 'users', after: { rows: result.rows.length }, ...peer(req) });
    res.type('text/csv').set('Content-Disposition', 'attachment; filename="mybudget-users.csv"').send('\uFEFF' + rows.map((row) => row.map(csvCell).join(',')).join('\r\n'));
  } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

const companySort = { createdAt: 'p.created_at', name: 'p.name', owner: 'u.display_name', status: 'p.admin_status', country: 'p.country_code' };
function companyWhere(args) {
  const values = [];
  const filters = [];
  if (args.status !== 'all') { values.push(args.status); filters.push(`p.admin_status=$${values.length}`); }
  if (args.country) { values.push(args.country.toUpperCase()); filters.push(`upper(coalesce(p.country_code,''))=$${values.length}`); }
  if (args.search) { values.push(`%${args.search}%`); const n = values.length; filters.push(`(p.name ILIKE $${n} OR coalesce(p.email,'') ILIKE $${n} OR coalesce(p.phone,'') ILIKE $${n} OR u.display_name ILIKE $${n})`); }
  return { values, sql: filters.length ? `WHERE ${filters.join(' AND ')}` : '' };
}
async function loadCompanies(args) {
  const where = companyWhere(args);
  const total = await db.query(`SELECT count(*)::int AS count FROM enterprise_profiles p JOIN users u ON u.id=p.user_id ${where.sql}`, where.values);
  const order = companySort[args.sortBy] || companySort.createdAt;
  const pageValues = [...where.values, args.pageSize, (args.page - 1) * args.pageSize];
  const result = await db.query(
    `SELECT p.id,p.name,u.display_name AS owner_name,coalesce(p.email,u.email) AS contact,p.sector,p.country_code AS country,p.created_at,p.admin_status
     FROM enterprise_profiles p JOIN users u ON u.id=p.user_id ${where.sql}
     ORDER BY ${order} ${args.sortOrder.toUpperCase()} NULLS LAST LIMIT $${pageValues.length - 1} OFFSET $${pageValues.length}`,
    pageValues
  );
  return { rows: result.rows.map((row) => ({ id: row.id, name: row.name, ownerName: row.owner_name, contact: row.contact, sector: row.sector, country: row.country, createdAt: row.created_at, status: row.admin_status === 'suspendu' ? 'suspended' : 'active' })), total: total.rows[0].count, page: args.page, pageSize: args.pageSize };
}
router.get('/companies', requireAdminRole('support', 'finance'), async (req, res) => {
  const args = queryArgs(req, res); if (!args) return;
  try { res.json(await loadCompanies(args)); } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});
router.get('/companies/export.csv', requireAdminRole('support', 'finance'), async (req, res) => {
  const args = queryArgs(req, res); if (!args) return;
  try {
    const { values, sql } = companyWhere(args);
    const result = await db.query(`SELECT p.name,u.display_name AS owner_name,coalesce(p.email,u.email) AS contact,p.sector,p.country_code AS country,p.created_at,p.admin_status FROM enterprise_profiles p JOIN users u ON u.id=p.user_id ${sql} ORDER BY p.created_at DESC LIMIT 5001`, values);
    if (result.rows.length > 5000) return sendError(res, 413, 'EXPORT_LIMIT_EXCEEDED');
    const rows = [['name','owner','contact','sector','country','createdAt','status'], ...result.rows.map((row) => [row.name,row.owner_name,row.contact,row.sector,row.country,row.created_at,row.admin_status])];
    await writeAudit({ adminId: req.admin.id, action: 'companies.export.csv', targetType: 'companies', after: { rows: result.rows.length }, ...peer(req) });
    res.type('text/csv').set('Content-Disposition', 'attachment; filename="mybudget-companies.csv"').send('\uFEFF' + rows.map((row) => row.map(csvCell).join(',')).join('\r\n'));
  } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

const statusSchema = z.object({ status: z.enum(['actif', 'suspendu']) }).strict();
const idSchema = z.string().uuid();
async function auditInTransaction(tx, req, action, targetType, targetId, before, after) {
  const { ip, userAgent } = peer(req);
  await tx.query(
    `INSERT INTO admin_audit_log(admin_id,action,target_type,target_id,before_data,after_data,ip_address,user_agent)
     VALUES($1,$2,$3,$4,$5::jsonb,$6::jsonb,$7,$8)`,
    [req.admin.id, action, targetType, targetId, JSON.stringify(before), JSON.stringify(after), ip, userAgent]
  );
}
router.patch('/users/:id/status', requireAdminRole('support'), requireRecentTotp(), async (req, res) => {
  const id = idSchema.safeParse(req.params.id); const body = statusSchema.safeParse(req.body);
  if (!id.success || !body.success) return sendError(res, 400, 'INVALID_INPUT');
  try {
    const result = await db.withTransaction(async (tx) => {
      const updated = await tx.query('UPDATE users SET admin_status=$2,session_version=session_version+1,updated_at=now() WHERE id=$1 RETURNING id,admin_status,session_version', [id.data, body.data.status]);
      const user = updated.rows[0]; if (!user) return null;
      if (user.admin_status === 'suspendu') await tx.query('UPDATE refresh_tokens SET revoked_at=now() WHERE user_id=$1 AND revoked_at IS NULL', [id.data]);
      await auditInTransaction(tx, req, `users.${user.admin_status === 'suspendu' ? 'suspended' : 'reactivated'}`, 'user', id.data, null, { status: user.admin_status, sessionVersion: user.session_version });
      return { id: user.id, status: user.admin_status === 'suspendu' ? 'suspended' : 'active' };
    });
    if (!result) return sendError(res, 404, 'USER_NOT_FOUND');
    res.json({ user: result });
  } catch (_) { sendError(res, 500, 'ADMIN_ACTION_FAILED'); }
});
router.post('/users/:id/revoke-sessions', requireAdminRole('support'), requireRecentTotp(), async (req, res) => {
  const id = idSchema.safeParse(req.params.id); if (!id.success) return sendError(res, 400, 'INVALID_INPUT');
  try {
    const result = await db.withTransaction(async (tx) => {
      const updated = await tx.query('UPDATE users SET session_version=session_version+1,updated_at=now() WHERE id=$1 RETURNING id,session_version', [id.data]);
      if (!updated.rows[0]) return null;
      const revoked = await tx.query('UPDATE refresh_tokens SET revoked_at=now() WHERE user_id=$1 AND revoked_at IS NULL', [id.data]);
      await auditInTransaction(tx, req, 'users.sessions.revoked', 'user', id.data, null, { sessionVersion: updated.rows[0].session_version, revokedRefreshTokens: revoked.rowCount });
      return { id: id.data, revokedRefreshTokens: revoked.rowCount };
    });
    if (!result) return sendError(res, 404, 'USER_NOT_FOUND');
    res.json(result);
  } catch (_) { sendError(res, 500, 'ADMIN_ACTION_FAILED'); }
});
router.patch('/companies/:id/status', requireAdminRole('support'), requireRecentTotp(), async (req, res) => {
  const id = idSchema.safeParse(req.params.id); const body = statusSchema.safeParse(req.body);
  if (!id.success || !body.success) return sendError(res, 400, 'INVALID_INPUT');
  try {
    const result = await db.withTransaction(async (tx) => {
      const updated = await tx.query('UPDATE enterprise_profiles SET admin_status=$2,suspended_at=CASE WHEN $2=\'suspendu\' THEN now() ELSE NULL END,updated_at=now() WHERE id=$1 RETURNING id,admin_status', [id.data, body.data.status]);
      const company = updated.rows[0]; if (!company) return null;
      await auditInTransaction(tx, req, `companies.${company.admin_status === 'suspendu' ? 'suspended' : 'reactivated'}`, 'company', id.data, null, { status: company.admin_status });
      return { id: company.id, status: company.admin_status === 'suspendu' ? 'suspended' : 'active' };
    });
    if (!result) return sendError(res, 404, 'COMPANY_NOT_FOUND');
    res.json({ company: result });
  } catch (_) { sendError(res, 500, 'ADMIN_ACTION_FAILED'); }
});

router.get('/dashboard/summary', requireAdminRole('super_admin'), async (req, res) => {
  try { res.json(await getDashboardSummary()); } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

router.get('/payments', requireAdminRole('super_admin'), async (req, res) => {
  try {
    const filters = {
      period: req.query.period || 'all',
      type: req.query.type || 'all',
      search: req.query.search || '',
      page: Number(req.query.page) || 1,
      pageSize: Number(req.query.pageSize) || 50,
    };
    res.json(await getPaymentsSupervision(filters));
  } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

router.get('/payments/statistics', requireAdminRole('super_admin'), async (req, res) => {
  try {
    const filters = { period: req.query.period || 'all' };
    res.json(await getPaymentStatistics(filters));
  } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

router.get('/emails', requireAdminRole('super_admin'), async (req, res) => {
  try {
    const filters = {
      period: req.query.period || 'all',
      type: req.query.type || 'all',
      search: req.query.search || '',
      page: Number(req.query.page) || 1,
      pageSize: Number(req.query.pageSize) || 50,
    };
    res.json(await getEmailSupervision(filters));
  } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

router.get('/emails/statistics', requireAdminRole('super_admin'), async (req, res) => {
  try {
    const filters = { period: req.query.period || 'all' };
    res.json(await getEmailStatistics(filters));
  } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

router.post('/emails/:id/retry', requireAdminRole('super_admin'), requireRecentTotp(), async (req, res) => {
  try {
    const result = await retryEmail(req.params.id);
    res.json(result);
  } catch (_) { sendError(res, 500, 'ADMIN_ACTION_FAILED'); }
});

router.get('/tech/status', requireAdminRole('super_admin'), async (req, res) => {
  try { res.json(await getPlatformStatus()); } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

router.get('/tech/health', requireAdminRole('super_admin'), async (req, res) => {
  try { res.json(await apiHealthCheck()); } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

router.get('/tech/usage', requireAdminRole('super_admin'), async (req, res) => {
  try { res.json(await getSystemUsage()); } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

async function generateUserReport() {
  const [users, newUsers, companies, suspendedUsers, suspendedCompanies, recent] = await Promise.all([
    db.query('SELECT count(*)::int AS count FROM users'),
    db.query("SELECT count(*)::int AS count FROM users WHERE created_at >= now() - interval '30 days'"),
    db.query('SELECT count(*)::int AS count FROM enterprise_profiles'),
    db.query("SELECT count(*)::int AS count FROM users WHERE admin_status='suspendu'"),
    db.query("SELECT count(*)::int AS count FROM enterprise_profiles WHERE admin_status='suspendu'"),
    db.query("SELECT u.display_name AS name, u.email, u.country_code AS country, u.created_at FROM users u ORDER BY u.created_at DESC LIMIT 5"),
  ]);
  const totalUsers = Number(users.rows[0].count);
  const totalCompanies = Number(companies.rows[0].count);
  const suspendedUsersN = Number(suspendedUsers.rows[0].count);
  const suspendedCompaniesN = Number(suspendedCompanies.rows[0].count);
  const now = new Date().toLocaleString('fr-FR', { timeZone: 'Europe/Paris', weekday: 'short', year: 'numeric', month: 'numeric', day: 'numeric', hour: '2-digit', minute: '2-digit' });
  const recentList = recent.rows.map((r, i) => {
    const d = new Date(r.created_at).toLocaleDateString('fr-FR', { year: 'numeric', month: 'numeric', day: 'numeric' });
    return `• ${i + 1}. ${r.name} — ${r.email} (${r.country || '—'}) — ${d}`;
  }).join('\n');
  return [
    `📊 Rapport utilisateurs MyBudget — ${now}`,
    '',
    `👥 Utilisateurs`,
    `• Total : ${totalUsers}`,
    `• Nouveaux (30 j) : ${Number(newUsers.rows[0].count)}`,
    `• Suspendus : ${suspendedUsersN}`,
    `• Actifs : ${totalUsers - suspendedUsersN}`,
    '',
    `🏢 Entreprises`,
    `• Total : ${totalCompanies}`,
    `• Suspendues : ${suspendedCompaniesN}`,
    `• Actives : ${totalCompanies - suspendedCompaniesN}`,
    '',
    `🆕 Dernières inscriptions`,
    recentList || '• Aucune',
    '',
    '— MyBudget Admin',
  ].join('\n');
}

router.post('/telegram/report', requireAdminRole('super_admin'), requireRecentTotp(), async (req, res) => {
  try {
    const config = readAdminConfig();
    if (!config.telegramBotToken || !config.telegramAdminChatId) {
      return sendError(res, 400, 'TELEGRAM_NOT_CONFIGURED');
    }
    const message = await generateUserReport();
    const ok = await sendTelegram(config, message);
    await writeAudit({ adminId: req.admin.id, action: 'telegram.user.report', targetType: 'system', after: { sent: ok }, ...peer(req) });
    res.json({ ok, sent: ok });
  } catch (_) { sendError(res, 500, 'TELEGRAM_REPORT_FAILED'); }
});

router.post('/telegram/test', requireAdminRole('super_admin'), requireRecentTotp(), async (req, res) => {
  try {
    const config = readAdminConfig();
    if (!config.telegramBotToken || !config.telegramAdminChatId) {
      return sendError(res, 400, 'TELEGRAM_NOT_CONFIGURED');
    }
    const ok = await sendTelegram(
      config,
      '🧪 Test Telegram MyBudget — les alertes sont bien configurées sur ce bot.'
    );
    await writeAudit({ adminId: req.admin.id, action: 'telegram.test', targetType: 'system', after: { sent: ok }, ...peer(req) });
    res.json({ ok, sent: ok });
  } catch (_) { sendError(res, 500, 'TELEGRAM_TEST_FAILED'); }
});

// ---------------------------------------------------------------- alertes
const alertSchema = z.object({
  page: z.coerce.number().int().min(1).max(1_000_000).default(1),
  pageSize: z.coerce.number().int().min(1).max(100).default(50),
  action: z.string().trim().max(100).optional(),
  targetType: z.string().trim().max(80).optional(),
  since: z.string().trim().optional(), // ISO date
}).strict();

router.get('/alerts', requireAdminRole('support'), async (req, res) => {
  const args = alertSchema.safeParse(req.query);
  if (!args.success) { sendError(res, 400, 'INVALID_QUERY'); return; }
  const { page, pageSize, action, targetType, since } = args.data;
  const values = [];
  const filters = [];
  if (action) { values.push(action); filters.push(`action=$${values.length}`); }
  if (targetType) { values.push(targetType); filters.push(`target_type=$${values.length}`); }
  if (since) { values.push(since); filters.push(`created_at >= $${values.length}`); }
  const where = filters.length ? `WHERE ${filters.join(' AND ')}` : '';
  try {
    const countRes = await db.query(`SELECT count(*)::int AS count FROM admin_audit_log ${where}`, values);
    const total = countRes.rows[0].count;
    const pageValues = [...values, pageSize, (page - 1) * pageSize];
    const result = await db.query(
      `SELECT id, action, target_type AS targetType, target_id AS targetId,
              before_data AS beforeData, after_data AS afterData,
              ip_address AS ipAddress, user_agent AS userAgent, created_at
       FROM admin_audit_log ${where}
       ORDER BY created_at DESC
       LIMIT $${pageValues.length - 1} OFFSET $${pageValues.length}`,
      pageValues
    );
    // Récupérer les emails des admins pour affichage lisible
    const adminIds = [...new Set(result.rows.map((r) => r.admin_id).filter(Boolean))];
    let adminNames = {};
    if (adminIds.length) {
      const adminRes = await db.query(
        `SELECT id, email FROM admins WHERE id = ANY($1)`, [adminIds]
      );
      for (const row of adminRes.rows) adminNames[row.id] = row.email;
    }
    const rows = result.rows.map((r) => ({
      ...r,
      adminEmail: adminNames[r.admin_id] || 'inconnu',
    }));
    res.json({ rows, total, page, pageSize });
  } catch (_) { sendError(res, 500, 'ADMIN_DATA_UNAVAILABLE'); }
});

const suspendSchema = z.object({
  targetType: z.enum(['user', 'company']),
  targetId: z.string().uuid(),
  reason: z.string().trim().max(500).optional(),
}).strict();

router.post('/alerts/suspend', requireAdminRole('support'), requireRecentTotp(), async (req, res) => {
  const body = suspendSchema.safeParse(req.body);
  if (!body.success) { sendError(res, 400, 'INVALID_INPUT'); return; }
  const { targetType, targetId, reason } = body.data;
  try {
    if (targetType === 'user') {
      const result = await db.withTransaction(async (tx) => {
        const updated = await tx.query(
          'UPDATE users SET admin_status=\'suspendu\', updated_at=now() WHERE id=$1 RETURNING id,admin_status',
          [targetId]
        );
        if (!updated.rows[0]) return null;
        await tx.query(
          'UPDATE refresh_tokens SET revoked_at=now() WHERE user_id=$1 AND revoked_at IS NULL',
          [targetId]
        );
        await writeAudit({
          adminId: req.admin.id, action: 'alerts.user.suspended', targetType: 'user', targetId,
          after: { status: 'suspended', reason }, ...peer(req),
        });
        return { id: targetId, status: 'suspended' };
      });
      if (!result) return sendError(res, 404, 'USER_NOT_FOUND');
      res.json({ user: result });
    } else {
      const result = await db.withTransaction(async (tx) => {
        const updated = await tx.query(
          'UPDATE enterprise_profiles SET admin_status=\'suspendu\', suspended_at=now(), updated_at=now() WHERE id=$1 RETURNING id,admin_status',
          [targetId]
        );
        if (!updated.rows[0]) return null;
        await writeAudit({
          adminId: req.admin.id, action: 'alerts.company.suspended', targetType: 'company', targetId,
          after: { status: 'suspended', reason }, ...peer(req),
        });
        return { id: targetId, status: 'suspended' };
      });
      if (!result) return sendError(res, 404, 'COMPANY_NOT_FOUND');
      res.json({ company: result });
    }
  } catch (_) { sendError(res, 500, 'ADMIN_ACTION_FAILED'); }
});

module.exports = router;
