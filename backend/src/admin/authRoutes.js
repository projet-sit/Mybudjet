const express = require('express');
const crypto = require('node:crypto');
const jwt = require('jsonwebtoken');
const { z } = require('zod');
const QRCode = require('qrcode');
const db = require('../config/db');
const { readAdminConfig } = require('./config');
const { validateStrongPassword, hashPassword, verifyPassword, hmacHex, safeEqualHex, isNewAdminLogin } = require('./security');
const { generateSecret, matchTotpCounter, encryptSecret, decryptSecret, generateBackupCodes, otpauthUrl } = require('./totp');
const { writeAudit } = require('./audit');
const { sendTelegram } = require('./alerts');
const { adminReady, csrfDoubleSubmit, verifyChallenge, authenticateAdmin, cookieValue, sendError } = require('./middleware');
const logger = require('../utils/logger');

const router = express.Router();
const loginSchema = z.object({ email: z.string().email().max(254), password: z.string().min(1).max(1024), remember_me: z.boolean().optional() }).strict();
const bootstrapSchema = z.object({ email: z.string().trim().toLowerCase().email().max(254), password: z.string().min(12).max(128) }).strict();
const verifySchema = z.union([
  z.object({ code: z.string().transform((v) => v.replace(/\s+/g, '')).pipe(z.string().regex(/^\d{6}$/)) }).strict(),
  z.object({ backupCode: z.string().trim().regex(/^[A-Fa-f0-9]{4}-[A-Fa-f0-9]{4}-[A-Fa-f0-9]{4}$/) }).strict(),
]);

const peer = (req) => ({ ip: String(req.ip || '').replace(/^::ffff:/, '').slice(0, 64), userAgent: String(req.get('user-agent') || '').slice(0, 512) });
const cookieOptions = (config, httpOnly = true) => ({
  httpOnly, secure: config.secureCookies, sameSite: 'strict', path: '/admin/api/v1',
  ...(httpOnly ? { maxAge: config.refreshTtlSeconds * 1000 } : { maxAge: config.refreshTtlSeconds * 1000 }),
});
const setCsrfCookie = (res, config, token) => res.cookie('admin_csrf', token, cookieOptions(config, true));
const setRefreshCookie = (res, config, token) => res.cookie('admin_refresh', token, cookieOptions(config, true));
const clearCookies = (res, config) => {
  res.clearCookie('admin_refresh', { ...cookieOptions(config, true), maxAge: undefined });
  res.clearCookie('admin_csrf', { ...cookieOptions(config, true), maxAge: undefined });
  res.clearCookie('admin_remember', { ...cookieOptions(config, true), maxAge: undefined });
};

function signChallenge(config, adminId, purpose, jti, rememberMe = false) {
  const ttlSeconds = purpose === 'totp_setup' ? 10 * 60 : 5 * 60;
  return jwt.sign({ purpose, rememberMe }, config.jwtSecret, {
    algorithm: 'HS256', audience: 'admin-challenge', issuer: config.issuer,
    subject: adminId, jwtid: jti, expiresIn: ttlSeconds,
  });
}

async function createChallenge(config, adminId, purpose, req, rememberMe = false) {
  const id = crypto.randomUUID();
  const token = signChallenge(config, adminId, purpose, id, rememberMe);
  const { ip, userAgent } = peer(req);
  const intervalSql = purpose === 'totp_setup' ? "now()+interval '10 minutes'" : "now()+interval '5 minutes'";
  if (purpose === 'totp_setup') {
    // Invalidate any previous unconsumed setup challenges and stale pending secret
    // so an older setup session can never replace or collide with the new one.
    await db.query(
      `UPDATE admin_auth_challenges SET consumed_at=now() WHERE admin_id=$1 AND purpose='totp_setup' AND consumed_at IS NULL`,
      [adminId]
    );
    await db.query(
      'UPDATE admins SET pending_totp_secret_encrypted=NULL, last_totp_counter=NULL WHERE id=$1 AND totp_enabled=FALSE',
      [adminId]
    );
  }
  await db.query(
    `INSERT INTO admin_auth_challenges (id, admin_id, challenge_hash, purpose, expires_at, ip_address, user_agent)
     VALUES ($1,$2,$3,$4,${intervalSql},$5,$6)`,
    [id, adminId, hmacHex(config.jwtSecret, token), purpose, ip, userAgent]
  );
  return token;
}

async function consumeChallenge(config, challenge, req, purpose) {
  const tokenHash = hmacHex(config.jwtSecret, challenge.token);
  const { ip, userAgent } = peer(req);
  const result = await db.query(
    `SELECT id, admin_id, challenge_hash, purpose, attempts, expires_at, consumed_at, ip_address, user_agent
     FROM admin_auth_challenges WHERE id=$1 FOR UPDATE`, [challenge.id]
  );
  const row = result.rows[0];
  if (!row || row.admin_id !== challenge.adminId || row.purpose !== purpose || row.consumed_at || new Date(row.expires_at) <= new Date() || !safeEqualHex(row.challenge_hash, tokenHash)) return null;
  if (row.attempts >= 5 || row.user_agent !== userAgent) return null;
  return row;
}

