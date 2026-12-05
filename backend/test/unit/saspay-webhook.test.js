const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const {
  verifyWebhookSignature,
  TOLERANCE_SECONDS,
} = require('../../src/services/saspayWebhook');

const SECRET = 'whsec_test_only_not_a_real_secret';
const NOW = Date.UTC(2026, 0, 15, 12, 0, 0); // 15 janvier 2026 12:00 UTC
const NOW_SECONDS = Math.floor(NOW / 1000);

function sign({ timestamp = NOW_SECONDS, body = '{"event":"webhook.test"}', secret = SECRET } = {}) {
  return crypto
    .createHmac('sha256', secret)
    .update(`${timestamp}.${body}`)
    .digest('hex');
}

test('signature valide sur le corps brut : acceptée', () => {
  const rawBody = '{"event":"transaction.success","data":{"id":"trx_1"}}';
  const timestamp = NOW_SECONDS;
  assert.equal(
    verifyWebhookSignature({
      signature: sign({ timestamp, body: rawBody }),
      timestamp,
      rawBody: Buffer.from(rawBody),
      secret: SECRET,
      now: NOW,
    }),
    true,
  );
});

test('corps modifié après signature : refusé', () => {
  const original = '{"event":"transaction.success","data":{"id":"trx_1"}}';
  const tampered = '{"event":"transaction.success","data":{"id":"trx_2"}}';
  const timestamp = NOW_SECONDS;
  assert.equal(
    verifyWebhookSignature({
      signature: sign({ timestamp, body: original }),
      timestamp,
      rawBody: tampered,
      secret: SECRET,
      now: NOW,
    }),
    false,
  );
});

test('signature calculée sur une re-sérialisation JSON : refusée', () => {
  const compact = '{"a":1,"b":2}';
  const spaced = '{"a": 1, "b": 2}';
  const timestamp = NOW_SECONDS;
  assert.notEqual(compact, spaced);
  assert.equal(
    verifyWebhookSignature({
      signature: sign({ timestamp, body: compact }),
      timestamp,
      rawBody: spaced,
      secret: SECRET,
      now: NOW,
    }),
    false,
  );
});

test('horodatage expiré (au-delà de la tolérance) : refusé', () => {
  const rawBody = '{"event":"webhook.test"}';
  const oldTimestamp = NOW_SECONDS - TOLERANCE_SECONDS - 1;
  assert.equal(
    verifyWebhookSignature({
      signature: sign({ timestamp: oldTimestamp, body: rawBody }),
      timestamp: oldTimestamp,
      rawBody,
      secret: SECRET,
      now: NOW,
    }),
    false,
  );
});

test('horodatage futur (au-delà de la tolérance) : refusé', () => {
  const rawBody = '{"event":"webhook.test"}';
  const futureTimestamp = NOW_SECONDS + TOLERANCE_SECONDS + 1;
  assert.equal(
    verifyWebhookSignature({
      signature: sign({ timestamp: futureTimestamp, body: rawBody }),
      timestamp: futureTimestamp,
      rawBody,
      secret: SECRET,
      now: NOW,
    }),
    false,
  );
});

test('secret absent : toujours refusé, même avec une signature cohérente', () => {
  const rawBody = '{"event":"webhook.test"}';
  const timestamp = NOW_SECONDS;
  assert.equal(
    verifyWebhookSignature({
      signature: sign({ timestamp, body: rawBody, secret: '' }),
      timestamp,
      rawBody,
      secret: '',
      now: NOW,
    }),
    false,
  );
});

test('signature malformée (non hexadécimale, longueur impaire) : refusée', () => {
  const rawBody = '{"event":"webhook.test"}';
  const timestamp = NOW_SECONDS;
  for (const signature of ['', 'zzzz', 'abc', 'not-a-signature']) {
    assert.equal(
      verifyWebhookSignature({
        signature,
        timestamp,
        rawBody,
        secret: SECRET,
        now: NOW,
      }),
      false,
      `signature ${JSON.stringify(signature)} doit être refusée`,
    );
  }
});

test('en-têtes manquants : refusés', () => {
  const rawBody = '{"event":"webhook.test"}';
  assert.equal(
    verifyWebhookSignature({ rawBody, secret: SECRET, now: NOW }),
    false,
  );
  assert.equal(
    verifyWebhookSignature({
      signature: sign(),
      rawBody,
      secret: SECRET,
      now: NOW,
    }),
    false,
  );
});
