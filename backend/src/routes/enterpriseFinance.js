const express = require('express');
const controller = require('../controllers/enterpriseFinanceController');
const { authenticate } = require('../middlewares/authenticate');
const { loadEnterpriseAccess, requirePermission, requireTransactionPermission } = require('../middlewares/enterpriseAccess');

const router = express.Router();
router.use(authenticate, loadEnterpriseAccess);

router.get('/accounts', requirePermission('viewFinances'), controller.listAccounts);
router.post('/accounts', requirePermission('performOperations'), controller.createAccount);
router.patch('/accounts/:id', requirePermission('performOperations'), controller.updateAccount);
router.delete('/accounts/:id', requirePermission('performOperations'), controller.deleteAccount);
router.get('/transactions', requirePermission('viewTransactions', 'viewFinances'), controller.listTransactions);
router.post('/transactions', requireTransactionPermission, controller.createTransaction);
router.patch('/transactions/:id', requirePermission('performOperations'), controller.updateTransaction);
router.delete('/transactions/:id', requirePermission('performOperations'), controller.deleteTransaction);
router.get('/finance/summary', requirePermission('viewFinances'), controller.summary);

module.exports = router;
