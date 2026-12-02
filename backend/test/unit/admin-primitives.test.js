const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { readAdminConfig } = require('../../src/admin/config');
const { validateStrongPassword, hmacHex, safeEqualHex } = require('../../src/admin/security');
const {
  generateSecret,
  totpAt,
  matchTotpCounter,
  verifyTotp,
  encryptSecret,
  decryptSecret,
  generateBackupCodes,
} = require('../../src/admin/totp');

test('admin config fails closed unless distinct secrets, AES key and exact origin are supplied', () => {
  assert.equal(readAdminConfig({}).enabled, false);
  const key = crypto.randomBytes(32).toString('base64');
  const valid = readAdminConfig({
    ADMIN_JWT_SECRET: 'a'.repeat(48),
    ADMIN_REFRESH_SECRET: 'b'.repeat(48),
    ADMIN_TOTP_ENCRYPTION_KEY: key,
    ADMIN_ALLOWED_ORIGIN: 'https://admin.example.test',
    ADMIN_IP_ALLOWLIST: '',
    NODE_ENV: 'production',
    TELEGRAM_BOT_TOKEN: 'test-bot-token',
    TELEGRAM_ADMIN_CHAT_ID: 'test-chat',
  });
  assert.equal(valid.enabled, true);
  assert.equal(valid.secureCookies, true);
  assert.equal(valid.allowedOrigin, 'https://admin.example.test');
  assert.equal(readAdminConfig({
    ADMIN_JWT_SECRET: 'a'.repeat(48),
    ADMIN_REFRESH_SECRET: 'b'.repeat(48),
    ADMIN_TOTP_ENCRYPTION_KEY: key,
    ADMIN_ALLOWED_ORIGIN: '*',
  }).enabled, false);
  assert.equal(readAdminConfig({
    ADMIN_JWT_SECRET: 'a'.repeat(48),
    ADMIN_REFRESH_SECRET: 'b'.repeat(48),
    ADMIN_TOTP_ENCRYPTION_KEY: key,
    ADMIN_ALLOWED_ORIGIN: 'http://admin.example.test',
    NODE_ENV: 'production',
    TELEGRAM_BOT_TOKEN: 'test-bot-token',
    TELEGRAM_ADMIN_CHAT_ID: 'test-chat',
  }).enabled, false);
  assert.equal(readAdminConfig({
    ADMIN_JWT_SECRET: 'a'.repeat(48),
    ADMIN_REFRESH_SECRET: 'b'.repeat(48),
    ADMIN_TOTP_ENCRYPTION_KEY: key,
    ADMIN_ALLOWED_ORIGIN: 'https://admin.example.test',
    NODE_ENV: 'production',
  }).enabled, false);
});

test('admin passwords reject short/common values and accept strong values', () => {
  assert.match(validateStrongPassword('tiny'), /12/);
  assert.match(validateStrongPassword('Password123456'), /courant/);
  assert.notEqual(validateStrongPassword('B0nj0ur!Budget-2026'), null);
  assert.equal(validateStrongPassword('7vQ!z3@Lk9#p2W'), null);
});

test('admin TOTP validates current code and rejects malformed code', () => {
  const secret = generateSecret();
  const now = 1_800_000_000_000;
  assert.equal(verifyTotp(secret, totpAt(secret, now), now), true);
  const counter = Math.floor(now / 30_000);
  const code = totpAt(secret, now);
  assert.equal(matchTotpCounter(secret, code, now, 0, null), counter);
  assert.equal(matchTotpCounter(secret, code, now, 0, counter), null);
  assert.equal(verifyTotp(secret, '12345x', now), false);
  assert.equal(verifyTotp(secret, '000000', now + 300_000), false);
});

test('TOTP encryption uses authenticated encryption and backup codes are unique', () => {
  const secret = generateSecret();
  const key = crypto.randomBytes(32);
  const encrypted = encryptSecret(secret, key);
  assert.notEqual(encrypted, secret);
  assert.equal(decryptSecret(encrypted, key), secret);
  assert.throws(() => decryptSecret(encrypted, crypto.randomBytes(32)));
  const codes = generateBackupCodes();
  assert.equal(codes.length, 10);
  assert.equal(new Set(codes).size, 10);
});

test('admin HMAC comparison rejects mismatches and malformed values', () => {
  const digest = hmacHex('secret', 'value');
  assert.equal(safeEqualHex(digest, hmacHex('secret', 'value')), true);
  assert.equal(safeEqualHex(digest, hmacHex('secret', 'other')), false);
  assert.equal(safeEqualHex(digest, 'not-hex'), false);
});
