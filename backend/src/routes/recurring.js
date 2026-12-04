const express = require('express');
const recurringService = require('../services/recurringService');
const { success } = require('../utils/response');
const ApiError = require('../utils/ApiError');
const { authenticate } = require('../middlewares/authenticate');

const router = express.Router();

router.use(authenticate);

const requireWalletId = (req) => {
  const id = req.params.walletId;
  if (!id || !/^[0-9a-f-]{36}$/i.test(id)) {
    throw ApiError.validation('Identifiant de portefeuille invalide');
  }
  return id;
};

const requireOperationId = (req) => {
  const id = req.params.operationId;
  if (!id || !/^[0-9a-f-]{36}$/i.test(id)) {
    throw ApiError.validation('Identifiant d’opération récurrente invalide');
  }
  return id;
};

// Liste des opérations récurrentes + échéances à venir.
router.get('/:walletId/recurring', async (req, res, next) => {
  try {
    const data = await recurringService.list(req.uid, requireWalletId(req));
    return success(res, data);
  } catch (err) {
    return next(err);
  }
});

router.post('/:walletId/recurring', async (req, res, next) => {
  try {
    const data = await recurringService.create(req.uid, requireWalletId(req), req.body || {});
    return success(res, data, 201);
  } catch (err) {
    return next(err);
  }
});

router.patch('/:walletId/recurring/:operationId', async (req, res, next) => {
  try {
    const data = await recurringService.update(
      req.uid,
      requireWalletId(req),
      requireOperationId(req),
      req.body || {}
    );
    return success(res, data);
  } catch (err) {
    return next(err);
  }
});

router.delete('/:walletId/recurring/:operationId', async (req, res, next) => {
  try {
    const data = await recurringService.remove(
      req.uid,
      requireWalletId(req),
      requireOperationId(req)
    );
    return success(res, data);
  } catch (err) {
    return next(err);
  }
});

// Exécution d'une échéance — UNIQUEMENT après confirmation de l'utilisateur.
router.post('/:walletId/recurring/:operationId/run', async (req, res, next) => {
  try {
    const data = await recurringService.run(
      req.uid,
      requireWalletId(req),
      requireOperationId(req),
      req.body || {}
    );
    return success(res, data, 201);
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
