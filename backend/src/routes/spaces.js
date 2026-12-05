const express = require('express');
const spaceService = require('../services/spaceService');
const { authenticate } = require('../middlewares/authenticate');
const { success } = require('../utils/response');
const ApiError = require('../utils/ApiError');

const router = express.Router();
router.use(authenticate);

router.get('/', async (req, res, next) => {
  try {
    return success(res, await spaceService.list(req.uid));
  } catch (error) {
    return next(error);
  }
});

router.post('/select', async (req, res, next) => {
  try {
    const space = String(req.body?.space ?? '');
    if (!space) throw ApiError.validation('Espace requis');
    return success(res, await spaceService.select(req.uid, space));
  } catch (error) {
    return next(error);
  }
});

module.exports = router;
