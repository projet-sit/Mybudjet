const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const jwt = require('jsonwebtoken');
const { readAdminConfig } = require('../../src/admin/config');
const { validateStrongPassword, hashPassword, verifyPassword, hmacHex, safeEqualHex, isNewAdminLogin } = require('../../src/admin/security');
const { generateSecret, verifyTotp, totpAt, matchTotpCounter, encryptSecret, decryptSecret, generateBackupCodes } = require('../../src/admin/totp');
const { redact } = require('../../src/admin/audit');

test('admin config is disabled without dedicated secrets and rejects wildcard origins', () => {
  assert.equal(readAdminConfig({}).enabled, false);
  const base = {
    ADMIN_JWT_SECRET: 'a'.repeat(40), ADMIN_REFRESH_SECRET: 'b'.repeat(40),
    ADMIN_TOTP_ENCRYPTION_KEY: crypto.randomBytes(32).toString('base64'),
  };
  assert.equal(readAdminConfig({ ...base, ADMIN_ALLOWED_ORIGIN: '*' }).enabled, false);
  assert.equal(readAdminConfig({ ...base, ADMIN_ALLOWED_ORIGIN: 'https://admin.example.test' }).enabled, true);
  assert.equal(readAdminConfig({ ...base, NODE_ENV: 'production', ADMIN_ALLOWED_ORIGIN: 'http://admin.example.test' }).enabled, false);
  assert.equal(readAdminConfig({ ...base, NODE_ENV: 'production', ADMIN_ALLOWED_ORIGIN: 'https://admin.example.test' }).enabled, false);
  assert.equal(readAdminConfig({ ...base, NODE_ENV: 'production', ADMIN_ALLOWED_ORIGIN: 'https://admin.example.test', TELEGRAM_BOT_TOKEN: 'test-bot-token', TELEGRAM_ADMIN_CHAT_ID: 'test-chat' }).enabled, true);
  assert.equal(readAdminConfig({ ...base, ADMIN_ALLOWED_ORIGIN: 'https://admin.example.test', ADMIN_IP_ALLOWLIST: 'not-an-ip' }).enabled, false);
});

test('password policy rejects short and common passwords and Argon2id verifies hashes', async () => {
  assert.match(validateStrongPassword('short'), /12 caractères/);
  assert.ok(validateStrongPassword('Password123456'));
  assert.ok(validateStrongPassword('B0nj0ur!Budget-2026'));
  for (const common of ['Welcome!!2026', 'MyBudget-2026!', 'admin12345678', 'asdfgh123456']) {
    assert.ok(validateStrongPassword(common), `${common} should be rejected as common`);
  }
  assert.equal(validateStrongPassword('7vQ!z3@Lk9#p2W'), null);
  const hash = await hashPassword('7vQ!z3@Lk9#p2W');
  assert.match(hash, /^\$argon2id\$/);
  assert.equal(await verifyPassword(hash, '7vQ!z3@Lk9#p2W'), true);
  assert.equal(await verifyPassword(hash, 'autre mot de passe'), false);
});

test('TOTP secrets encrypt at rest, verify a 6-digit token, and backup codes are unique', () => {
  const secret = generateSecret();
  const key = crypto.randomBytes(32);
  const encrypted = encryptSecret(secret, key);
  assert.notEqual(encrypted, secret);
  assert.equal(decryptSecret(encrypted, key), secret);
  assert.throws(() => decryptSecret(encrypted, crypto.randomBytes(32)));
  const token = totpAt(secret, 1_700_000_000_000);
  assert.equal(verifyTotp(secret, token, 1_700_000_000_000), true);
  const counter = Math.floor(1_700_000_000_000 / 30_000);
  assert.equal(matchTotpCounter(secret, token, 1_700_000_000_000, 0, null), counter);
  assert.equal(matchTotpCounter(secret, token, 1_700_000_000_000, 0, counter), null);
  assert.equal(matchTotpCounter(secret, token, 1_700_000_000_000, 0, counter - 1), counter);
  assert.equal(verifyTotp(secret, '000000', 1_700_000_000_000), false);
  const codes = generateBackupCodes(10);
  assert.equal(new Set(codes).size, 10);
  assert.ok(codes.every((code) => /^[A-F0-9]{4}-[A-F0-9]{4}-[A-F0-9]{4}$/.test(code)));
});

test('admin tokens require the dedicated audience and refresh secret', () => {
  const secret = 'admin-secret'.repeat(4);
  const refreshSecret = 'refresh-secret'.repeat(4);
  const access = jwt.sign({ sid: 'sid' }, secret, { algorithm: 'HS256', audience: 'admin', issuer: 'mybudget-admin', subject: 'id', expiresIn: 60 });
  const mobile = jwt.sign({ sid: 'sid' }, secret, { algorithm: 'HS256', audience: 'mobile', issuer: 'mybudget-admin', subject: 'id', expiresIn: 60 });
  assert.equal(jwt.verify(access, secret, { audience: 'admin', issuer: 'mybudget-admin' }).sub, 'id');
  assert.throws(() => jwt.verify(access, refreshSecret, { audience: 'admin', issuer: 'mybudget-admin' }));
  assert.throws(() => jwt.verify(mobile, secret, { audience: 'admin', issuer: 'mybudget-admin' }));
});

test('audit redaction strips secret fields and comparison uses constant-time-safe hex values', () => {
  assert.deepEqual(redact({ email: 'a@b.test', password: 'secret', nested: { totp_secret: '123' } }), {
    email: 'a@b.test', password: '[redacted]', nested: { totp_secret: '[redacted]' },
  });
  const digest = hmacHex('secret', 'value');
  assert.equal(safeEqualHex(digest, digest), true);
  assert.equal(safeEqualHex(digest, hmacHex('secret', 'other')), false);
  assert.equal(safeEqualHex('xyz', digest), false);
});

test('new login alert compares persisted last login IP and device', () => {
  assert.equal(isNewAdminLogin({ last_login_at: null }, '192.0.2.1', 'device-a'), true);
  const previous = { last_login_at: new Date(), last_login_ip: '192.0.2.1', last_login_user_agent: 'device-a' };
  assert.equal(isNewAdminLogin(previous, '192.0.2.1', 'device-a'), false);
  assert.equal(isNewAdminLogin(previous, '192.0.2.2', 'device-a'), true);
  assert.equal(isNewAdminLogin(previous, '192.0.2.1', 'device-b'), true);
});
