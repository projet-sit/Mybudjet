const test = require('node:test');
const assert = require('node:assert/strict');
const budgetRepository = require('../../src/repositories/budgetRepository');
const ApiError = require('../../src/utils/ApiError');

test('budgetRepository exports summary and carryOverRecurring', () => {
  assert.equal(typeof budgetRepository.create, 'function');
  assert.equal(typeof budgetRepository.list, 'function');
  assert.equal(typeof budgetRepository.update, 'function');
  assert.equal(typeof budgetRepository.remove, 'function');
  assert.equal(typeof budgetRepository.summary, 'function');
  assert.equal(typeof budgetRepository.carryOverRecurring, 'function');
});

test('budget ranges reject malformed and non-calendar periods', () => {
  assert.throws(
    () => budgetRepository.validatePeriodRange('monthly', '2024-02-01', '2024-02-28'),
    (error) => error instanceof ApiError,
  );
  assert.throws(
    () => budgetRepository.validatePeriodRange('weekly', '2026-03-01', '2026-03-07'),
    (error) => error instanceof ApiError,
  );
});
