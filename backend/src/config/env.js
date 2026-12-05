require('dotenv').config();
const crypto = require('crypto');

const required = (name) => process.env[name] || null;
const boundedInteger = (value, fallback, min, max) => {
  const parsed = Number.parseInt(value || '', 10);
  return Number.isInteger(parsed) && parsed >= min && parsed <= max ? parsed : fallback;
};

const databaseUrl = process.env.DATABASE_URL || null;
// SSL requis par les Postgres managés (Neon, Render…). Activé si DATABASE_URL
// contient sslmode=require ou si DB_SSL=true. Désactivé pour le Docker local.
const dbSsl =
  /sslmode=require/i.test(databaseUrl || '') || process.env.DB_SSL === 'true';

const env = {
  port: parseInt(process.env.PORT || '3000', 10),
  nodeEnv: process.env.NODE_ENV || 'development',
  corsOrigin: process.env.CORS_ORIGIN || '*',
  database: {
    connectionString: databaseUrl,
    ssl: dbSsl ? { rejectUnauthorized: false } : false,
    host: process.env.DB_HOST || 'localhost',
    port: parseInt(process.env.DB_PORT || '5432', 10),
    database: process.env.DB_NAME || 'mybudget',
    user: process.env.DB_USER || 'mybudget',
    password: process.env.DB_PASSWORD || 'mybudget_dev_password',
    poolMax: boundedInteger(process.env.DB_POOL_MAX, 10, 1, 50),
    idleTimeoutMillis: boundedInteger(process.env.DB_IDLE_TIMEOUT_MS, 30000, 1000, 300000),
    connectionTimeoutMillis: boundedInteger(process.env.DB_CONNECTION_TIMEOUT_MS, 5000, 250, 60000),
    slowQueryMs: boundedInteger(process.env.DB_SLOW_QUERY_MS, 100, 1, 60000),
  },
  jwt: {
    secret: process.env.JWT_SECRET || null,
    accessExpiresIn: process.env.JWT_ACCESS_EXPIRES_IN || '1h',
    refreshExpiresIn: process.env.JWT_REFRESH_EXPIRES_IN || '30d',
  },
  // Un token de réinitialisation ne doit jamais être exposé sur un environnement
  // partagé. Cette option existe uniquement pour faciliter les essais locaux.
  exposeDevResetToken:
    process.env.NODE_ENV === 'development' && process.env.EXPOSE_DEV_RESET_TOKEN === 'true',
  smtp: {
    host: process.env.SMTP_HOST || null,
    port: parseInt(process.env.SMTP_PORT || '587', 10),
    secure: process.env.SMTP_SECURE === 'true',
    user: process.env.SMTP_USER || null,
    password: process.env.SMTP_PASSWORD || null,
    from: process.env.SMTP_FROM || process.env.SMTP_USER || null,
  },
  resend: {
    apiKey: process.env.RESEND_API_KEY || null,
    from: process.env.RESEND_FROM || null,
  },
  brevo: {
    apiKey: process.env.BREVO_API_KEY || null,
    fromEmail: process.env.BREVO_FROM_EMAIL || null,
    fromName: process.env.BREVO_FROM_NAME || 'MyBudget',
  },
  rateLimit: {
    windowMs: parseInt(process.env.RATE_LIMIT_WINDOW_MS || '60000', 10),
    max: parseInt(process.env.RATE_LIMIT_MAX || '120', 10),
  },
  saspay: {
    // 'live' en production, 'sandbox' sinon. Une clé sk_live_* impose le live.
    environment: process.env.SASPAY_ENV || (process.env.NODE_ENV === 'production' ? 'live' : 'sandbox'),
    baseUrl:
      process.env.SASPAY_BASE_URL ||
      (process.env.SASPAY_ENV === 'sandbox' || process.env.NODE_ENV !== 'production'
        ? 'https://sandbox-api.saspay.me/api/v1'
        : 'https://api.saspay.me/api/v1'),
    apiKey: process.env.SASPAY_API_KEY || null,
    webhookSecret: process.env.SASPAY_WEBHOOK_SECRET || null,
    currency: process.env.SASPAY_CURRENCY || 'XOF',
    // URL de retour après un paiement réussi (page web ou deep link mobile).
    returnUrl: process.env.SASPAY_RETURN_URL || null,
    // URL publique du backend, utilisée pour construire les retours par défaut.
    publicBaseUrl: process.env.PUBLIC_BASE_URL || process.env.APP_PUBLIC_URL || null,
    timeoutMs: boundedInteger(process.env.SASPAY_TIMEOUT_MS, 15000, 1000, 60000),
  },
};

if (!env.jwt.secret) {
  if (env.nodeEnv === 'production') {
    throw new Error('JWT_SECRET manquant : renseigne-le dans backend/.env');
  }
  env.jwt.secret = crypto.randomBytes(32).toString('hex');
  console.warn('[env] JWT_SECRET non défini : secret éphémère généré pour le développement.');
}

module.exports = env;
