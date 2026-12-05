const test = require('node:test');
const assert = require('node:assert/strict');

const { normalizePermissions } = require('../../src/services/enterpriseCollaboratorService');
const emailDelivery = require('../../src/services/emailDeliveryService');

test('enterprise collaborator permissions accept known values, deduplicate, and reject empty/unknown values', () => {
  assert.deepEqual(normalizePermissions(['viewFinances', 'manageUsers', 'viewFinances']), [
    'viewFinances', 'manageUsers',
  ]);
  assert.throws(() => normalizePermissions([]), (error) => error.statusCode === 400);
  assert.throws(() => normalizePermissions(['root']), (error) => error.statusCode === 400);
});

test('enterprise invitation email uses the configured provider and escapes HTML fields', async () => {
  let delivered;
  class FakeResend {
    constructor(key) { assert.equal(key, 'test-key'); this.emails = { send: async (message) => { delivered = message; return { data: { id: 'test' } }; } }; }
  }
  await emailDelivery.sendEnterpriseInvitation({
    email: 'new.user@example.test',
    name: '<img src=x>',
    companyName: '<Acme>',
    inviterName: 'Owner & Co',
    expiresDays: 7,
  }, {
    env: {
      resend: { apiKey: 'test-key', from: 'MyBudget <test@example.test>' },
      brevo: {},
      smtp: {},
    },
    Resend: FakeResend,
  });
  assert.equal(delivered.to[0], 'new.user@example.test');
  assert.match(delivered.html, /&lt;img src=x&gt;/);
  assert.match(delivered.html, /&lt;Acme&gt;/);
  assert.match(delivered.html, /Owner &amp; Co/);
});