async function recordLoginFailure({ config, req, admin, email, reason }) {
  const { ip, userAgent } = peer(req);
  await db.withTransaction(async (tx) => {
    if (admin) {
      const locked = await tx.query(
        `UPDATE admins SET failed_login_count=LEAST(failed_login_count+1,5),
          locked_until=CASE WHEN failed_login_count+1 >= 5 THEN now()+interval '15 minutes' ELSE locked_until END
         WHERE id=$1 RETURNING failed_login_count`, [admin.id]
      );
      if (locked.rows[0]?.failed_login_count >= 5) await tx.query('UPDATE admin_sessions SET revoked_at=now() WHERE admin_id=$1 AND revoked_at IS NULL', [admin.id]);
    }
    await tx.query('INSERT INTO admin_login_attempts (email,ip_address,user_agent,succeeded,failure_reason) VALUES ($1,$2,$3,FALSE,$4)', [email, ip, userAgent, reason]);
    await tx.query(
      `INSERT INTO admin_audit_log (admin_id, action, target_type, target_id, after_data, ip_address, user_agent)
       VALUES ($1,'auth.login.failed','admin',$2,$3::jsonb,$4,$5)`,
      [admin ? admin.id : null, admin ? admin.id : null, JSON.stringify({ reason }), ip, userAgent]
    );
  });
  const failed = await db.query("SELECT count(*)::int AS n FROM admin_login_attempts WHERE ip_address=$1 AND succeeded=FALSE AND created_at>now()-interval '15 minutes'", [ip]);
  if (failed.rows[0].n >= 3) await sendTelegram(config, `Alerte MyBudget Admin : ${failed.rows[0].n} échecs de connexion depuis ${ip}.`);
}

async function issueSession(config, req, res, admin, backupCodes, expiresInSeconds = config.refreshTtlSeconds) {
  const sessionId = crypto.randomUUID();
  const refreshToken = jwt.sign({ sid: sessionId, typ: 'refresh' }, config.refreshSecret, {
    algorithm: 'HS256', audience: 'admin-refresh', issuer: config.issuer,
    subject: admin.id, jwtid: crypto.randomUUID(), expiresIn: expiresInSeconds,
  });
  const csrfToken = crypto.randomBytes(32).toString('base64url');
  const { ip, userAgent } = peer(req);
  await db.withTransaction(async (tx) => {
    await tx.query(
      `INSERT INTO admin_sessions (id, admin_id, refresh_token_hash, csrf_token_hash, ip_address, user_agent, expires_at, last_totp_verified_at)
       VALUES ($1,$2,$3,$4,$5,$6,now()+interval '${expiresInSeconds} seconds',now())`,
      [sessionId, admin.id, hmacHex(config.refreshSecret, refreshToken), hmacHex(config.refreshSecret, csrfToken), ip, userAgent]
    );
    await tx.query('UPDATE admins SET failed_login_count=0, locked_until=NULL, last_login_at=now(),last_login_ip=$2,last_login_user_agent=$3 WHERE id=$1', [admin.id, ip, userAgent]);
    await tx.query('INSERT INTO admin_login_attempts(email,ip_address,user_agent,succeeded) VALUES($1,$2,$3,TRUE)', [admin.email, ip, userAgent]);
    await tx.query(
      `INSERT INTO admin_audit_log (admin_id, action, target_type, target_id, after_data, ip_address, user_agent)
       VALUES ($1,'auth.login.succeeded','admin',$2,$3::jsonb,$4,$5)`,
      [admin.id, String(admin.id), JSON.stringify({ role: admin.role }), ip, userAgent]
    );
  });
  setRefreshCookie(res, config, refreshToken);
  setCsrfCookie(res, config, csrfToken);
  const accessToken = jwt.sign({ sid: sessionId, totpAt: Math.floor(Date.now() / 1000) }, config.jwtSecret, {
    algorithm: 'HS256', audience: 'admin', issuer: config.issuer,
    subject: admin.id, expiresIn: config.accessTtlSeconds,
  });
  return { admin: { id: admin.id, email: admin.email, role: admin.role }, accessToken, expiresIn: config.accessTtlSeconds, csrfToken, ...(backupCodes ? { backupCodes } : {}) };
}

router.get('/csrf', adminReady, (req, res) => {
  const config = readAdminConfig();
  const token = crypto.randomBytes(32).toString('base64url');
  setCsrfCookie(res, config, token);
  res.json({ csrfToken: token });
});

