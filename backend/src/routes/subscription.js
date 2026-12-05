const express = require('express');
const controller = require('../controllers/subscriptionController');
const { authenticate } = require('../middlewares/authenticate');

const router = express.Router();

// Routes publiques de consultation des plans.
router.get('/plans', controller.listPlans);
router.get('/plans/active', controller.listActivePlans);
router.get('/plans/:id', controller.getPlan);

// Routes authentifiées : statut, historique et paiement.
router.get('/status', authenticate, controller.getStatus);
router.get('/payments', authenticate, controller.listPayments);
router.get('/payments/:id', authenticate, controller.getPayment);
router.post('/cancel', authenticate, controller.cancelSubscription);
// Crée une session de checkout SasPay pour le plan demandé. Aucune activation
// n'a lieu ici : elle se produit après vérification serveur du paiement.
router.post('/:planId', authenticate, controller.createSubscription);

module.exports = router;
