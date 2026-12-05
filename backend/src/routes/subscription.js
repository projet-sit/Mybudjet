const express = require('express');
const controller = require('../controllers/subscriptionController');
const { authenticate } = require('../middlewares/authenticate');

const router = express.Router();

// Routes publiques de consultation des plans.
router.get('/plans', controller.listPlans);
router.get('/plans/active', controller.listActivePlans);
router.get('/plans/:id', controller.getPlan);

// Routes d'abonnement : seuls les plans sont consultables sans session.
router.post('/cancel', authenticate, controller.cancelSubscription);
router.post('/:planId', authenticate, controller.createSubscription);

module.exports = router;