router.post('/bootstrap', adminReady, csrfDoubleSubmit, async (req, res) => {
  const config = readAdminConfig();
  const { ip, userAgent } = peer(req);

  if (!config.bootstrapSecret) {
    try {
      await writeAudit({ action: 'auth.bootstrap.rejected', targetType: 'route', targetId: 'bootstrap', after: { reason: 'disabled' }, ip, userAgent });
    } catch (_) { /* audit best-effort when disabled */ }
    return sendError(res, 404, 'BOOTSTRAP_DISABLED');
  }

  try {
    const rate = await db.query("SELECT count(*)::int AS n FROM admin_login_attempts WHERE ip_address=$1 AND created_at>now()-interval '1 minute'", [ip]);
    if (rate.rows[0].n >= 10) {
      await writeAudit({ action: 'auth.bootstrap.rate_limited', targetType: 'ip', targetId: ip, ip, userAgent });
      return sendError(res, 429, 'RATE_LIMITED');
    }

    const providedSecret = String(req.get('x-admin-bootstrap-secret') || '');
    const secretValid = Boolean(providedSecret) && safeEqualHex(
      hmacHex(config.jwtSecret, providedSecret),
      hmacHex(config.jwtSecret, config.bootstrapSecret)
    );
    if (!secretValid) {
      await db.query('INSERT INTO admin_login_attempts (email,ip_address,user_agent,succeeded,failure_reason) VALUES ($1,$2,$3,FALSE,$4)', ['bootstrap', ip, userAgent, 'invalid_bootstrap_secret']);
      await writeAudit({ action: 'auth.bootstrap.rejected', targetType: 'route', targetId: 'bootstrap', after: { reason: 'invalid_secret' }, ip, userAgent });
      const failed = await db.query("SELECT count(*)::int AS n FROM admin_login_attempts WHERE ip_address=$1 AND succeeded=FALSE AND created_at>now()-interval '15 minutes'", [ip]);
      if (failed.rows[0].n >= 3) await sendTelegram(config, `Alerte MyBudget Admin : ${failed.rows[0].n} tentatives d'initialisation invalides depuis ${ip}.`);
      await new Promise((resolve) => setTimeout(resolve, 250));
      return sendError(res, 403, 'BOOTSTRAP_FORBIDDEN');
    }

    const parsed = bootstrapSchema.safeParse(req.body);
    if (!parsed.success) {
      await writeAudit({ action: 'auth.bootstrap.rejected', targetType: 'route', targetId: 'bootstrap', after: { reason: 'invalid_input' }, ip, userAgent });
      return sendError(res, 400, 'INVALID_INPUT');
    }
    const passwordProblem = validateStrongPassword(parsed.data.password);
    if (passwordProblem) {
      await writeAudit({ action: 'auth.bootstrap.rejected', targetType: 'route', targetId: 'bootstrap', after: { reason: 'weak_password' }, ip, userAgent });
      return res.status(400).json({ success: false, error: { code: 'WEAK_PASSWORD', message: passwordProblem } });
    }

    const outcome = await db.withTransaction(async (tx) => {
      // Verrou exclusif pour empêcher toute création concurrente de plusieurs super_admin.
      await tx.query('LOCK TABLE admins IN EXCLUSIVE MODE');
      const existing = await tx.query("SELECT count(*)::int AS count FROM admins WHERE role='super_admin'");
      if (existing.rows[0].count !== 0) {
        await tx.query(
          `INSERT INTO admin_audit_log (admin_id, action, target_type, target_id, after_data, ip_address, user_agent)
           VALUES (NULL,'auth.bootstrap.rejected','route','bootstrap',$1::jsonb,$2,$3)`,
          [JSON.stringify({ reason: 'already_exists' }), ip, userAgent]
        );
        return { conflict: true };
      }

      const passwordHash = await hashPassword(parsed.data.password);
      const created = await tx.query(
        "INSERT INTO admins (email,password_hash,role,status) VALUES ($1,$2,'super_admin','actif') RETURNING id, email, role",
        [parsed.data.email, passwordHash]
      );
      const admin = created.rows[0];
      await tx.query(
        `INSERT INTO admin_audit_log (admin_id, action, target_type, target_id, after_data, ip_address, user_agent)
         VALUES ($1,'admin.create.initial','admin',$2,$3::jsonb,$4,$5)`,
        [admin.id, String(admin.id), JSON.stringify({ email: admin.email, role: 'super_admin', createdBy: 'bootstrap_http' }), ip, userAgent]
      );
      return { conflict: false, admin };
    });

    if (outcome.conflict) {
      return sendError(res, 409, 'BOOTSTRAP_ALREADY_COMPLETED');
    }

    await sendTelegram(config, `Initialisation MyBudget Admin : premier compte super_admin créé pour ${outcome.admin.email}.`);
    return res.status(201).json({
      success: true,
      admin: { id: outcome.admin.id, email: outcome.admin.email, role: outcome.admin.role },
      nextStep: 'login_and_setup_totp',
    });
  } catch (error) {
    if (error && error.code === '23505') {
      return sendError(res, 409, 'BOOTSTRAP_ALREADY_COMPLETED');
    }
    return sendError(res, 500, 'ADMIN_BOOTSTRAP_UNAVAILABLE');
  }
});

