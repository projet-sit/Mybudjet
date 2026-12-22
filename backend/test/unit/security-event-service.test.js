const test = require('node:test');
const assert = require('node:assert/strict');
const db = require('../../src/config/db');
const { recordSecurityEvent, formatSecurityAlert } = require('../../src/services/securityEventService');

test('records metadata and queues alerts without persisting credentials or financial values', async (t) => {
  const originalQuery = db.query;
  const originalTransaction = db.withTransaction;
  const statements = [];
  db.query = async (sql, params) => {
    statements.push({ sql, params });
    if (sql.includes('INSERT INTO security_events')) return { rows: [{ id: 'event-1' }] };
    return { rows: [] };
  };
  db.withTransaction = (handler) => handler({ query: (...args) => db.query(...args) });
  t.after(() => { db.query = originalQuery; db.withTransaction = originalTransaction; });

  const result = await recordSecurityEvent({
    type: 'new_login', severity: 'INFORMATION', userId: '00000000-0000-4000-8000-000000000001', ip: '203.0.113.8',
    country: 'BJ', userAgent: 'MyBudget/2 Android', path: '/api/v1/auth/login?token=secret',
    details: { routeClass: 'auth', attempts: 1, password: 'must-not-persist', amount: 99999 },
  }, {
    config: { telegramAdminChatIds: ['12345'] },
    now: new Date('2026-12-12T12:00:00.000Z'),
  });

  assert.equal(result.id, 'event-1');
  assert.equal(statements.length, 2);
  assert.equal(statements[0].params[9], '/api/v1/auth/login');
  const stored = JSON.stringify(statements.map(({ params }) => params));
  assert.equal(stored.includes('must-not-persist'), false);
  assert.equal(stored.includes('99999'), false);
  assert.match(statements[1].sql, /INSERT INTO security_alert_outbox/);
  assert.match(statements[1].params[2], /Nouvelle connexion/);
  assert.equal(statements[1].params[2].includes('secret'), false);
});

test('formats alerts with a stable severity and no request-controlled message fragments', () => {
  const message = formatSecurityAlert({
    type: 'injection_probe', severity: 'HIGH', ip: '203.0.113.8',
    path: '/api/v1/login?password=hunter2', userAgent: '<script>alert(1)</script>',
    details: { detector: '<img src=x>' }, occurredAt: '2026-12-12T12:00:00.000Z',
  });
  assert.match(message, /ALERTE DE SÉCURITÉ — HIGH/);
  assert.equal(message.includes('hunter2'), false);
  assert.equal(message.includes('<script>'), false);
  assert.equal(message.includes('<img'), false);
});
