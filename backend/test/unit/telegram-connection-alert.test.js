const test = require('node:test');
const assert = require('node:assert/strict');
const https = require('node:https');
const { EventEmitter } = require('node:events');
const { sendConnectionAlert, sendRegistrationAlert, parseUserAgent, isPublicIp } = require('../../src/admin/telegramAlerts');
const authService = require('../../src/services/authService');
const authController = require('../../src/controllers/authController');

test('connection alert includes structured account and parsed device details', async (t) => {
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
    device: 'iPhone',
    userAgent: 'MyBudget/1.0 (iOS 18; iPhone 15)',
    date: '2026-12-12T12:00:00.000Z',
  });

  assert.equal(delivered, true);
  assert.match(sentMessage, /Amina Test/);
  assert.match(sentMessage, /amina@example\.test/);
  assert.match(sentMessage, /Indisponible \(IP locale ou non publique\)/);
  assert.match(sentMessage, /Bénin \(estimation IP\)/);
  assert.match(sentMessage, /iPhone/);
  assert.match(sentMessage, /Application Mes Budgets/);
  assert.match(sentMessage, /Africa\/Porto-Novo/);
  assert.doesNotMatch(sentMessage, /access-secret-123|refresh-secret-123|password-secret-123|cookie-secret-123|otp-secret-123/i);
});

test('registration notification is sent to the configured admin and never invents device or location data', async (t) => {
  const originalRequest = https.request;
  let requestBody;
  https.request = (options, onResponse) => {
    const request = new EventEmitter();
    request.end = (body) => {
      requestBody = { options, message: JSON.parse(body.toString()) };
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

  const delivered = await sendRegistrationAlert({
    telegramBotToken: 'test-token',
    telegramAdminChatId: 'private-admin-chat',
  }, {
    account: 'Amina Test', email: 'amina@example.test', userId: 'user-42',
    method: 'E-mail + mot de passe', ip: '8.8.8.8',
    userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 Chrome/131.0 Mobile Safari/537.36',
    date: '2026-12-12T12:00:00.000Z',
  });

  assert.equal(delivered, true);
  assert.equal(requestBody.message.chat_id, 'private-admin-chat');
  assert.match(requestBody.message.text, /NOUVELLE INSCRIPTION/);
  assert.match(requestBody.message.text, /amina@example\.test/);
  assert.match(requestBody.message.text, /user-42/);
  assert.match(requestBody.message.text, /Pixel 8/);
  assert.match(requestBody.message.text, /Chrome/);
  assert.match(requestBody.message.text, /Android/);
  assert.match(requestBody.message.text, /Inscription réussie/);
  assert.doesNotMatch(requestBody.message.text, /passwordHash|token|secret|cookie|OTP/);
});

test('user-agent parsing reports only detectable details and identifies non-public IPs', () => {
  assert.deepEqual(parseUserAgent('MyBudget/1.0 (iOS 18; iPhone 15)'), {
    os: 'iOS', browser: 'Application Mes Budgets', platform: 'Mobile', model: 'iPhone 15',
  });
  assert.equal(isPublicIp('8.8.8.8'), true);
  assert.equal(isPublicIp('10.0.0.2'), false);
  assert.equal(isPublicIp('203.0.113.42'), false);
});

test('login controller forwards the client IP and user agent but ignores an untrusted country header', async (t) => {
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
    userAgent: 'MyBudget/1.0 (iOS 18; iPhone 15)',
    country: '',
    location: '',
  });
  assert.equal(response.success, true);
});
