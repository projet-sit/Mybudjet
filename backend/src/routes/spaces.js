const express = require('express');
const spaceService = require('../services/spaceService');
const { success } = require('../utils/response');
const ApiError = require('../utils/ApiError');
const { authenticate } = require('../middlewares/authenticate');

// Espaces de l'utilisateur (personnel / entreprise) et dernier espace utilisé.
const router = express.Router();

router.use(authenticate);

router.get('/', async (req, res, next) => {
  try {
    const data = await spaceService.list(req.uid);
    return success(res, data);
  } catch (err) {
    return next(err);
  }
});

router.post('/select', async (req, res, next) => {
  try {
    const space = req.body?.space;
    if (typeof space !== 'string') {
      throw ApiError.validation('Espace requis', { field: 'space' });
    }
    const data = await spaceService.select(req.uid, space);
    return success(res, data);
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