router.post('/login', adminReady, csrfDoubleSubmit, async (req, res) => {
  const config = readAdminConfig();
  const parsed = loginSchema.safeParse(req.body);
  const email = typeof req.body?.email === 'string' ? req.body.email.trim().toLowerCase().slice(0, 254) : '';
  const { ip } = peer(req);
  try {
    const rate = await db.query("SELECT count(*)::int AS n FROM admin_login_attempts WHERE ip_address=$1 AND created_at>now()-interval '1 minute'", [ip]);
    if (rate.rows[0].n >= 10) {
      await writeAudit({ action: 'auth.login.rate_limited', targetType: 'ip', targetId: ip, ip, userAgent: req.get('user-agent') });
      return sendError(res, 429, 'RATE_LIMITED');
    }
    if (!parsed.success) {
      await recordLoginFailure({ config, req, admin: null, email: email || 'invalid', reason: 'invalid_input' });
      await new Promise((resolve) => setTimeout(resolve, 250));
      return sendError(res, 401, 'INVALID_CREDENTIALS');
    }
    const result = await db.query('SELECT * FROM admins WHERE lower(email)=$1 LIMIT 1', [email]);
    const admin = result.rows[0] || null;
    const validPassword = admin ? await verifyPassword(admin.password_hash, parsed.data.password) : await verifyPassword(await dummyHash(), parsed.data.password);
    if (!admin || !validPassword || admin.status !== 'actif') {
      await recordLoginFailure({ config, req, admin, email, reason: 'invalid_credentials' });
      const count = admin ? Number(admin.failed_login_count || 0) : 0;
      await new Promise((resolve) => setTimeout(resolve, Math.min(2000, 250 * (count + 1))));
      return sendError(res, 401, 'INVALID_CREDENTIALS');
    }
    if (admin.locked_until && new Date(admin.locked_until) > new Date()) {
      await recordLoginFailure({ config, req, admin: null, email, reason: 'account_locked' });
      return sendError(res, 401, 'INVALID_CREDENTIALS');
    }
    const purpose = admin.totp_enabled ? 'totp_login' : 'totp_setup';
    const challengeToken = await createChallenge(config, admin.id, purpose, req, Boolean(parsed.data.remember_me));
    await db.query('INSERT INTO admin_login_attempts(email,ip_address,user_agent,succeeded) VALUES($1,$2,$3,TRUE)', [admin.email, ip, peer(req).userAgent]);
    await writeAudit({ adminId: admin.id, action: 'auth.password.accepted', targetType: 'admin', targetId: admin.id, after: { nextStep: purpose }, ip, userAgent: peer(req).userAgent });
    res.json({ nextStep: purpose === 'totp_setup' ? 'setup' : 'totp', challengeToken });
  } catch (error) {
    logger.error('admin_login_error', { code: error?.code, message: error?.message });
    return res.status(500).json({ success: false, error: { code: 'ADMIN_AUTH_UNAVAILABLE' } });
  }
});

let cachedDummyHash;
async function dummyHash() {
  if (!cachedDummyHash) {
    const argon2 = require('argon2');
    cachedDummyHash = await argon2.hash('invalid-admin-login-dummy-password', { type: argon2.argon2id, memoryCost: 65536, timeCost: 3, parallelism: 1 });
  }
  return cachedDummyHash;
}

const setupTotpSchema = z.object({ regenerate: z.boolean().optional() }).strict().optional();

router.post('/setup-totp', adminReady, csrfDoubleSubmit, verifyChallenge, async (req, res) => {
  try {
    const config = readAdminConfig();
    const { ip, userAgent } = peer(req);
    const rate = await db.query("SELECT count(*)::int AS n FROM admin_login_attempts WHERE ip_address=$1 AND created_at>now()-interval '1 minute'", [ip]);
    if (rate.rows[0].n >= 15) {
      await writeAudit({ action: 'auth.totp.setup_rate_limited', targetType: 'ip', targetId: ip, ip, userAgent });
      return sendError(res, 429, 'RATE_LIMITED');
    }
    const parsedBody = setupTotpSchema.safeParse(req.body && Object.keys(req.body).length ? req.body : undefined);
    const regenerate = Boolean(parsedBody.success && parsedBody.data?.regenerate);

    if (req.adminChallenge.purpose !== 'totp_setup') {
      await writeAudit({ action: 'auth.totp.setup_rejected', targetType: 'admin', targetId: req.adminChallenge.adminId, ip, userAgent });
      return sendError(res, 400, 'TOTP_SETUP_NOT_REQUIRED');
    }
    const activeChallenge = await consumeChallenge(config, req.adminChallenge, req, 'totp_setup');
    if (!activeChallenge) {
      await writeAudit({ action: 'auth.totp.setup_challenge_rejected', targetType: 'auth_challenge', targetId: req.adminChallenge.id, ip, userAgent });
      return sendError(res, 401, 'CHALLENGE_EXPIRED');
    }
    const result = await db.query('SELECT id,email,pending_totp_secret_encrypted,totp_enabled FROM admins WHERE id=$1 AND status=$2', [req.adminChallenge.adminId, 'actif']);
    const admin = result.rows[0];
    if (!admin || admin.totp_enabled) return sendError(res, 401, 'AUTH_INVALID');

    let secret = null;
    let encrypted = admin.pending_totp_secret_encrypted;
    if (encrypted && !regenerate) {
      try {
        secret = decryptSecret(encrypted, config.encryptionKey);
      } catch (_) {
        secret = null;
      }
    }
    if (!secret) {
      secret = generateSecret();
      encrypted = encryptSecret(secret, config.encryptionKey);
      await db.query('UPDATE admins SET pending_totp_secret_encrypted=$2, last_totp_counter=NULL WHERE id=$1 AND totp_enabled=FALSE', [admin.id, encrypted]);
      await db.query("UPDATE admin_auth_challenges SET consumed_at=now() WHERE admin_id=$1 AND purpose='totp_setup' AND id<>$2 AND consumed_at IS NULL", [admin.id, req.adminChallenge.id]);
      await writeAudit({ adminId: admin.id, action: 'auth.totp.setup_secret_generated', targetType: 'admin', targetId: admin.id, after: { regenerate }, ip, userAgent });
    }
    const qrCodeDataUrl = await QRCode.toDataURL(otpauthUrl(admin.email, secret), { errorCorrectionLevel: 'M', margin: 2, width: 240 });
    return res.json({ qrCodeDataUrl });
  } catch (error) {
    logger.error('admin_setup_totp_error', { code: error?.code, message: error?.message });
    return sendError(res, 500, 'TOTP_SETUP_FAILED');
  }
});

