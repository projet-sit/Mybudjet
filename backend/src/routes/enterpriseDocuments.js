const express = require('express');
const controller = require('../controllers/enterpriseDocumentController');
const { authenticate } = require('../middlewares/authenticate');

const router = express.Router();
router.use(authenticate);

router.get('/profile', controller.getProfile);
router.put('/profile', controller.saveProfile);
router.get('/documents', controller.list);
router.post('/documents', controller.create);
router.get('/documents/:id', controller.get);
router.patch('/documents/:id', controller.updateDraft);
router.post('/documents/:id/send', controller.send);
router.post('/documents/:id/payments', controller.payment);
router.post('/documents/:id/cancel', controller.cancel);

module.exports = router;
