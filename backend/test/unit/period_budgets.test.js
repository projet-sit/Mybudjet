const test = require('node:test');
const assert = require('node:assert/strict');
const budgetRepository = require('../../src/repositories/budgetRepository');

test('budgetRepository exports summary and carryOverRecurring', () => {
  assert.equal(typeof budgetRepository.create, 'function');
  assert.equal(typeof budgetRepository.list, 'function');
  assert.equal(typeof budgetRepository.update, 'function');
  assert.equal(typeof budgetRepository.remove, 'function');
  assert.equal(typeof budgetRepository.summary, 'function');
  assert.equal(typeof budgetRepository.carryOverRecurring, 'function');
});
