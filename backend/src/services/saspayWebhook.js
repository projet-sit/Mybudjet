const crypto = require('crypto');
const env = require('../config/env');

/**
 * Vérifie la signature HMAC-SHA256 d'un webhook SasPay.
 *
 * SasPay envoie trois en-têtes :
 *   X-Webhook-Signature : HMAC-SHA256 hexadécimal
 *   X-Webhook-Timestamp : horodatage Unix en secondes
 *   X-Webhook-Event     : type d'événement (transaction.success…)
 *
 * La signature couvre `${timestamp}.${corps brut}`. Deux contrôles sont
 * indispensables : l'âge (5 minutes) et la signature elle-même, recalculée sur
 * le corps brut reçu (jamais sur une re-sérialisation).
 *
 * Sans secret configuré, la vérification échoue toujours : le webhook ne doit
 * jamais être accepté « en développement ».
 */
const TOLERANCE_SECONDS = 300;

function resolveSecret(explicitSecret) {
  return explicitSecret || env.saspay.webhookSecret || process.env.SASPAY_WEBHOOK_SECRET || '';
}

function verifyWebhookSignature({
  signature,
  timestamp,
  rawBody,
  secret,
  now = Date.now(),
} = {}) {
  const webhookSecret = resolveSecret(secret);
  if (!webhookSecret) return false;
  if (!signature || timestamp === undefined || timestamp === null || rawBody === undefined) {
    return false;
  }

  const receivedAt = Number(timestamp);
  if (!Number.isFinite(receivedAt)) return false;
  const nowSeconds = Math.floor(now / 1000);
  if (Math.abs(nowSeconds - receivedAt) > TOLERANCE_SECONDS) return false;

  const body = Buffer.isBuffer(rawBody) ? rawBody.toString('utf8') : String(rawBody);
  const expected = crypto
    .createHmac('sha256', webhookSecret)
    .update(`${timestamp}.${body}`)
    .digest();

  const providedHex = String(signature).trim();
  if (!/^[a-f0-9]+$/i.test(providedHex) || providedHex.length % 2 !== 0) return false;
  const provided = Buffer.from(providedHex, 'hex');
  if (provided.length !== expected.length) return false;
  return crypto.timingSafeEqual(expected, provided);
}

module.exports = {
  TOLERANCE_SECONDS,
  verifyWebhookSignature,
};
