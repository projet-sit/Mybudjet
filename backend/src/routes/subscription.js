const express = require('express');
const controller = require('../controllers/subscriptionController');

const router = express.Router();

// Routes publiques de consultation des plans.
router.get('/plans', controller.listPlans);
router.get('/plans/active', controller.listActivePlans);
router.get('/plans/:id', controller.getPlan);

// Routes d'abonnement (nécessitent auth).
router.post('/:planId', controller.createSubscription);
router.post('/cancel', controller.cancelSubscription);

module.exports = router;
