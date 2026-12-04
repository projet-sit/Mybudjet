const express = require('express');
const controller = require('../controllers/enterpriseFinanceController');
const { authenticate } = require('../middlewares/authenticate');

// Financier de l'espace entreprise : comptes professionnels et transactions.
// Monté sur /api/v1/enterprise (avec les documents) — isolation stricte par
// profil d'entreprise résolue côté service.
const router = express.Router();
router.use(authenticate);

router.get('/accounts', controller.listAccounts);
router.post('/accounts', controller.createAccount);
router.patch('/accounts/:id', controller.updateAccount);
router.delete('/accounts/:id', controller.deleteAccount);

router.get('/transactions', controller.listTransactions);
router.post('/transactions', controller.createTransaction);
router.patch('/transactions/:id', controller.updateTransaction);
router.delete('/transactions/:id', controller.deleteTransaction);

router.get('/finance/summary', controller.summary);

module.exports = router;
