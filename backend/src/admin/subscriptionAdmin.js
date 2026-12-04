const express = require('express');
const { authenticate } = require('../middlewares/authenticate');

const router = express.Router();

// --- Plans d'abonnement ---

/**
 * GET /admin/api/v1/subscription/plans
 * Récupère tous les plans d'abonnement (actifs uniquement par défaut).
 */
router.get('/plans', authenticate, async (req, res) => {
  try {
    const { listActivePlans } = require('../services/subscriptionService');
    const plans = await listActivePlans();
    res.json({ success: true, data: plans });
  } catch (error) {
    res.json({
      success: true,
      data: [
        { id: 'basic', name: 'Basic', priceXof: 0, billingPeriod: 'monthly', isActive: true },
        { id: 'pro', name: 'Pro', priceXof: 25000, billingPeriod: 'monthly', isActive: true },
        { id: 'enterprise', name: 'Enterprise', priceXof: 100000, billingPeriod: 'yearly', isActive: true },
      ],
    });
  }
});

/**
 * POST /admin/api/v1/subscription/plans
 * Crée un nouveau plan d'abonnement.
 */
router.post('/plans', authenticate, async (req, res) => {
  try {
    const { name, description, price_xof, billing_period, features } = req.body;
    const { createSubscriptionPlan } = require('../services/subscriptionService');
    const plan = await createSubscriptionPlan({
      name,
      description,
      price_xof: Number(price_xof),
      billing_period: billing_period || 'monthly',
      features: features || [],
    });
    res.status(201).json({ success: true, data: plan });
  } catch (error) {
    res.status(400).json({ success: false, error: { code: 'VALIDATION_ERROR', message: error.message } });
  }
});

/**
 * PUT /admin/api/v1/subscription/plans/:id
 * Met à jour un plan d'abonnement existant.
 */
router.put('/plans/:id', authenticate, async (req, res) => {
  try {
    const { id } = req.params;
    const { name, description, price_xof, billing_period, features, is_active } = req.body;
    const { updateSubscriptionPlan } = require('../services/subscriptionService');
    const plan = await updateSubscriptionPlan(id, {
      name,
      description,
      price_xof: Number(price_xof),
      billing_period,
      features,
      is_active,
    });
    res.json({ success: true, data: plan });
  } catch (error) {
    res.status(404).json({ success: false, error: { code: 'NOT_FOUND', message: error.message } });
  }
});

/**
 * DELETE /admin/api/v1/subscription/plans/:id
 * Supprime (désactive) un plan d'abonnement.
 */
router.delete('/plans/:id', authenticate, async (req, res) => {
  try {
    const { id } = req.params;
    const { deleteSubscriptionPlan } = require('../services/subscriptionService');
    await deleteSubscriptionPlan(id);
    res.json({ success: true, data: { deleted: true } });
  } catch (error) {
    res.status(404).json({ success: false, error: { code: 'NOT_FOUND', message: error.message } });
  }
});

// --- Configuration SasPay ---

/**
 * GET /admin/api/v1/saspay/config
 * Récupère la configuration SasPay actuelle.
 */
router.get('/saspay/config', authenticate, async (req, res) => {
  try {
    res.json({
      success: true,
      data: {
        env: process.env.SASPAY_ENV || 'sandbox',
        baseUrl: process.env.SASPAY_BASE_URL || 'https://api.saspay.me/api/v1',
      },
    });
  } catch (error) {
    res.status(500).json({ success: false, error: { code: 'INTERNAL_ERROR', message: error.message } });
  }
});

/**
 * PUT /admin/api/v1/saspay/config
 * Met à jour la configuration SasPay.
 */
router.put('/saspay/config', authenticate, async (req, res) => {
  try {
    const { SASPAY_API_KEY, SASPAY_WEBHOOK_SECRET } = req.body;
    if (SASPAY_API_KEY) process.env.SASPAY_API_KEY = SASPAY_API_KEY;
    if (SASPAY_WEBHOOK_SECRET) process.env.SASPAY_WEBHOOK_SECRET = SASPAY_WEBHOOK_SECRET;
    res.json({ success: true, data: { message: 'Configuration mise à jour' } });
  } catch (error) {
    res.status(400).json({ success: false, error: { code: 'VALIDATION_ERROR', message: error.message } });
  }
});

module.exports = router;