router.post('/verify-totp', adminReady, csrfDoubleSubmit, verifyChallenge, async (req, res) => {
  const parsed = verifySchema.safeParse(req.body);
  if (!parsed.success) {
    try { await writeAudit({ action: 'auth.totp.invalid_input', targetType: 'auth_challenge', targetId: req.adminChallenge.id, ip: peer(req).ip, userAgent: req.get('user-agent') }); }
    catch (_) { return sendError(res, 500, 'ADMIN_AUDIT_UNAVAILABLE'); }
    return sendError(res, 400, 'INVALID_CODE');
  }
  const config = readAdminConfig();
  const { ip, userAgent } = peer(req);
  try {
    const rate = await db.query("SELECT count(*)::int AS n FROM admin_login_attempts WHERE ip_address=$1 AND created_at>now()-interval '1 minute'", [ip]);
    if (rate.rows[0].n >= 10) {
      await writeAudit({ action: 'auth.totp.rate_limited', targetType: 'ip', targetId: ip, ip, userAgent });
      return sendError(res, 429, 'RATE_LIMITED');
    }
    const result = await db.withTransaction(async (tx) => {
      const challengeResult = await tx.query('SELECT * FROM admin_auth_challenges WHERE id=$1 FOR UPDATE', [req.adminChallenge.id]);
      const challenge = challengeResult.rows[0];
      const adminResult = await tx.query('SELECT * FROM admins WHERE id=$1 FOR UPDATE', [req.adminChallenge.adminId]);
      const admin = adminResult.rows[0];
      if (!challenge || challenge.purpose !== req.adminChallenge.purpose || challenge.user_agent !== userAgent || !safeEqualHex(challenge.challenge_hash, hmacHex(config.jwtSecret, req.adminChallenge.token))) {
        return { ok: false, challengeRejected: true, errorCode: 'CHALLENGE_INVALID' };
      }
      if (challenge.consumed_at || new Date(challenge.expires_at) <= new Date()) {
        return { ok: false, challengeRejected: true, errorCode: 'CHALLENGE_EXPIRED' };
      }
      if (challenge.attempts >= 5) {
        return { ok: false, challengeRejected: true, errorCode: 'CHALLENGE_MAX_ATTEMPTS' };
      }
      if (!admin || admin.status !== 'actif') {
        return { ok: false, challengeRejected: true, errorCode: 'AUTH_INVALID' };
      }
      if (admin.locked_until && new Date(admin.locked_until) > new Date()) {
        return { ok: false, challengeRejected: true, errorCode: 'ACCOUNT_LOCKED' };
      }
      let valid = false;
      let acceptedTotpCounter = null;
      let nextBackupHashes = admin.backup_codes_hashes || [];
      if (req.adminChallenge.purpose === 'totp_setup') {
        if (!admin.totp_enabled && admin.pending_totp_secret_encrypted && 'code' in parsed.data) {
          acceptedTotpCounter = matchTotpCounter(decryptSecret(admin.pending_totp_secret_encrypted, config.encryptionKey), parsed.data.code, Date.now(), 2, admin.last_totp_counter);
          valid = acceptedTotpCounter !== null;
        }
      } else if (admin.totp_enabled && admin.totp_secret_encrypted) {
        if ('code' in parsed.data) {
          acceptedTotpCounter = matchTotpCounter(decryptSecret(admin.totp_secret_encrypted, config.encryptionKey), parsed.data.code, Date.now(), 1, admin.last_totp_counter);
          valid = acceptedTotpCounter !== null;
        }
        else {
          const candidate = hmacHex(config.jwtSecret, parsed.data.backupCode.toUpperCase());
          const matchIndex = nextBackupHashes.findIndex((stored) => safeEqualHex(stored, candidate));
          if (matchIndex >= 0) {
            valid = true;
            nextBackupHashes = nextBackupHashes.filter((_, index) => index !== matchIndex);
          }
        }
      }
      if (!valid) {
        await tx.query('UPDATE admin_auth_challenges SET attempts=LEAST(attempts+1,5) WHERE id=$1', [challenge.id]);
        const locked = await tx.query(`UPDATE admins SET failed_login_count=LEAST(failed_login_count+1,5),
          locked_until=CASE WHEN failed_login_count+1 >= 5 THEN now()+interval '15 minutes' ELSE locked_until END WHERE id=$1 RETURNING failed_login_count`, [admin.id]);
        if (locked.rows[0]?.failed_login_count >= 5) await tx.query('UPDATE admin_sessions SET revoked_at=now() WHERE admin_id=$1 AND revoked_at IS NULL', [admin.id]);
        await tx.query('INSERT INTO admin_login_attempts(email,ip_address,user_agent,succeeded,failure_reason) VALUES($1,$2,$3,FALSE,\'invalid_totp\')', [admin.email, ip, userAgent]);
        await tx.query("INSERT INTO admin_audit_log(admin_id,action,target_type,target_id,after_data,ip_address,user_agent) VALUES($1,'auth.totp.failed','admin',$2,'{}'::jsonb,$3,$4)", [admin.id, String(admin.id), ip, userAgent]);
        return { ok: false, adminId: admin.id, email: admin.email };
      }
      await tx.query('UPDATE admin_auth_challenges SET consumed_at=now() WHERE id=$1', [challenge.id]);
      if (req.adminChallenge.purpose === 'totp_setup') {
        const backupCodes = generateBackupCodes(10);
        const backupHashes = backupCodes.map((code) => hmacHex(config.jwtSecret, code));
        const encrypted = admin.pending_totp_secret_encrypted;
        await tx.query('UPDATE admins SET totp_secret_encrypted=$2,pending_totp_secret_encrypted=NULL,totp_enabled=TRUE,backup_codes_hashes=$3::jsonb,last_totp_counter=$4 WHERE id=$1', [admin.id, encrypted, JSON.stringify(backupHashes), acceptedTotpCounter]);
        await tx.query("INSERT INTO admin_audit_log(admin_id,action,target_type,target_id,after_data,ip_address,user_agent) VALUES($1,'auth.totp.enabled','admin',$2,'{}'::jsonb,$3,$4)", [admin.id, String(admin.id), ip, userAgent]);
        return { ok: true, admin: { ...admin, totp_enabled: true, totp_secret_encrypted: encrypted }, backupCodes };
      }
      if (acceptedTotpCounter !== null) await tx.query('UPDATE admins SET last_totp_counter=$2 WHERE id=$1', [admin.id, acceptedTotpCounter]);
      if ('backupCode' in parsed.data) await tx.query('UPDATE admins SET backup_codes_hashes=$2::jsonb WHERE id=$1', [admin.id, JSON.stringify(nextBackupHashes)]);
      return { ok: true, admin };
    });
    if (!result.ok) {
      if (result.challengeRejected) await writeAudit({ action: 'auth.totp.challenge_rejected', targetType: 'auth_challenge', targetId: req.adminChallenge.id, after: { reason: result.errorCode || 'INVALID_CODE' }, ip, userAgent });
      if (result.adminId) await sendTelegram(config, `Alerte MyBudget Admin : code 2FA invalide pour un administrateur depuis ${ip}.`);
      return sendError(res, 401, result.errorCode || 'INVALID_CODE');
    }
    const admin = result.admin;
    const previous = isNewAdminLogin(admin, ip, userAgent);

    // Récupérer "remember me" depuis le challenge JWT
    let rememberMeFromChallenge = false;
    try {
      const decoded = jwt.verify(req.adminChallenge.token, config.jwtSecret, { audience: 'admin-challenge', issuer: config.issuer });
      rememberMeFromChallenge = Boolean(decoded.rememberMe);
    } catch (_) {}

    const session = await issueSession(config, req, res, admin, result.backupCodes,
      rememberMeFromChallenge ? 30 * 24 * 60 * 60 : config.refreshTtlSeconds);

    // Cookie "Remember me" : permet de se reconnecter sans refaire le TOTP pendant 30 jours
    if (rememberMeFromChallenge) {
      const rememberToken = jwt.sign({ adminId: admin.id, purpose: 'remember' }, config.jwtSecret, {
        algorithm: 'HS256', audience: 'admin-remember', issuer: config.issuer,
        jwtid: crypto.randomUUID(), expiresIn: '30d',
      });
      res.cookie('admin_remember', rememberToken, {
        httpOnly: true, secure: config.secureCookies, sameSite: 'strict',
        path: '/admin/api/v1', maxAge: 30 * 24 * 60 * 60 * 1000,
      });
    }

    if (result.backupCodes) await sendTelegram(config, `Alerte MyBudget Admin : activation initiale de la 2FA pour ${admin.email}.`);
    if (previous) await sendTelegram(config, `Alerte MyBudget Admin : nouvelle connexion (${ip}, ${userAgent.slice(0, 100)}).`);
    return res.json(session);
  } catch (error) {
    logger.error('admin_verify_totp_error', { code: error?.code, message: error?.message });
    return sendError(res, 500, 'ADMIN_AUTH_UNAVAILABLE');
  }
});

