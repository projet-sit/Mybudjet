const crypto = require('crypto');

/**
 * Vérifie la signature HMAC-SHA256 des webhooks SasPay.
 * La signature est envoyée dans l'en-tête `Sas-Signature` sous la forme :
 *   "timestamp.payload"
 * Où `payload` est le body de la requête en brut (raw body).
 * La comparaison se fait de manière constante en temps pour éviter les attaques de timing.
 *
 * @param {string} signature - En-tête Sas-Signature fournis par SasPay
 * @param {string} rawBody - Corps de la requête brut (tel quel reçu, sans parsing JSON)
 * @param {number} receivedTimestamp - Timestamp reçu dans la signature (secondes epoch)
 * @returns {boolean} true si la signature est valide
 */
function verifyWebhookSignature(signature, rawBody, receivedTimestamp) {
  if (!signature) return false;

  const parts = signature.split('.');
  if (parts.length !== 2) return false;

  const [timestamp, providedSignature] = parts;

  // Tolérance 300 secondes (5 minutes)
  const toleranceMs = 300 * 1000;
  const now = Date.now();

  // Vérifie que le timestamp n'est pas trop ancien ou futur
  if (Math.abs(now - Number(timestamp) * 1000) > toleranceMs) {
    return false;
  }

  // Clé secrète depuis les environnements
  const webhookSecret = process.env.SASPAY_WEBHOOK_SECRET || '';
  if (!webhookSecret) {
    console.warn('SASPAY_WEBHOOK_SECRET non configuré, acceptation du webhook en mode développement uniquement');
    return true; // En développement, on accepte (à restreindre en production)
  }

  // Construit le message de signature : "{timestamp}.{rawBody}"
  const message = `${timestamp}.${rawBody}`;

  // Comparaison constante en temps (constant-time comparison)
  const computedSignature = crypto.createHmac('sha256', webhookSecret).update(message).digest('hex');

  // compare Exactement les signatures hexadécimales
  return crypto.timingSafeEqual(
    Buffer.from(computedSignature, 'hex'),
    Buffer.from(providedSignature, 'hex')
  );
}

module.exports = {
  verifyWebhookSignature,
};
