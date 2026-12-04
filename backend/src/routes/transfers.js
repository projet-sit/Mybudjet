const express = require('express');
const transferService = require('../services/transferService');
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

const requireTxId = (req) => {
  const id = req.params.txId;
  if (!id || !/^[0-9a-f-]{36}$/i.test(id)) {
    throw ApiError.validation('Identifiant de transfert invalide');
  }
  return id;
};

router.post('/:walletId/transfers', async (req, res, next) => {
  try {
    const data = await transferService.create(req.uid, requireWalletId(req), req.body || {});
    return success(res, data, 201);
  } catch (err) {
    return next(err);
  }
});

router.delete('/:walletId/transfers/:txId', async (req, res, next) => {
  try {
    requireWalletId(req);
    const data = await transferService.remove(req.uid, requireTxId(req));
    return success(res, data);
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