router.post('/refresh', adminReady, csrfDoubleSubmit, async (req, res) => {
  const config = readAdminConfig();
  const token = cookieValue(req, 'admin_refresh');
  if (!token) return sendError(res, 401, 'SESSION_EXPIRED');
  try {
    const claims = jwt.verify(token, config.refreshSecret, { audience: 'admin-refresh', issuer: config.issuer, algorithms: ['HS256'] });
    const csrf = req.adminCsrfToken;
    const found = await db.query(
      `SELECT s.*,a.email,a.role,a.status FROM admin_sessions s JOIN admins a ON a.id=s.admin_id
       WHERE s.id=$1 AND s.admin_id=$2 AND s.revoked_at IS NULL`, [claims.sid, claims.sub]
    );
    const session = found.rows[0];
    if (!session || session.status !== 'actif' || new Date(session.expires_at) <= new Date() || Date.now() - new Date(session.last_activity_at).getTime() > config.idleTtlSeconds * 1000 || !safeEqualHex(session.refresh_token_hash, hmacHex(config.refreshSecret, token)) || !safeEqualHex(session.csrf_token_hash, hmacHex(config.refreshSecret, csrf))) {
      if (session) await db.query('UPDATE admin_sessions SET revoked_at=now() WHERE id=$1', [session.id]);
      clearCookies(res, config);
      return sendError(res, 401, 'SESSION_EXPIRED');
    }
    const newToken = jwt.sign({ sid: session.id, typ: 'refresh' }, config.refreshSecret, {
      algorithm: 'HS256', audience: 'admin-refresh', issuer: config.issuer, subject: session.admin_id,
      jwtid: crypto.randomUUID(), expiresIn: config.refreshTtlSeconds,
    });
    const newCsrf = crypto.randomBytes(32).toString('base64url');
    const updated = await db.query('UPDATE admin_sessions SET refresh_token_hash=$2,csrf_token_hash=$3,expires_at=LEAST(created_at+interval \'8 hours\',now()+interval \'8 hours\'),last_activity_at=now() WHERE id=$1 AND refresh_token_hash=$4 AND csrf_token_hash=$5 AND revoked_at IS NULL RETURNING id', [session.id, hmacHex(config.refreshSecret, newToken), hmacHex(config.refreshSecret, newCsrf), session.refresh_token_hash, session.csrf_token_hash]);
    if (updated.rowCount !== 1) { clearCookies(res, config); return sendError(res, 401, 'SESSION_EXPIRED'); }
    setRefreshCookie(res, config, newToken);
    setCsrfCookie(res, config, newCsrf);
    const accessToken = jwt.sign({ sid: session.id, totpAt: Math.floor(new Date(session.last_totp_verified_at).getTime() / 1000) }, config.jwtSecret, {
      algorithm: 'HS256', audience: 'admin', issuer: config.issuer, subject: session.admin_id, expiresIn: config.accessTtlSeconds,
    });
    return res.json({ admin: { id: session.admin_id, email: session.email, role: session.role }, accessToken, expiresIn: config.accessTtlSeconds, csrfToken: newCsrf });
  } catch (_) { clearCookies(res, config); return sendError(res, 401, 'SESSION_EXPIRED'); }
});

