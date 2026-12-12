const test = require('node:test');
const assert = require('node:assert/strict');
const https = require('node:https');
const { EventEmitter } = require('node:events');
const { sendConnectionAlert } = require('../../src/admin/telegramAlerts');
const authService = require('../../src/services/authService');
const authController = require('../../src/controllers/authController');

test('connection alert includes the account and available client location and device details', async (t) => {
  const originalRequest = https.request;
  let sentMessage = '';

  https.request = (_options, onResponse) => {
    const request = new EventEmitter();
    request.end = (body) => {
      sentMessage = JSON.parse(body.toString()).text;
      const response = new EventEmitter();
      response.statusCode = 200;
      onResponse(response);
      response.emit('data', Buffer.from('{"ok":true}'));
      response.emit('end');
    };
    request.destroy = () => {};
    return request;
  };
  t.after(() => { https.request = originalRequest; });

  const delivered = await sendConnectionAlert({
    telegramBotToken: 'test-token',
    telegramAdminChatId: 'test-chat',
  }, {
    account: 'Amina Test',
    identifier: 'amina@example.test',
    method: 'email_password',
    ip: '203.0.113.42',
    country: 'BJ',
    device: 'iPhone 15',
    userAgent: 'MyBudget/1.0 (iOS 18; iPhone 15)',
    date: '2026-12-12T12:00:00.000Z',
  });

  assert.equal(delivered, true);
  assert.match(sentMessage, /Amina Test/);
  assert.match(sentMessage, /amina@example\.test/);
  assert.match(sentMessage, /203\.0\.113\.42/);
  assert.match(sentMessage, /BJ/);
  assert.match(sentMessage, /iPhone 15/);
  assert.match(sentMessage, /MyBudget\/1\.0 \(iOS 18; iPhone 15\)/);
});

test('login controller forwards the client IP, country, and user agent to the auth service', async (t) => {
  const originalLogin = authService.login;
  let loginArgs;
  authService.login = async (args) => {
    loginArgs = args;
    return { user: { id: 'user-1' }, tokens: { accessToken: 'access', refreshToken: 'refresh' } };
  };
  t.after(() => { authService.login = originalLogin; });

  const headers = {
    'cf-ipcountry': 'BJ',
    'user-agent': 'MyBudget/1.0 (iOS 18; iPhone 15)',
  };
  const req = {
    body: { email: 'amina@example.test', password: 'password' },
    ip: '203.0.113.42',
    get: (name) => headers[name.toLowerCase()],
  };
  let response;
  const res = {
    status(code) { this.statusCode = code; return this; },
    json(body) { response = body; return this; },
  };

  await authController.login(req, res, (error) => { throw error; });

  assert.deepEqual(loginArgs.requestInfo, {
    ip: '203.0.113.42',
    country: 'BJ',
    userAgent: 'MyBudget/1.0 (iOS 18; iPhone 15)',
  });
  assert.equal(response.success, true);
});
