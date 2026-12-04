const express = require('express');
const { verifyWebhookSignature } = require('../services/saspayWebhook');
const ApiError = require('../utils/ApiError');
const db = require('../config/db');

const router = express.Router();

// Middleware pour extraire le body brut (nécessaire pour la signature)
router.use((req, res, next) => {
  // Stocke le body brut avant le parsing JSON
  let body = '';
  req.on('data', chunk => { body += chunk; });
  req.on('end', () => {
    req.rawBody = body;
    next();
  });
});

// Route de réception des webhooks SasPay
router.post('/webhook', async (req, res) => {
  try {
    const signature = req.headers['sas-signature'];
    if (!signature) {
      return res.status(400).json({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'En-tête Sas-Signature manquant' },
      });
    }

    // Vérifie la signature du webhook
    const isValid = verifyWebhookSignature(
      signature,
      req.rawBody,
      Math.floor(Date.now() / 1000)
    );

    if (!isValid) {
      return res.status(400).json({
        success: false,
        error: { code: 'WEBHOOK_SIGNATURE_INVALID', message: 'Signature de webhook invalide' },
      });
    }

    // Parse le body JSON
    let event;
    try {
      event = JSON.parse(req.rawBody);
    } catch (e) {
      return res.status(400).json({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'Body JSON invalide' },
      });
    }

    // Déclarer toutes les variables au niveau function (portée switch)
    let subscription_id, user_id, plan_name, status, reference, amount, currency, customer_id, profile;

    switch (event.type) {
      case 'payment_success':
      case 'payment_completed':
        // Paiement réussi
        ({ reference, amount, currency, customer_id } = event.data);
        const idempotencyKey = req.headers['idempotency-key'];

        if (!idempotencyKey) {
          return res.status(400).json({
            success: false,
            error: { code: 'VALIDATION_ERROR', message: 'Idempotency-Key manquant' },
          });
        }

        // Vérifie si une transaction avec cette clé d'idempotence existe déjà
        const [existing] = await db.query(
          'SELECT id FROM enterprise_transactions WHERE profile_id = ? AND label = ?',
          [customer_id, reference]
        );

        if (existing.length > 0) {
          return res.json({
            success: true,
            data: { id: existing[0].id, idempotent: true },
          });
        }

        // Crée une transaction de revenu
        const [result] = await db.query(
          `INSERT INTO enterprise_transactions
            (profile_id, account_id, type, amount_xof, label, category, occurred_on, document_id)
           VALUES (?, ?, 'income', ?, ?, ?, CURRENT_DATE, NULL)`,
          [customer_id, customer_id, amount, reference, 'SasPay payment']
        );

        return res.json({
          success: true,
          data: { id: result.insertId, idempotent: false },
        });

      case 'subscription_created':
      case 'subscription_active':
        // Abonnement créé/actif
        ({ subscription_id, user_id, plan_name, status } = event.data);

        // Vérifie/existe le profil entreprise
        profile = await db.query(
          'SELECT * FROM enterprise_profiles WHERE user_id = ?',
          [user_id]
        );

        if (profile.length === 0) {
          return res.status(404).json({
            success: false,
            error: { code: 'NOT_FOUND', message: 'Profil entreprise introuvable' },
          });
        }

        // Met à jour le statut de l'abonnement
        await db.query(
          `UPDATE enterprise_subscriptions
             SET status = ?, updated_at = now()
           WHERE profile_id = ?`,
          [status, profile[0].id]
        );

        // Met à jour le statut du profil
        await db.query(
          `UPDATE enterprise_profiles
             SET subscription_status = ?, subscription_ends_at = NULL, updated_at = now()
           WHERE user_id = ?`,
          [status, user_id]
        );

        return res.json({
          success: true,
          data: { subscriptionId: subscription_id, profileId: profile[0].id },
        });

      case 'subscription_canceled':
        // Abonnement annulé
        ({ subscription_id, user_id } = event.data);

        profile = await db.query(
          'SELECT * FROM enterprise_profiles WHERE user_id = ?',
          [user_id]
        );

        if (profile.length === 0) {
          return res.status(404).json({ error: 'Profil introuvable', success: false });
        }

        await db.query(
          `UPDATE enterprise_subscriptions SET status = 'canceled', cancelled_at = now() WHERE profile_id = ?`,
          [profile[0].id]
        );

        await db.query(
          `UPDATE enterprise_profiles SET subscription_status = 'canceled', subscription_started_at = NULL, subscription_ends_at = NULL WHERE user_id = ?`,
          [user_id]
        );

        return res.json({ success: true, data: { subscriptionId: subscription_id } });

      default:
        return res.status(200).json({ success: true, data: { type: event.type, received: true } });
    }
  } catch (error) {
    console.error('Erreur webhook SasPay:', error);
    return res.status(500).json({
      success: false,
      error: { code: 'WEBHOOK_PROCESSING_ERROR', message: error.message },
    });
  }
});

module.exports = router;
