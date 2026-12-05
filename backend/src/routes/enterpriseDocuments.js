const express = require('express');
const controller = require('../controllers/enterpriseDocumentController');
const { authenticate } = require('../middlewares/authenticate');
const { loadEnterpriseAccess, loadEnterpriseAccessOrSetupOwner, requireOwner, requirePermission } = require('../middlewares/enterpriseAccess');

const router = express.Router();
router.use(authenticate);

router.get('/profile', loadEnterpriseAccessOrSetupOwner, requirePermission('viewFinances', 'viewTransactions', 'createInvoice'), controller.getProfile);
router.put('/profile', requireOwner({ allowMissingProfile: true }), controller.saveProfile);
router.use('/documents', loadEnterpriseAccess);
router.get('/documents', requirePermission('viewFinances', 'viewTransactions', 'createInvoice'), controller.list);
router.post('/documents', requirePermission('createInvoice'), controller.create);
router.get('/documents/:id', requirePermission('viewFinances', 'viewTransactions', 'createInvoice'), controller.get);
router.patch('/documents/:id', requirePermission('createInvoice'), controller.updateDraft);
router.post('/documents/:id/send', requirePermission('createInvoice'), controller.send);
router.post('/documents/:id/payments', requirePermission('performOperations'), controller.payment);
router.post('/documents/:id/cancel', requirePermission('createInvoice'), controller.cancel);

module.exports = router;
