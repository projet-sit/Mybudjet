const test = require('node:test');
const assert = require('node:assert/strict');

const {
  classifyUserAgent,
  detectRequestSignals,
  classifyResponse,
} = require('../../src/services/securityDetection');

test('known mobile and search crawlers are distinguished from suspicious automation', () => {
  assert.deepEqual(classifyUserAgent('okhttp/4.12 MyBudget/2.0'), {
    automated: false, classification: 'known_client',
  });
  assert.deepEqual(classifyUserAgent('Mozilla/5.0 (compatible; Googlebot/2.1)'), {
    automated: true, classification: 'recognized_crawler',
  });
  assert.deepEqual(classifyUserAgent('python-requests/2.31'), {
    automated: true, classification: 'unverified_automation',
  });
  assert.deepEqual(classifyUserAgent('Mozilla/5.0'), {
    automated: false, classification: 'browser',
  });
});

test('request signals detect likely probes without retaining attacker input', () => {
  const signals = detectRequestSignals({
    method: 'GET',
    path: '/api/v1/wallets/../../admin',
    query: { q: "' UNION SELECT password FROM users --" },
    body: undefined,
  });
  assert.deepEqual(signals.map((signal) => signal.type), ['path_traversal', 'injection_probe']);
  assert.equal(JSON.stringify(signals).includes('password FROM users'), false);
});

test('normal financial writes remain informational and forbidden access is high severity', () => {
  assert.deepEqual(classifyResponse({ method: 'PATCH', path: '/api/v1/wallets/id/budgets', status: 200 }), {
    type: 'financial_write', severity: 'INFORMATION', outcome: 'success',
  });
  assert.deepEqual(classifyResponse({ method: 'GET', path: '/api/v1/wallets/id/transactions', status: 403 }), {
    type: 'access_denied', severity: 'HIGH', outcome: 'denied',
  });
  assert.equal(classifyResponse({ method: 'POST', path: '/api/v1/auth/login', status: 401 }), null);
  assert.deepEqual(classifyResponse({ method: 'GET', path: '/api/v1/health', status: 503 }), {
    type: 'backend_error', severity: 'HIGH', outcome: 'error',
  });
});