router.post('/remember-me', adminReady, csrfDoubleSubmit, async (req, res) => {
  const config = readAdminConfig();
  const { ip, userAgent } = peer(req);
  const rememberToken = cookieValue(req, 'admin_remember');
  if (!rememberToken) return sendError(res, 401, 'REMEMBER_ME_MISSING');
  let claims;
  try {
    claims = jwt.verify(rememberToken, config.jwtSecret, { audience: 'admin-remember', issuer: config.issuer, algorithms: ['HS256'] });
  } catch (_) {
    res.clearCookie('admin_remember', { ...cookieOptions(config, true), maxAge: undefined });
    return sendError(res, 401, 'REMEMBER_ME_INVALID');
  }
  const adminId = claims.adminId;
  const adminResult = await db.query('SELECT id,email,role,status FROM admins WHERE id=$1 AND status=$2', [adminId, 'actif']);
  const admin = adminResult.rows[0];
  if (!admin) {
    res.clearCookie('admin_remember', { ...cookieOptions(config, true), maxAge: undefined });
    return sendError(res, 401, 'ADMIN_NOT_FOUND');
  }
  const session = await issueSession(config, req, res, admin, undefined, 30 * 24 * 60 * 60);
  // Renouveler le cookie remember me pour une nouvelle période de 30 jours
  const newRememberToken = jwt.sign({ adminId: admin.id, purpose: 'remember' }, config.jwtSecret, {
    algorithm: 'HS256', audience: 'admin-remember', issuer: config.issuer,
    jwtid: crypto.randomUUID(), expiresIn: '30d',
  });
  res.cookie('admin_remember', newRememberToken, {
    httpOnly: true, secure: config.secureCookies, sameSite: 'strict',
    path: '/admin/api/v1', maxAge: 30 * 24 * 60 * 60 * 1000,
  });
  await writeAudit({ adminId: admin.id, action: 'auth.login.remember_me', targetType: 'admin', targetId: admin.id, after: { role: admin.role }, ip, userAgent });
  return res.json({ admin: { id: admin.id, email: admin.email, role: admin.role }, accessToken: session.accessToken, expiresIn: session.expiresIn, csrfToken: session.csrfToken });
});

