const express = require('express');
const { verifyWebhookSignature } = require('../services/saspayWebhook');
const saspayService = require('../services/saspayService');
const paymentService = require('../services/paymentService');
const { authenticate } = require('../middlewares/authenticate');
const { success } = require('../utils/response');
const ApiError = require('../utils/ApiError');
const logger = require('../utils/logger');
const { resolveLanguage, translateMessage } = require('../utils/localizedMessages');
const { sendSecurityAlert, isBot } = require('../admin/telegramAlerts');

const router = express.Router();

/**
 * Réception des webhooks SasPay.
 *
 * - corps brut capturé dans app.js (express.json verify) : la signature est
 *   vérifiée sur les octets exacts reçus ;
 * - en-têtes réels : X-Webhook-Signature, X-Webhook-Timestamp, X-Webhook-Event ;
 * - idempotence garantie par payment_events (clé unique) ;
 * - aucune activation sur simple appel : paymentService revérifie l'état réel
 *   chez SasPay avant d'activer l'abonnement.
 *
 * On répond 503 tant que la clé API n'est pas configurée pour que SasPay
 * réessaie plus tard (aucun événement n'est consommé dans ce cas).
 */
router.post('/webhook', async (req, res, next) => {
  try {
    const rawBody = req.rawBody;
    const signature = req.get('X-Webhook-Signature') || req.get('x-webhook-signature');
    const timestamp = req.get('X-Webhook-Timestamp') || req.get('x-webhook-timestamp');
    const headerEvent = req.get('X-Webhook-Event') || req.get('x-webhook-event');

    const valid = verifyWebhookSignature({ signature, timestamp, rawBody });
    if (!valid) {
      void sendSecurityAlert({
        type: 'Webhook SasPay signature invalide',
        details: 'Tentative de webhook avec signature HMAC invalide',
        account: '—',
        ip: String(req.ip || '').replace(/^::ffff:/, ''),
        userAgent: String(req.get('user-agent') || ''),
        isBot: isBot(String(req.get('user-agent') || '')),
        location: '—',
        date: new Date().toISOString(),
      }).catch(() => {});
      return res.status(401).json({
        success: false,
        error: {
          code: 'WEBHOOK_SIGNATURE_INVALID',
          message: translateMessage('Signature de webhook invalide', resolveLanguage(req)),
        },
      });
    }

    if (!saspayService.isConfigured()) {
      logger.warn('saspay_webhook_without_api_key', { eventType: headerEvent || null });
      return res.status(503).json({
        success: false,
        error: {
          code: 'SASPAY_NOT_CONFIGURED',
          message: translateMessage(
            'Le paiement n’est pas configuré sur le serveur',
            resolveLanguage(req),
          ),
        },
      });
    }

    let payload = req.body;
    if (!payload || typeof payload !== 'object' || Array.isArray(payload)) {
      try {
        payload = JSON.parse(Buffer.isBuffer(rawBody) ? rawBody.toString('utf8') : String(rawBody || ''));
      } catch (_) {
        throw ApiError.validation('Corps de webhook JSON invalide');
      }
    }

    const result = await paymentService.handleWebhook({
      eventType: headerEvent || payload?.event,
      payload,
    });

    return res.status(200).json({ success: true, data: result });
  } catch (error) {
    return next(error);
  }
});

// Routes authentifiées : création du checkout et suivi des paiements.
router.use(authenticate);

router.post('/checkout', async (req, res, next) => {
  try {
    const planId = req.body?.planId || req.body?.plan_id;
    if (!planId) throw ApiError.validation('planId est requis');
    const checkout = await paymentService.createSubscriptionCheckout(req.uid, planId, {
      returnUrl: req.body?.returnUrl,
      customerEmail: req.body?.customerEmail,
      customerName: req.body?.customerName,
    });
    return success(res, checkout, 201);
  } catch (error) {
    return next(error);
  }
});

router.get('/payments', async (req, res, next) => {
  try {
    return success(res, {
      payments: await paymentService.listPayments(req.uid, { limit: req.query?.limit }),
    });
  } catch (error) {
    return next(error);
  }
});

router.get('/payments/:id', async (req, res, next) => {
  try {
    return success(res, {
      payment: await paymentService.getPaymentStatus(req.uid, req.params.id),
    });
  } catch (error) {
    return next(error);
  }
});

router.post('/payments/:id/refresh', async (req, res, next) => {
  try {
    return success(res, {
      payment: await paymentService.getPaymentStatus(req.uid, req.params.id),
    });
  } catch (error) {
    return next(error);
  }
});

module.exports = router;
