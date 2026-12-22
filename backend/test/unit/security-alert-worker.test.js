const test = require('node:test');
const assert = require('node:assert/strict');
const db = require('../../src/config/db');
const { processOutboxRow, retryDelayMs } = require('../../src/services/securityAlertWorker');

test('successful Telegram delivery marks the durable outbox item as sent', async (t) => {
  const originalQuery = db.query;
  let update;
  db.query = async (sql, params) => { update = { sql, params }; return { rowCount: 1, rows: [] }; };
  t.after(() => { db.query = originalQuery; });
  const result = await processOutboxRow({ id: 'outbox-1', destination_chat_id: '123', message: 'safe message', attempt_count: 0 }, {
    config: { telegramBotToken: 'test-token' }, send: async () => ({ ok: true }), now: 1000,
  });
  assert.equal(result, 'sent');
  assert.match(update.sql, /status='sent'/);
});

test('failed Telegram delivery schedules a bounded retry and records only a safe error code', async (t) => {
  const originalQuery = db.query;
  let update;
  db.query = async (sql, params) => { update = { sql, params }; return { rowCount: 1, rows: [] }; };
  t.after(() => { db.query = originalQuery; });
  const result = await processOutboxRow({ id: 'outbox-2', destination_chat_id: '123', message: 'safe message', attempt_count: 2 }, {
    config: { telegramBotToken: 'test-token' }, send: async () => ({ ok: false, error: 'telegram_http_503' }), now: 1000,
  });
  assert.equal(result, 'retry');
  assert.equal(update.params[0], 'outbox-2');
  assert.equal(update.params[1], 'pending');
  assert.equal(update.params[4], 'telegram_http_503');
  assert.equal(retryDelayMs(2), 20_000);
  assert.ok(update.params[3] instanceof Date);
});
