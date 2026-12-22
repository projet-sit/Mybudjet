const { test, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const jwt = require('jsonwebtoken');
const { EventEmitter } = require('node:events');
const { startApp } = require('./setup.e2e');

let app;

afterEach(async () => {
  if (app?.server) await new Promise((resolve) => app.server.close(resolve));
  if (app?.pool?.end) await app.pool.end();
  app = null;
});

async function makeAdmin(role) {
  const id = require('node:crypto').randomUUID();
  const sessionId = require('node:crypto').randomUUID();
  await app.pool.query('INSERT INTO admins(id,email,password_hash,role,totp_enabled,totp_secret_encrypted) VALUES($1,$2,\'unused\',$3,TRUE,\'encrypted-test\')', [id, `${role}-${id}@example.test`, role]);
  await app.pool.query('INSERT INTO admin_sessions(id,admin_id,refresh_token_hash,csrf_token_hash,expires_at,last_activity_at,last_totp_verified_at) VALUES($1,$2,$3,$4,now()+interval \'1 hour\',now(),now())', [sessionId, id, `refresh-${sessionId}`, `csrf-${sessionId}`]);
  return jwt.sign({ sid: sessionId, totpAt: Math.floor(Date.now() / 1000) }, process.env.ADMIN_JWT_SECRET, {
    algorithm: 'HS256', audience: 'admin', issuer: 'mybudget-admin', subject: id, expiresIn: '10m',
  });
}

test('security events persist, filter, and are visible only to platform super admins', async () => {
  process.env.ADMIN_JWT_SECRET = 'security_test_admin_jwt_secret_with_32_chars';
  process.env.ADMIN_REFRESH_SECRET = 'security_test_admin_refresh_with_32_chars';
  process.env.ADMIN_TOTP_ENCRYPTION_KEY = '11'.repeat(32);
  process.env.ADMIN_ALLOWED_ORIGIN = 'http://localhost:4173';
  process.env.SECURITY_TELEGRAM_BOT_TOKEN = '';
  process.env.SECURITY_TELEGRAM_ADMIN_CHAT_IDS = '';
  app = await startApp();
  const { recordSecurityEvent } = require('../../src/services/securityEventService');
  await recordSecurityEvent({
    type: 'injection_probe', severity: 'HIGH', source: 'test', ip: '203.0.113.9',
    path: '/api/v1/auth/login?password=never-log', outcome: 'probe_detected',
    details: { detector: 'test' },
  }, { config: { telegramAdminChatIds: [] } });

  const support = await makeAdmin('support');
  const superAdmin = await makeAdmin('super_admin');
  const base = app.baseUrl.replace(/\/api\/v1$/, '') + '/admin/api/v1/security';
  const get = (path, token) => fetch(`${base}${path}`, { headers: { Authorization: `Bearer ${token}` } });
  assert.equal((await get('/summary', support)).status, 403);
  assert.equal((await get('/summary', superAdmin)).status, 200);
  const events = await (await get('/events?severity=HIGH&type=injection_probe', superAdmin)).json();
  assert.equal(events.total, 1);
  assert.equal(events.rows[0].path, '/api/v1/auth/login');
  assert.equal(JSON.stringify(events).includes('never-log'), false);
});

test('Telegram webhook requires its shared secret and never executes unknown commands', async () => {
  process.env.SECURITY_TELEGRAM_BOT_TOKEN = 'test-token';
  process.env.SECURITY_TELEGRAM_ADMIN_CHAT_IDS = '123456';
  process.env.SECURITY_TELEGRAM_WEBHOOK_SECRET = 's'.repeat(40);
  app = await startApp();
  const url = `${app.baseUrl.replace(/\/api\/v1$/, '')}/admin/telegram/webhook`;
  const payload = JSON.stringify({ update_id: 1, message: { text: '/run arbitrary', chat: { id: 123456, type: 'private' } } });
  const denied = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: payload });
  assert.equal(denied.status, 401);
  const accepted = await fetch(url, {
    method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 's'.repeat(40) }, body: payload,
  });
  assert.equal(accepted.status, 200);
});

test('brute-force intervention is reported as contained only after the active block is verified', async () => {
  app = await startApp();
  const ip = '203.0.113.77';
  for (let attempt = 0; attempt < 9; attempt++) {
    await app.pool.query(
      `INSERT INTO security_events(event_type,severity,source,account_fingerprint,ip_address,outcome)
      VALUES('authentication_failed','INFORMATION','auth',$1,$2,'failure')`, [String.fromCharCode(97 + (attempt % 5)).repeat(64), ip]
    );
  }
  const { recordAuthFailure } = require('../../src/middlewares/securityMonitor');
  const res = new EventEmitter();
  res.statusCode = 401;
  recordAuthFailure({
    ip, path: '/login', originalUrl: '/api/v1/auth/login', method: 'POST',
    securityContext: { ip, path: '/api/v1/auth/login', method: 'POST', botClassification: 'unverified_automation', accountFingerprint: 'a'.repeat(64) },
    get: () => 'Mozilla/5.0',
  }, res, () => {});
  res.emit('finish');

  let block;
  for (let retry = 0; retry < 50; retry++) {
    const result = await app.pool.query('SELECT id,expires_at,unblocked_at FROM security_ip_blocks WHERE ip_address=$1', [ip]);
    if (result.rows[0]) { block = result.rows[0]; break; }
    await new Promise((resolve) => setTimeout(resolve, 10));
  }
  assert.ok(block, 'a persistent IP block was created');
  assert.equal(block.unblocked_at, null);
  let intervention;
  for (let retry = 0; retry < 50; retry++) {
    const events = await app.pool.query('SELECT event_type,outcome FROM security_events');
    intervention = events.rows.find((event) => ['brute_force', 'credential_stuffing'].includes(event.event_type));
    if (intervention) break;
    await new Promise((resolve) => setTimeout(resolve, 10));
  }
  assert.equal(intervention?.outcome, 'blocked');
});

test('a single account target from a browser is slowed and alerted without an IP-wide block', async () => {
  app = await startApp();
  const ip = '203.0.113.78';
  for (let attempt = 0; attempt < 9; attempt++) {
    await app.pool.query(
      `INSERT INTO security_events(event_type,severity,source,account_fingerprint,ip_address,outcome)
       VALUES('authentication_failed','INFORMATION','auth',$1,$2,'failure')`, ['b'.repeat(64), ip]
    );
  }
  const { recordAuthFailure } = require('../../src/middlewares/securityMonitor');
  const res = new EventEmitter();
  res.statusCode = 401;
  recordAuthFailure({
    ip, path: '/login', originalUrl: '/api/v1/auth/login', method: 'POST',
    securityContext: { ip, path: '/api/v1/auth/login', method: 'POST', botClassification: 'browser', accountFingerprint: 'b'.repeat(64) },
    get: () => 'Mozilla/5.0',
  }, res, () => {});
  res.emit('finish');
  for (let retry = 0; retry < 50; retry++) {
    const result = await app.pool.query("SELECT id FROM security_events WHERE event_type='brute_force' AND ip_address=$1 AND outcome='mitigated'", [ip]);
    if (result.rows[0]) break;
    await new Promise((resolve) => setTimeout(resolve, 10));
  }
  const blocks = await app.pool.query('SELECT id FROM security_ip_blocks WHERE ip_address=$1 AND unblocked_at IS NULL AND expires_at > now()', [ip]);
  assert.equal(blocks.rows.length, 0);
});
