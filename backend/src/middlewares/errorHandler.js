const env = require('../config/env');
const logger = require('../utils/logger');
const { resolveLanguage, translateMessage } = require('../utils/localizedMessages');
const { sendErrorAlert } = require('../admin/telegramAlerts');

function notFoundHandler(req, res) {
  const language = resolveLanguage(req);
  return res.status(404).json({
    success: false,
    error: {
      code: 'NOT_FOUND',
      message: translateMessage(`Route introuvable : ${req.method} ${req.originalUrl}`, language),
    },
  });
}

function errorHandler(err, req, res, _next) {
  const statusCode = err.statusCode || 500;
  const code = err.code || (statusCode === 500 ? 'INTERNAL_ERROR' : 'ERROR');
  const language = resolveLanguage(req);

  if (statusCode >= 500) {
    logger.error('request_error', {
      requestId: req.requestId,
      method: req.method,
      path: req.originalUrl,
      status: statusCode,
      code,
      err: (err && err.stack) || String(err),
    });
    void sendErrorAlert({
      type: code,
      message: err.message || 'Erreur interne du serveur',
      ip: String(req.ip || '').replace(/^::ffff:/, ''),
      location: '—',
      date: new Date().toISOString(),
    }).catch(() => {});
    if (err.code === 'auth/id-token-expired') {
      return res.status(401).json({
        success: false,
        error: {
          code: 'UNAUTHORIZED',
          message: translateMessage('Session expirée, reconnecte-toi', language),
        },
      });
    }
  }

  const message = translateMessage(
    statusCode >= 500 && env.nodeEnv === 'production'
      ? 'Erreur interne du serveur'
      : err.message || 'Erreur interne du serveur',
    language,
  );

  return res.status(statusCode).json({
    success: false,
    error: {
      code,
      message,
      ...(err.details ? { details: err.details } : {}),
    },
  });
}

module.exports = { notFoundHandler, errorHandler };
