const test = require('node:test');
const assert = require('node:assert/strict');
const { periodRange, isValidDateOnly } = require('../../src/utils/dates');

test('weekly budgets use Monday through Sunday across month boundaries', () => {
  assert.deepEqual(periodRange('weekly', '2026-03-01'), {
    startDate: '2026-02-23',
    endDate: '2026-03-01',
  });
});

test('monthly budgets use the calendar month including leap day', () => {
  assert.deepEqual(periodRange('monthly', '2024-02-15'), {
    startDate: '2024-02-01',
    endDate: '2024-02-29',
  });
});

test('date-only validation rejects dates that JavaScript would normalize', () => {
  assert.equal(isValidDateOnly('2026-02-31'), false);
  assert.equal(isValidDateOnly('2024-02-29'), true);
});
