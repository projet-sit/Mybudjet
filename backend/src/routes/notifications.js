const express = require('express');
const { authenticate } = require('../middlewares/authenticate');
const notificationRepository = require('../repositories/notificationRepository');
const ApiError = require('../utils/ApiError');
const { success } = require('../utils/response');

const router = express.Router();
router.use(authenticate);

function notificationId(req) {
  const id = req.params.notificationId;
  if (!/^[0-9a-f-]{36}$/i.test(id || '')) {
    throw ApiError.validation('Identifiant de notification invalide');
  }
  return id;
}

router.get('/', async (req, res, next) => {
  try {
    return success(res, await notificationRepository.list(req.uid, {
      limit: req.query.limit,
      before: req.query.before,
    }));
  } catch (error) {
    return next(error);
  }
});

router.patch('/:notificationId/read', async (req, res, next) => {
  try {
    const notification = await notificationRepository.markRead(req.uid, notificationId(req));
    if (!notification) throw ApiError.notFound('Notification introuvable');
    return success(res, { notification });
  } catch (error) {
    return next(error);
  }
});

router.delete('/:notificationId', async (req, res, next) => {
  try {
    const deleted = await notificationRepository.remove(req.uid, notificationId(req));
    if (!deleted) throw ApiError.notFound('Notification introuvable');
    return success(res, { deleted: true });
  } catch (error) {
    return next(error);
  }
});

module.exports = router;
