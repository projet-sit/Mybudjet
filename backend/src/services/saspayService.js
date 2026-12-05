const env = require('../config/env');
const ApiError = require('../utils/ApiError');
const logger = require('../utils/logger');

/**
 * Client serveur de l'API SasPay (checkout hébergé + vérification).
 * Documentation de référence : https://docs.saspay.me/api-reference
 *
 * Règles de sûreté :
 * - la clé secrète ne quitte jamais le serveur ;
 * - aucune activation d'abonnement n'est décidée ici : le service expose
 *   seulement l'état réel du fournisseur, l'activation se fait en base dans
 *   paymentService après vérification serveur ;
 * - un délai réseau borne chaque appel pour ne jamais bloquer une requête.
 */

const PLACEHOLDER_PATTERN = /(example|placeholder|change[-_ ]?me|your[-_ ]?key|xxx+)/i;

function normalizeBaseUrl(value) {
  return String(value || '').replace(/\/+$/, '');
}

function apiKeyLooksValid(key) {
  if (!key) return false;
  const value = String(key).trim();
  if (PLACEHOLDER_PATTERN.test(value)) return false;
  return /^sk_(live|test)_[A-Za-z0-9]{8,}$/.test(value);
}

function isConfigured() {
  return apiKeyLooksValid(env.saspay.apiKey);
}

function assertConfigured() {
  if (!isConfigured()) {
    throw new ApiError(
      503,
      'SASPAY_NOT_CONFIGURED',
      'Le paiement SasPay n’est pas configuré sur le serveur. Renseigne SASPAY_API_KEY (clé sk_live_… ou sk_test_…) puis redémarre le service.',
    );
  }
}

/** Montant entier XOF -> chaîne décimale attendue par SasPay. */
function formatAmount(amountXof) {
  const value = Number(amountXof);
  if (!Number.isFinite(value) || value < 0 || !Number.isInteger(value)) {
    throw ApiError.validation('Montant de paiement invalide');
  }
  return `${value}.00`;
}

async function request(path, { method = 'GET', body } = {}) {
  assertConfigured();
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), env.saspay.timeoutMs);
  const url = `${normalizeBaseUrl(env.saspay.baseUrl)}${path}`;
  try {
    const response = await fetch(url, {
      method,
      headers: {
        Authorization: `Bearer ${String(env.saspay.apiKey).trim()}`,
        Accept: 'application/json',
        ...(body ? { 'Content-Type': 'application/json' } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
      signal: controller.signal,
    });

    const text = await response.text();
    let payload = null;
    if (text) {
      try {
        payload = JSON.parse(text);
      } catch (_) {
        payload = { message: text.slice(0, 500) };
      }
    }

    if (!response.ok) {
      const providerCode = payload?.code || null;
      const providerMessage = payload?.message || `SasPay a répondu ${response.status}`;
      logger.warn('saspay_request_failed', {
        path,
        status: response.status,
        providerCode,
      });
      throw new ApiError(
        502,
        'SASPAY_REQUEST_FAILED',
        `Paiement indisponible : ${providerMessage}`,
        { providerStatus: response.status, providerCode },
      );
    }

    return payload || {};
  } catch (error) {
    if (error.name === 'AbortError') {
      throw new ApiError(
        504,
        'SASPAY_TIMEOUT',
        'Le service de paiement ne répond pas. Réessaie dans un instant.',
      );
    }
    throw error;
  } finally {
    clearTimeout(timeout);
  }
}

/**
 * Crée une session de checkout hébergée.
 * @returns {Promise<{id:string, checkoutUrl:string, slug:string|null, status:string, raw:object}>}
 */
async function createCheckoutSession({
  amountXof,
  currency = env.saspay.currency,
  description,
  customerEmail,
  customerName,
  customerPhone,
  country,
  returnUrl,
  metadata,
}) {
  if (!customerEmail) {
    throw ApiError.validation('Une adresse e-mail est requise pour le paiement');
  }
  const payload = {
    amount: formatAmount(amountXof),
    currency,
    description: String(description || 'Abonnement MyBudget').slice(0, 255),
    customer_email: customerEmail,
    customer_name: customerName || 'Client MyBudget',
    ...(customerPhone ? { customer_phone: customerPhone } : {}),
    ...(country ? { country: String(country).toUpperCase().slice(0, 2) } : {}),
    ...(returnUrl ? { return_url: returnUrl } : {}),
    ...(metadata ? { metadata } : {}),
  };
  const session = await request('/checkout-sessions/', { method: 'POST', body: payload });
  if (!session?.id || !session?.checkout_url) {
    throw new ApiError(
      502,
      'SASPAY_INVALID_RESPONSE',
      'SasPay n’a pas renvoyé de session de paiement valide.',
    );
  }
  return {
    id: String(session.id),
    checkoutUrl: String(session.checkout_url),
    slug: session.slug || null,
    status: session.status || 'PENDING',
    raw: session,
  };
}

/** Statut léger d'une session de checkout (revérifié côté passerelle). */
async function getCheckoutStatus(sessionId) {
  if (!sessionId) throw ApiError.validation('Référence de paiement manquante');
  return request(`/checkout-sessions/${encodeURIComponent(sessionId)}/status/`);
}

/** Vérification complète d'une transaction (revérifiée si PENDING). */
async function verifyPayment(transactionId) {
  if (!transactionId) throw ApiError.validation('Transaction de paiement manquante');
  return request(`/payments/${encodeURIComponent(transactionId)}/verify/`);
}

module.exports = {
  isConfigured,
  apiKeyLooksValid,
  formatAmount,
  createCheckoutSession,
  getCheckoutStatus,
  verifyPayment,
  // Exported for focused unit tests.
  normalizeBaseUrl,
};
