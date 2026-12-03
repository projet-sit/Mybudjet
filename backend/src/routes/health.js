const express = require('express');
const { ping } = require('../config/db');
const env = require('../config/env');

const router = express.Router();

router.get('/', async (_req, res, next) => {
  try {
    let database = 'connecté';
    try {
      const ok = await ping();
      if (!ok) database = 'indisponible';
    } catch (_) {
      // Never expose database driver errors on a public endpoint.
      database = 'indisponible';
    }
    return res.status(database === 'connecté' ? 200 : 503).json({
      success: database === 'connecté',
      data: {
        service: 'MYBUDGET API',
        version: '1.1.0',
        status: 'ok',
        nodeEnv: env.nodeEnv,
        database,
        time: new Date().toISOString(),
      },
    });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
