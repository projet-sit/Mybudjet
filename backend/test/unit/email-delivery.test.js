const test = require('node:test');
const assert = require('node:assert/strict');
const ApiError = require('../../src/utils/ApiError');
const { sendRegistrationCode } = require('../../src/services/emailDeliveryService');

const payload = {
  email: 'awa@example.com',
  code: '012345',
  expiresMinutes: 10,
};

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
