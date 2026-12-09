const test = require('node:test');
const assert = require('node:assert/strict');
const ApiError = require('../../src/utils/ApiError');
const { sendRegistrationCode, sendPasswordResetCode } = require('../../src/services/emailDeliveryService');

const payload = {
  email: 'awa@example.com',
  code: '012345',
  expiresMinutes: 10,
};

test('envoie le code OTP de réinitialisation par e-mail via Resend', async () => {
  let sent;
  class FakeResend {
    constructor() {
      this.emails = { send: async (message) => { sent = message; return { data: { id: 'mail_reset' }, error: null }; } };
    }
  }
  const result = await sendPasswordResetCode({ email: payload.email, code: payload.code, expiresMinutes: 10 }, {
    env: { resend: { apiKey: 're_test_key', from: 'MyBudget <otp@example.test>' }, smtp: { host: null, from: null } },
    Resend: FakeResend,
  });
  assert.equal(result.delivered, 'resend');
  assert.deepEqual(sent.to, [payload.email]);
  assert.match(sent.subject, /réinitialisation/i);
  assert.match(sent.text, /012345/);
  assert.match(sent.html, /012345/);
});

test('envoie le code avec Resend et ne divulgue pas le secret au client', async () => {
  let sent;
  class FakeResend {
    constructor(key) {
      assert.equal(key, 're_test_key');
      this.emails = { send: async (message) => { sent = message; return { data: { id: 'mail_1' }, error: null }; } };
    }
  }
  const result = await sendRegistrationCode(payload, {
    env: {
      resend: { apiKey: 're_test_key', from: 'MyBudget <otp@example.test>' },
      smtp: { host: 'smtp.invalid', from: 'legacy@example.test' },
    },
    Resend: FakeResend,
  });
  assert.equal(result.delivered, 'resend');
  assert.deepEqual(sent.to, ['awa@example.com']);
  assert.equal(sent.from, 'MyBudget <otp@example.test>');
  assert.match(sent.text, /012345/);
  assert.match(sent.html, /10 minutes/);
});

test('refuse de signaler une livraison si Resend retourne une erreur', async () => {
  class FailedResend {
    constructor() {
      this.emails = { send: async () => ({ data: null, error: new Error('secret provider details') }) };
    }
  }
  await assert.rejects(
    sendRegistrationCode(payload, {
      env: {
        resend: { apiKey: 're_test_key', from: 'otp@example.test' },
        smtp: { host: null, from: null },
      },
      Resend: FailedResend,
    }),
    (error) => error instanceof ApiError && error.statusCode === 502 && !error.message.includes('secret provider details'),
  );
});

test('utilise l’API HTTPS Brevo avec un expéditeur vérifié', async () => {
  let request;
  const result = await sendRegistrationCode(payload, {
    env: {
      resend: { apiKey: null, from: null },
      brevo: {
        apiKey: 'xkeysib_test_key',
        fromEmail: 'mybudget@gmail.com',
        fromName: 'MyBudget',
      },
      smtp: { host: null, from: null },
    },
    fetch: async (url, options) => {
      request = { url, options };
      return { ok: true };
    },
  });
  assert.equal(result.delivered, 'brevo');
  assert.equal(request.url, 'https://api.brevo.com/v3/smtp/email');
  assert.equal(request.options.headers['api-key'], 'xkeysib_test_key');
  const body = JSON.parse(request.options.body);
  assert.deepEqual(body.to, [{ email: 'awa@example.com' }]);
  assert.equal(body.sender.email, 'mybudget@gmail.com');
  assert.match(body.textContent, /012345/);
});

test('masque les erreurs du fournisseur Brevo', async () => {
  await assert.rejects(
    sendRegistrationCode(payload, {
      env: {
        resend: { apiKey: null, from: null },
        brevo: { apiKey: 'xkeysib_test_key', fromEmail: 'mybudget@gmail.com' },
        smtp: { host: null, from: null },
      },
      fetch: async () => ({ ok: false, status: 401 }),
    }),
    (error) => error instanceof ApiError && error.statusCode === 502,
  );
});

test('ne déclare pas une livraison réussie si la requête Brevo échoue au réseau', async () => {
  await assert.rejects(
    sendRegistrationCode(payload, {
      env: {
        resend: { apiKey: null, from: null },
        brevo: { apiKey: 'xkeysib_test_key', fromEmail: 'mybudget@gmail.com' },
        smtp: { host: null, from: null },
      },
      fetch: async () => { throw new Error('private transport detail'); },
    }),
    (error) => error instanceof ApiError && error.statusCode === 502 && !error.message.includes('private transport detail'),
  );
});
