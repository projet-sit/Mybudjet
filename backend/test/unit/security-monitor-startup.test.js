const test = require('node:test');
const assert = require('node:assert/strict');

test('security monitor can be loaded by the production app', () => {
  const monitor = require('../../src/middlewares/securityMonitor');
  assert.equal(typeof monitor.securityMonitor, 'function');
});
