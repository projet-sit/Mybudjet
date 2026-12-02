const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const jwt = require('jsonwebtoken');
const express = require('express');
const { hashPassword } = require('../../src/admin/security');
const { totpAt, decryptSecret, matchTotpCounter } = require('../../src/admin/totp');

const password = '7vQ!z3@Lk9#p2W';
const email = 'owner@example.test';

function makeFakeDatabase(admin) {
  const state = { admins: [admin], challenges: [], sessions: [], attempts: [], audits: [] };
  async function query(sql, params = []) {
    const q = String(sql).replace(/\s+/g, ' ').trim().toLowerCase();
    const empty = { rows: [], rowCount: 0 };
    if (q.startsWith('select count(*)::int as n from admin_login_attempts')) {
      return { rows: [{ n: state.attempts.filter((item) => item.ip === params[0]).length }], rowCount: 1 };
    }
    if (q.startsWith('select * from admins where lower(email)=$1')) {
      const row = state.admins.find((item) => item.email === params[0]);
      return { rows: row ? [{ ...row }] : [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('insert into admin_auth_challenges')) {
      const [id, adminId, challengeHash, purpose, ip, userAgent] = params;
      state.challenges.push({ id, admin_id: adminId, challenge_hash: challengeHash, purpose, attempts: 0, expires_at: new Date(Date.now() + 300_000), consumed_at: null, ip_address: ip, user_agent: userAgent });
      return { rows: [], rowCount: 1 };
    }
    if (q.startsWith('select') && q.includes('from admin_auth_challenges where id=$1')) {
      const row = state.challenges.find((item) => item.id === params[0]);
      return { rows: row ? [{ ...row }] : [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('select id,email,pending_totp_secret_encrypted,totp_enabled from admins')) {
      const row = state.admins.find((item) => item.id === params[0] && item.status === params[1]);
      return { rows: row ? [{ id: row.id, email: row.email, pending_totp_secret_encrypted: row.pending_totp_secret_encrypted, totp_enabled: row.totp_enabled }] : [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('select * from admins where id=$1')) {
      const row = state.admins.find((item) => item.id === params[0]);
      return { rows: row ? [{ ...row }] : [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('select s.id, s.admin_id') || q.startsWith('select s.*,a.email,a.role,a.status')) {
      const [sessionId, adminId] = params;
      const session = state.sessions.find((item) => item.id === sessionId && item.admin_id === adminId && !item.revoked_at);
      const account = state.admins.find((item) => item.id === adminId);
      if (!session || !account) return empty;
      return { rows: [{ ...session, email: account.email, role: account.role, status: account.status }], rowCount: 1 };
    }
    if (q.startsWith('insert into admin_sessions')) {
      const [id, adminId, refreshHash, csrfHash, ip, userAgent] = params;
      state.sessions.push({ id, admin_id: adminId, refresh_token_hash: refreshHash, csrf_token_hash: csrfHash, ip_address: ip, user_agent: userAgent, created_at: new Date(), expires_at: new Date(Date.now() + 8 * 3600_000), last_activity_at: new Date(), last_totp_verified_at: new Date(), revoked_at: null });
      return { rows: [], rowCount: 1 };
    }
    if (q.startsWith('insert into admin_login_attempts')) {
      const [attemptEmail, ip, userAgent, fourth, reason] = params;
      state.attempts.push({ email: attemptEmail, ip, user_agent: userAgent, succeeded: q.includes('succeeded) values($1,$2,$3,true)') || q.includes('succeeded) values ($1,$2,$3,true)'), failure_reason: reason || null, rawFourth: fourth });
      return { rows: [], rowCount: 1 };
    }
    if (q.startsWith('insert into admin_audit_log')) {
      state.audits.push({ sql: q, params });
      return { rows: [], rowCount: 1 };
    }
    if (q.startsWith('update admins set pending_totp_secret_encrypted')) {
      const row = state.admins.find((item) => item.id === params[0]);
      if (row) row.pending_totp_secret_encrypted = params[1];
      return { rows: [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('update admins set totp_secret_encrypted')) {
      const row = state.admins.find((item) => item.id === params[0]);
      if (row) Object.assign(row, { totp_secret_encrypted: params[1], pending_totp_secret_encrypted: null, totp_enabled: true, backup_codes_hashes: JSON.parse(params[2]), last_totp_counter: Number(params[3]) });
      return { rows: [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('update admins set last_totp_counter=$2')) {
      const row = state.admins.find((item) => item.id === params[0]);
      if (row) row.last_totp_counter = Number(params[1]);
      return { rows: [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('update admins set backup_codes_hashes=$2')) {
      const row = state.admins.find((item) => item.id === params[0]);
      if (row) row.backup_codes_hashes = JSON.parse(params[1]);
      return { rows: [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('update admins set failed_login_count=0')) {
      const row = state.admins.find((item) => item.id === params[0]);
      if (row) Object.assign(row, { failed_login_count: 0, locked_until: null, last_login_at: new Date(), last_login_ip: params[1], last_login_user_agent: params[2] });
      return { rows: [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('update admins set failed_login_count=least')) {
      const row = state.admins.find((item) => item.id === params[0]);
      if (row) {
        row.failed_login_count = Math.min(5, (row.failed_login_count || 0) + 1);
        if (row.failed_login_count >= 5) row.locked_until = new Date(Date.now() + 15 * 60_000);
      }
      return { rows: row ? [{ failed_login_count: row.failed_login_count }] : [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('update admin_auth_challenges set consumed_at')) {
      const row = state.challenges.find((item) => item.id === params[0]);
      if (row) row.consumed_at = new Date();
      return { rows: [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('update admin_auth_challenges set attempts')) {
      const row = state.challenges.find((item) => item.id === params[0]);
      if (row) row.attempts = Math.min(5, row.attempts + 1);
      return { rows: [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('update admin_sessions set last_activity_at')) {
      const row = state.sessions.find((item) => item.id === params[0]);
      if (row) row.last_activity_at = new Date();
      return { rows: [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('update admin_sessions set last_totp_verified_at')) {
      const row = state.sessions.find((item) => item.id === params[0] && item.admin_id === params[1] && !item.revoked_at);
      if (row) row.last_totp_verified_at = new Date();
      return { rows: [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('update admin_sessions set revoked_at')) {
      const targetId = params[0];
      if (q.includes('where admin_id=$1')) {
        const affected = state.sessions.filter((item) => item.admin_id === targetId && !item.revoked_at);
        for (const session of affected) session.revoked_at = new Date();
        return { rows: [], rowCount: affected.length };
      }
      const row = state.sessions.find((item) => item.id === targetId);
      if (row) row.revoked_at = new Date();
      return { rows: [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('update admin_sessions set refresh_token_hash=')) {
      const [id, refreshHash, csrfHash, oldRefreshHash, oldCsrfHash] = params;
      const row = state.sessions.find((item) => item.id === id && item.refresh_token_hash === oldRefreshHash && item.csrf_token_hash === oldCsrfHash && !item.revoked_at);
      if (row) Object.assign(row, { refresh_token_hash: refreshHash, csrf_token_hash: csrfHash, expires_at: new Date(row.created_at.getTime() + 8 * 3600_000), last_activity_at: new Date() });
      return { rows: row ? [{ id }] : [], rowCount: row ? 1 : 0 };
    }
    throw new Error(`Unhandled fake SQL: ${q}`);
  }
  return { state, query, async withTransaction(work) { return work({ query }); } };
}

async function fixture(t) {
  process.env.NODE_ENV = 'test';
  process.env.ADMIN_JWT_SECRET = 'jwt-secret-'.repeat(4);
  process.env.ADMIN_REFRESH_SECRET = 'refresh-secret-'.repeat(4);
  process.env.ADMIN_TOTP_ENCRYPTION_KEY = crypto.randomBytes(32).toString('base64');
  process.env.ADMIN_ALLOWED_ORIGIN = 'https://admin.example.test';
  process.env.ADMIN_IP_ALLOWLIST = '';
  process.env.TELEGRAM_BOT_TOKEN = '';
  process.env.TELEGRAM_ADMIN_CHAT_ID = '';
  const account = {
    id: crypto.randomUUID(), email, password_hash: await hashPassword(password), role: 'super_admin', status: 'actif',
    totp_enabled: false, totp_secret_encrypted: null, pending_totp_secret_encrypted: null,
    backup_codes_hashes: [], last_totp_counter: null, failed_login_count: 0, locked_until: null,
    last_login_at: null, last_login_ip: null, last_login_user_agent: null,
  };
  const db = makeFakeDatabase(account);
  const dbPath = require.resolve('../../src/config/db');
  require.cache[dbPath] = { id: dbPath, filename: dbPath, loaded: true, exports: db, children: [], paths: [] };
  for (const modulePath of ['../../src/admin/audit', '../../src/admin/middleware', '../../src/admin/authRoutes']) delete require.cache[require.resolve(modulePath)];
  const router = require('../../src/admin/authRoutes');
  const app = express();
  app.use(express.json());
  app.use('/auth', router);
  const server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  t.after(() => server.close());
  const baseUrl = `http://127.0.0.1:${server.address().port}`;
  const agent = 'admin-test-device/1';
  async function request(path, { method = 'GET', body, csrf, challenge, accessToken, cookies = [] } = {}) {
    const headers = { 'user-agent': agent };
    if (body !== undefined) headers['content-type'] = 'application/json';
    if (csrf) headers['x-admin-csrf'] = csrf;
    if (challenge || accessToken) headers.authorization = `Bearer ${challenge || accessToken}`;
    if (csrf) cookies.push(`admin_csrf=${csrf}`);
    if (cookies.length) headers.cookie = cookies.join('; ');
    const response = await fetch(`${baseUrl}${path}`, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
    return response;
  }
  return { db, account, request, secretKey: Buffer.from(process.env.ADMIN_TOTP_ENCRYPTION_KEY, 'base64') };
}

test('admin route flow sets up TOTP, consumes a backup code once, rotates refresh and logs out', async (t) => {
  const { db, account, request, secretKey } = await fixture(t);
  const csrfResponse = await request('/auth/csrf');
  assert.equal(csrfResponse.status, 200);
  let csrf = (await csrfResponse.json()).csrfToken;
  assert.ok(csrf);

  const denied = await request('/auth/login', { method: 'POST', body: { email, password } });
  assert.equal(denied.status, 403);
  assert.ok(db.state.audits.some((item) => item.params.includes('auth.csrf.rejected')));

  const login = await request('/auth/login', { method: 'POST', body: { email, password }, csrf });
  assert.equal(login.status, 200);
  const setupChallenge = (await login.json()).challengeToken;
  const qr = await request('/auth/setup-totp', { method: 'POST', csrf, challenge: setupChallenge });
  assert.equal(qr.status, 200);
  assert.match((await qr.json()).qrCodeDataUrl, /^data:image\/png;base64,/);

  const pending = decryptSecret(account.pending_totp_secret_encrypted, secretKey);
  const setupCounter = Math.floor(Date.now() / 30_000) + 1;
  const enrolled = await request('/auth/verify-totp', { method: 'POST', csrf, challenge: setupChallenge, body: { code: totpAt(pending, setupCounter * 30_000) } });
  assert.equal(enrolled.status, 200);
  let sessionData = await enrolled.json();
  assert.equal(sessionData.backupCodes.length, 10);
  assert.equal(account.last_totp_counter, setupCounter);
  csrf = sessionData.csrfToken;
  let refreshCookie = (enrolled.headers.getSetCookie?.() || []).find((cookie) => cookie.startsWith('admin_refresh='))?.split(';')[0];
  assert.ok(refreshCookie);

  const replay = await request('/auth/verify-totp', { method: 'POST', csrf, challenge: setupChallenge, body: { code: totpAt(pending, setupCounter * 30_000) } });
  assert.equal(replay.status, 401);
  assert.ok(db.state.audits.some((item) => item.params.includes('auth.totp.challenge_rejected')));

  const secondLogin = await request('/auth/login', { method: 'POST', body: { email, password }, csrf });
  const totpChallenge = (await secondLogin.json()).challengeToken;
  const backupCode = sessionData.backupCodes[0];
  const backupLogin = await request('/auth/verify-totp', { method: 'POST', csrf, challenge: totpChallenge, body: { backupCode } });
  assert.equal(backupLogin.status, 200);
  sessionData = await backupLogin.json();
  assert.equal(account.backup_codes_hashes.length, 9);
  csrf = sessionData.csrfToken;
  refreshCookie = (backupLogin.headers.getSetCookie?.() || []).find((cookie) => cookie.startsWith('admin_refresh='))?.split(';')[0];

  const replayBackupLogin = await request('/auth/login', { method: 'POST', body: { email, password }, csrf });
  const replayBackupChallenge = (await replayBackupLogin.json()).challengeToken;
  const backupReplay = await request('/auth/verify-totp', { method: 'POST', csrf, challenge: replayBackupChallenge, body: { backupCode } });
  assert.equal(backupReplay.status, 401);
  assert.equal(account.backup_codes_hashes.length, 9);

  const refresh = await request('/auth/refresh', { method: 'POST', csrf, cookies: [refreshCookie] });
  assert.equal(refresh.status, 200);
  const refreshed = await refresh.json();
  assert.notEqual(refreshed.csrfToken, csrf);
  csrf = refreshed.csrfToken;
  refreshCookie = (refresh.headers.getSetCookie?.() || []).find((cookie) => cookie.startsWith('admin_refresh='))?.split(';')[0];
  assert.ok(refreshCookie);

  const logout = await request('/auth/logout', { method: 'POST', csrf, accessToken: refreshed.accessToken, cookies: [refreshCookie] });
  assert.equal(logout.status, 204);
  const loggedOutSessionId = jwt.decode(refreshed.accessToken).sid;
  assert.ok(db.state.sessions.find((session) => session.id === loggedOutSessionId).revoked_at);
});

test('admin route locks after five invalid TOTP attempts and revokes active sessions', async (t) => {
  const { db, account, request, secretKey } = await fixture(t);
  let csrf = (await (await request('/auth/csrf')).json()).csrfToken;
  const login = await request('/auth/login', { method: 'POST', body: { email, password }, csrf });
  const setupChallenge = (await login.json()).challengeToken;
  await request('/auth/setup-totp', { method: 'POST', csrf, challenge: setupChallenge });
  const pending = decryptSecret(account.pending_totp_secret_encrypted, secretKey);
  const setupCounter = Math.floor(Date.now() / 30_000) + 1;
  const setup = await request('/auth/verify-totp', { method: 'POST', csrf, challenge: setupChallenge, body: { code: totpAt(pending, setupCounter * 30_000) } });
  assert.equal(setup.status, 200);
  const setupData = await setup.json();
  csrf = setupData.csrfToken;

  const nextLogin = await request('/auth/login', { method: 'POST', body: { email, password }, csrf });
  const challenge = (await nextLogin.json()).challengeToken;
  const secret = decryptSecret(account.totp_secret_encrypted, secretKey);
  let badCode = '000000';
  while (matchTotpCounter(secret, badCode, Date.now(), 1, account.last_totp_counter) !== null) {
    badCode = String((Number(badCode) + 1) % 1_000_000).padStart(6, '0');
  }
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const response = await request('/auth/verify-totp', { method: 'POST', csrf, challenge, body: { code: badCode } });
    assert.equal(response.status, 401);
  }
  assert.equal(account.failed_login_count, 5);
  assert.ok(account.locked_until > new Date());
  assert.ok(db.state.sessions.every((session) => session.revoked_at));
});
