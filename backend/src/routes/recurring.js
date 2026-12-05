const express = require('express');
const recurringService = require('../services/recurringService');
const { authenticate } = require('../middlewares/authenticate');
const { success } = require('../utils/response');
const ApiError = require('../utils/ApiError');

const router = express.Router();
router.use(authenticate);

function requireId(value, label) {
  if (!/^[0-9a-f-]{36}$/i.test(String(value ?? ''))) {
    throw ApiError.validation(`Identifiant ${label} invalide`);
  }
  return value;
}

router.get('/:walletId/recurring', async (req, res, next) => {
  try {
    const data = await recurringService.list(req.uid, requireId(req.params.walletId, 'portefeuille'));
    return success(res, data);
  } catch (error) {
    return next(error);
  }
});

router.post('/:walletId/recurring', async (req, res, next) => {
  try {
    const data = await recurringService.create(
      req.uid,
      requireId(req.params.walletId, 'portefeuille'),
      req.body || {},
    );
    return success(res, data, 201);
  } catch (error) {
    return next(error);
  }
});

router.delete('/:walletId/recurring/:operationId', async (req, res, next) => {
  try {
    const data = await recurringService.remove(
      req.uid,
      requireId(req.params.walletId, 'portefeuille'),
      requireId(req.params.operationId, 'opération'),
    );
    return success(res, data);
  } catch (error) {
    return next(error);
  }
});

router.post('/:walletId/recurring/:operationId/run', async (req, res, next) => {
  try {
    const data = await recurringService.run(
      req.uid,
      requireId(req.params.walletId, 'portefeuille'),
      requireId(req.params.operationId, 'opération'),
      req.body || {},
    );
    return success(res, data);
  } catch (error) {
    return next(error);
  }
});

module.exports = router;