router.post('/logout', adminReady, authenticateAdmin, csrfDoubleSubmit, async (req, res) => {
  const config = readAdminConfig();
  try {
    await db.query('UPDATE admin_sessions SET revoked_at=now() WHERE id=$1 AND revoked_at IS NULL', [req.admin.sessionId]);
    await writeAudit({ adminId: req.admin.id, action: 'auth.logout', targetType: 'admin_session', targetId: req.admin.sessionId, ip: peer(req).ip, userAgent: req.get('user-agent') });
    clearCookies(res, config);
    return res.status(204).end();
  } catch (_) { return sendError(res, 500, 'ADMIN_AUTH_UNAVAILABLE'); }
});

router.post('/reauth-totp', adminReady, authenticateAdmin, csrfDoubleSubmit, async (req, res) => {
  const config = readAdminConfig();
  const parsed = z.object({ code: z.string().regex(/^\d{6}$/) }).strict().safeParse(req.body);
  if (!parsed.success) return sendError(res, 400, 'INVALID_CODE');
  const { ip, userAgent } = peer(req);
  try {
    const rate = await db.query("SELECT count(*)::int AS n FROM admin_login_attempts WHERE ip_address=$1 AND created_at>now()-interval '1 minute'", [ip]);
    if (rate.rows[0].n >= 10) {
      await writeAudit({ adminId: req.admin.id, action: 'auth.totp.reauth_rate_limited', targetType: 'ip', targetId: ip, ip, userAgent });
      return sendError(res, 429, 'RATE_LIMITED');
    }
    const result = await db.withTransaction(async (tx) => {
      const rows = await tx.query('SELECT a.id,a.email,a.totp_secret_encrypted,a.totp_enabled,a.failed_login_count,a.locked_until,a.last_totp_counter FROM admins a WHERE a.id=$1 FOR UPDATE', [req.admin.id]);
      const admin = rows.rows[0];
      const acceptedCounter = admin && (!admin.locked_until || new Date(admin.locked_until) <= new Date()) && admin.totp_enabled && admin.totp_secret_encrypted
        ? matchTotpCounter(decryptSecret(admin.totp_secret_encrypted, config.encryptionKey), parsed.data.code, Date.now(), 1, admin.last_totp_counter)
        : null;
      const valid = acceptedCounter !== null;
      if (!valid) {
        const locked = await tx.query(`UPDATE admins SET failed_login_count=LEAST(failed_login_count+1,5),
          locked_until=CASE WHEN failed_login_count+1 >= 5 THEN now()+interval '15 minutes' ELSE locked_until END WHERE id=$1 RETURNING failed_login_count`, [req.admin.id]);
        if (locked.rows[0]?.failed_login_count >= 5) await tx.query('UPDATE admin_sessions SET revoked_at=now() WHERE admin_id=$1 AND revoked_at IS NULL', [req.admin.id]);
        await tx.query('INSERT INTO admin_login_attempts(email,ip_address,user_agent,succeeded,failure_reason) VALUES($1,$2,$3,FALSE,\'reauth_totp\')', [req.admin.email, ip, userAgent]);
        await tx.query("INSERT INTO admin_audit_log(admin_id,action,target_type,target_id,after_data,ip_address,user_agent) VALUES($1,'auth.totp.reauth_failed','admin',$2,'{}'::jsonb,$3,$4)", [req.admin.id, String(req.admin.id), ip, userAgent]);
        return null;
      }
      await tx.query('UPDATE admin_sessions SET last_totp_verified_at=now() WHERE id=$1 AND admin_id=$2 AND revoked_at IS NULL', [req.admin.sessionId, req.admin.id]);
      await tx.query('UPDATE admins SET failed_login_count=0,locked_until=NULL,last_totp_counter=$2 WHERE id=$1', [req.admin.id, acceptedCounter]);
      await tx.query('INSERT INTO admin_login_attempts(email,ip_address,user_agent,succeeded) VALUES($1,$2,$3,TRUE)', [admin.email, ip, userAgent]);
      await tx.query("INSERT INTO admin_audit_log(admin_id,action,target_type,target_id,after_data,ip_address,user_agent) VALUES($1,'auth.totp.reauthenticated','admin',$2,'{}'::jsonb,$3,$4)", [req.admin.id, String(req.admin.id), ip, userAgent]);
      return admin;
    });
    if (!result) {
      await sendTelegram(config, `Alerte MyBudget Admin : code 2FA de réauthentification invalide depuis ${ip}.`);
      return sendError(res, 401, 'INVALID_CODE');
    }
    const issuedAt = Math.floor(Date.now() / 1000);
    const accessToken = jwt.sign({ sid: req.admin.sessionId, totpAt: issuedAt }, config.jwtSecret, {
      algorithm: 'HS256', audience: 'admin', issuer: config.issuer, subject: req.admin.id, expiresIn: config.accessTtlSeconds,
    });
    return res.json({ accessToken, expiresIn: config.accessTtlSeconds });
  } catch (_) { return sendError(res, 500, 'ADMIN_AUTH_UNAVAILABLE'); }
});

router.get('/me', adminReady, authenticateAdmin, async (req, res) => {
  return res.json({ admin: { id: req.admin.id, email: req.admin.email, role: req.admin.role } });
});

module.exports = router;
