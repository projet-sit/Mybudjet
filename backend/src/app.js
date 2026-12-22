const express = require('express');
const path = require('node:path');
const helmet = require('helmet');
const compression = require('compression');
const cors = require('cors');
const rateLimit = require('express-rate-limit');
const morgan = require('morgan');
const env = require('./config/env');
const { resolveLanguage, translateMessage } = require('./utils/localizedMessages');
const healthRoutes = require('./routes/health');
const authRoutes = require('./routes/auth');
const walletRoutes = require('./routes/wallets');
const transactionRoutes = require('./routes/transactions');
const statsRoutes = require('./routes/stats');
const budgetRoutes = require('./routes/budgets');
const periodRoutes = require('./routes/periods');
const goalRoutes = require('./routes/goals');
const transferRoutes = require('./routes/transfers');
const recurringRoutes = require('./routes/recurring');
const enterpriseDocumentRoutes = require('./routes/enterpriseDocuments');
const enterpriseFinanceRoutes = require('./routes/enterpriseFinance');
const enterpriseCollaboratorRoutes = require('./routes/enterpriseCollaborators');
const subscriptionRoutes = require('./routes/subscription');
const saspayRoutes = require('./routes/saspay');
const spaceRoutes = require('./routes/spaces');
const categoryRoutes = require('./routes/categories');
const meRoutes = require('./routes/me');
const notificationRoutes = require('./routes/notifications');
const cielRoutes = require('./routes/cielRoutes');
const { notFoundHandler, errorHandler } = require('./middlewares/errorHandler');
const { readAdminConfig } = require('./admin/config');
const subscriptionAdmin = require('./admin/subscriptionAdmin');
const { isAdminApiPath, applyAdminHttpPolicy } = require('./admin/http-policy');
const adminAuthRoutes = require('./admin/authRoutes');
const adminPlatformRoutes = require('./admin/platformRoutes');
const securityRoutes = require('./admin/securityRoutes');
const securityTelegramRoutes = require('./admin/securityTelegramBot').createSecurityTelegramRouter();
const { securityMonitor, recordAuthFailure } = require('./middlewares/securityMonitor');

const app = express();

app.set('trust proxy', 1);
app.use(helmet());
// Compresse les réponses JSON suffisamment volumineuses, sans intercepter
// les fichiers, téléchargements ou flux éventuels.
app.use(
  compression({
    threshold: 1024,
    filter: (req, res) => {
      const contentType = res.getHeader('Content-Type');
      return typeof contentType === 'string' && /application\/(?:[\w.+-]*\+)?json\b/i.test(contentType);
    },
  })
);
app.use(express.json({
  limit: '256kb',
  // Conserve les octets exacts du webhook SasPay : la signature HMAC est
  // calculée sur le corps brut, jamais sur une re-sérialisation JSON.
  verify: (req, _res, buf) => {
    const pathname = String(req.originalUrl || '').split('?')[0];
    if (pathname === '/api/v1/saspay/webhook') {
      req.rawBody = Buffer.from(buf);
    }
  },
}));
app.use(express.urlencoded({ extended: false }));

const corsOrigin = env.corsOrigin === '*' ? true : env.corsOrigin.split(',');
const publicCors = cors({ origin: corsOrigin });
const adminCorsConfig = readAdminConfig();
const adminCors = cors({
  origin: adminCorsConfig.allowedOrigin || false,
  credentials: true,
  methods: ['GET', 'POST', 'PATCH', 'DELETE', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization', 'X-Admin-CSRF', 'X-Admin-TOTP'],
  maxAge: 600,
});
app.use((req, res, next) => {
  if (!isAdminApiPath(req.path)) return publicCors(req, res, next);
  return adminCors(req, res, (error) => {
    if (error) return next(error);
    return next();
  });
});
if (env.nodeEnv !== 'test') {
  app.use(morgan((tokens, req, res) => [
    tokens.method(req, res), String(req.path || '/').split('?')[0], tokens.status(req, res),
    `${tokens['response-time'](req, res)} ms`,
  ].join(' ')));
}

const { requestLogger } = require('./middlewares/requestLogger');
app.use(requestLogger);

// Surveillance de sécurité : détection d’attaques en temps réel (force brute,
// injections, volume anormal, accès admin non autorisé).
app.use(securityMonitor);

app.use(
  rateLimit({
    windowMs: env.rateLimit.windowMs,
    max: env.rateLimit.max,
    standardHeaders: true,
    legacyHeaders: false,
    message: (req) => ({
      success: false,
      error: {
        code: 'RATE_LIMITED',
        message: translateMessage('Trop de requêtes, réessaie plus tard', resolveLanguage(req)),
      },
    }),
  })
);
app.use(applyAdminHttpPolicy);

// Endpoints Ciel Phase 5 (Directs & API v1)
app.use('/', cielRoutes);
app.use('/api/v1', cielRoutes);

app.use('/api/v1/health', healthRoutes);
app.use('/api/v1/client-errors', require('./routes/clientErrors'));

// Détection des échecs d'authentification (force brute, comptes inconnus)
app.use('/api/v1/auth', recordAuthFailure, authRoutes);
app.use('/api/v1/me', meRoutes);
app.use('/api/v1/notifications', notificationRoutes);
app.use('/api/v1/categories', categoryRoutes);
app.use('/api/v1/wallets', walletRoutes);
app.use('/api/v1/wallets', transactionRoutes);
app.use('/api/v1/wallets', statsRoutes);
app.use('/api/v1/wallets', budgetRoutes);
app.use('/api/v1/wallets', periodRoutes);
app.use('/api/v1/wallets', goalRoutes);
app.use('/api/v1/wallets', transferRoutes);
app.use('/api/v1/wallets', recurringRoutes);
app.use('/api/v1/enterprise', enterpriseDocumentRoutes);
app.use('/api/v1/enterprise', enterpriseFinanceRoutes);
app.use('/api/v1/enterprise', enterpriseCollaboratorRoutes);
app.use('/api/v1/spaces', spaceRoutes);
app.use('/api/v1/subscription', subscriptionRoutes);
app.use('/api/v1/saspay', saspayRoutes);
app.use('/admin/api/v1/auth', adminAuthRoutes);
app.use('/admin/api/v1', adminPlatformRoutes);
app.use('/admin/api/v1', subscriptionAdmin);
app.use('/admin/api/v1', securityRoutes);
app.use('/admin/telegram', securityTelegramRoutes);

// The admin console is served by the API origin so its strict SameSite cookies
// and CSRF double-submit flow work without cross-site cookies.
const adminWebBuild = path.join(__dirname, 'admin-ui');
app.use('/admin', (req, res, next) => {
  if (req.path.startsWith('/api/') || !['GET', 'HEAD'].includes(req.method)) return next();
  if (req.path === '/' || req.path === '/index.html' || !path.extname(req.path)) {
    res.set('Cache-Control', 'no-store');
  }
  express.static(adminWebBuild, { index: 'index.html' })(req, res, (error) => {
    if (error) return next(error);
    if (path.extname(req.path)) return next();
    return res.sendFile(path.join(adminWebBuild, 'index.html'), (sendError) => {
      if (sendError && !res.headersSent) next(sendError);
    });
  });
});

app.use(notFoundHandler);
app.use(errorHandler);

module.exports = app;
