const test = require('node:test');
const assert = require('node:assert/strict');
const { handleTelegramUpdate, isWebhookSecretValid, parseTelegramCommand } = require('../../src/admin/securityTelegramBot');

const update = (chatId, text, type = 'private') => ({ message: { chat: { id: chatId, type }, text } });

test('only allowlisted private chats can run fixed security commands', async () => {
  let sends = 0;
  const config = { telegramBotToken: 'test-token', telegramAdminChatIds: ['123'] };
  const unauthorized = await handleTelegramUpdate(update(999, '/status'), {
    config, send: async () => { sends++; return { ok: true }; },
  });
  assert.equal(unauthorized, 'ignored');
  const group = await handleTelegramUpdate(update(123, '/status', 'group'), {
    config, send: async () => { sends++; return { ok: true }; },
  });
  assert.equal(group, 'ignored');
  assert.equal(sends, 0);
});

test('command parsing rejects free-form command names and normalizes bot suffixes', () => {
  assert.deepEqual(parseTelegramCommand('/blocked@MyBudgetBot'), { name: 'blocked', args: '' });
  assert.equal(parseTelegramCommand('/exec require("child_process")'), null);
});

test('webhook secret comparison accepts only an exact nonempty secret', () => {
  assert.equal(isWebhookSecretValid('a'.repeat(40), 'a'.repeat(40)), true);
  assert.equal(isWebhookSecretValid('a'.repeat(40), 'b'.repeat(40)), false);
  assert.equal(isWebhookSecretValid('', ''), false);
});
