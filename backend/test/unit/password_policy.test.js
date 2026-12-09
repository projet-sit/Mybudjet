const test = require('node:test');
const assert = require('node:assert/strict');
const { validatePassword, MAX_PASSWORD_BYTES } = require('../../src/utils/passwordPolicy');

test('accepts a password meeting the shared account policy', () => {
  assert.equal(validatePassword('StrongPass123'), 'StrongPass123');
});

test('rejects passwords shorter than ten characters', () => {
  assert.throws(() => validatePassword('Abc123'), /10/);
});

test('requires uppercase, lowercase and a digit', () => {
  for (const password of ['lowercase123', 'UPPERCASE123', 'NoDigitsHere']) {
    assert.throws(() => validatePassword(password), /majuscule.*minuscule.*chiffre/i);
  }
});

test('rejects passwords that exceed bcrypt’s effective byte limit', () => {
  assert.throws(
    () => validatePassword(`Aa1${'x'.repeat(MAX_PASSWORD_BYTES)}`),
    /72 octets/i,
  );
});
