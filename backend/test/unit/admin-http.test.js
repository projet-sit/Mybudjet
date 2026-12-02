const test = require('node:test');
const assert = require('node:assert/strict');

// These tests verify the production fail-closed boundary without contacting a database.
process.env.ADMIN_JWT_SECRET = '';
process.env.ADMIN_REFRESH_SECRET = '';
process.env.ADMIN_TOTP_ENCRYPTION_KEY = '';
process.env.ADMIN_ALLOWED_ORIGIN = '';
process.env.ADMIN_IP_ALLOWLIST = '';

const app = require('../../src/app');

test('admin HTTP endpoints fail closed and send non-cacheable security headers when unconfigured', async (t) => {
  const server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  t.after(() => server.close());
  const baseUrl = `http://127.0.0.1:${server.address().port}`;

  const response = await fetch(`${baseUrl}/admin/api/v1/auth/csrf`, {
    headers: { Origin: 'https://attacker.example' },
  });
  assert.equal(response.status, 503);
  assert.equal(response.headers.get('cache-control'), 'no-store');
  assert.equal(response.headers.get('x-robots-tag'), 'noindex, nofollow, noarchive');
  assert.equal(response.headers.get('x-frame-options'), 'DENY');
  assert.equal(response.headers.get('x-content-type-options'), 'nosniff');
  assert.equal(response.headers.get('access-control-allow-origin'), null);
  assert.deepEqual(await response.json(), {
    success: false,
    error: { code: 'ADMIN_NOT_CONFIGURED', message: 'Service indisponible' },
  });
});

test('admin auth endpoints reject requests before reading any bearer token when unconfigured', async (t) => {
  const server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  t.after(() => server.close());
  const baseUrl = `http://127.0.0.1:${server.address().port}`;
  const response = await fetch(`${baseUrl}/admin/api/v1/auth/me`, {
    headers: { Authorization: 'Bearer mobile-user-token' },
  });
  assert.equal(response.status, 503);
  assert.equal((await response.json()).error.code, 'ADMIN_NOT_CONFIGURED');
});
