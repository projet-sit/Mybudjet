const test = require('node:test');
const assert = require('node:assert/strict');
const jwt = require('jsonwebtoken');
const crypto = require('node:crypto');

process.env.NODE_ENV = 'production';
process.env.JWT_SECRET = 'mobile-jwt-secret-for-isolation-test';
process.env.ADMIN_JWT_SECRET = 'admin-jwt-secret-for-isolation-test-which-is-long';
process.env.ADMIN_REFRESH_SECRET = 'admin-refresh-secret-for-isolation-test-which-is-long';
process.env.ADMIN_TOTP_ENCRYPTION_KEY = crypto.randomBytes(32).toString('base64');
process.env.ADMIN_ALLOWED_ORIGIN = 'https://admin.example.test';
process.env.ADMIN_IP_ALLOWLIST = '';
process.env.TELEGRAM_BOT_TOKEN = 'test-telegram-token';
process.env.TELEGRAM_ADMIN_CHAT_ID = '123456';

const app = require('../../src/app');

test('a valid mobile JWT is rejected by the configured admin auth API', async (t) => {
  const server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  t.after(() => server.close());

  const mobileToken = jwt.sign({ sub: crypto.randomUUID() }, process.env.JWT_SECRET, { expiresIn: '1h' });
  const response = await fetch(`http://127.0.0.1:${server.address().port}/admin/api/v1/auth/me`, {
    headers: {
      Authorization: `Bearer ${mobileToken}`,
      Origin: 'https://admin.example.test',
    },
  });
  assert.equal(response.status, 401);
  assert.equal(response.headers.get('access-control-allow-origin'), 'https://admin.example.test');
  assert.equal(response.headers.get('access-control-allow-credentials'), 'true');
  assert.equal((await response.json()).error.code, 'AUTH_INVALID');
});

test('CSRF bootstrap returns a JSON token and a strict secure HttpOnly cookie', async (t) => {
  const server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  t.after(() => server.close());

  const response = await fetch(`http://127.0.0.1:${server.address().port}/admin/api/v1/auth/csrf`, {
    headers: { Origin: 'https://admin.example.test' },
  });
  assert.equal(response.status, 200);
  const { csrfToken } = await response.json();
  assert.equal(typeof csrfToken, 'string');
  assert.equal(csrfToken.length > 30, true);
  const cookie = response.headers.get('set-cookie') || '';
  assert.match(cookie, /admin_csrf=/);
  assert.match(cookie, /HttpOnly/i);
  assert.match(cookie, /Secure/i);
  assert.match(cookie, /SameSite=Strict/i);
  assert.match(cookie, /Path=\/admin\/api\/v1/i);
  assert.equal(response.headers.get('strict-transport-security')?.startsWith('max-age='), true);
});

test('a valid mobile JWT is rejected on admin plans and saspay routes', async (t) => {
  const server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  t.after(() => server.close());

  const mobileToken = jwt.sign({ sub: crypto.randomUUID() }, process.env.JWT_SECRET, { expiresIn: '1h' });
  const base = `http://127.0.0.1:${server.address().port}/admin/api/v1`;
  for (const route of ['/plans', '/saspay/config']) {
    const response = await fetch(base + route, {
      headers: {
        Authorization: `Bearer ${mobileToken}`,
        Origin: 'https://admin.example.test',
      },
    });
    assert.equal(response.status, 401);
    assert.equal((await response.json()).error.code, 'AUTH_INVALID');
  }
});
