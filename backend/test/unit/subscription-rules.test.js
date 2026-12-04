const test = require('node:test');
const assert = require('node:assert/strict');
const {
  subStatus,
  text,
  uuid,
} = require('../../src/services/subscriptionService');

const VALID_UUID = '11111111-1111-4111-8111-111111111111';

function expectValidation(fn) {
  try {
    fn();
  } catch (error) {
    assert.equal(error.code, 'VALIDATION_ERROR', 'erreur de validation attendue');
    assert.equal(error.statusCode, 400);
    return error;
  }
  assert.fail('une validation doit échouer');
}

test('status : valeurs encadrées', () => {
  assert.deepEqual(subStatus('trial'), 'trial');
  assert.deepEqual(subStatus('active'), 'active');
  assert.deepEqual(subStatus('canceled'), 'canceled');
  assert.deepEqual(subStatus('expired'), 'expired');
  expectValidation(() => subStatus(''));
  expectValidation(() => subStatus('pending'));
  expectValidation(() => subStatus('unknown'));
});

test('text : validation basique', () => {
  assert.equal(text('  Banque UBA  ', 100, 'Nom'), 'Banque UBA');
  expectValidation(() => text('', 100, 'Nom', true));
  expectValidation(() => text('x'.repeat(101), 100, 'Nom'));
  expectValidation(() => text(null, 100, 'Nom', true));
});

test('uuid : validation UUID', () => {
  assert.equal(uuid(VALID_UUID, 'ID'), VALID_UUID);
  expectValidation(() => uuid('pas-un-uuid', 'ID'));
  expectValidation(() => uuid('', 'ID'));
});
