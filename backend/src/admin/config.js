const { isIP } = require('node:net');

function decodeEncryptionKey(value) {
  if (!value) return null;
  const key = /^[a-f0-9]{64}$/i.test(value)
    ? Buffer.from(value, 'hex')
    : Buffer.from(value, 'base64');
  return key.length === 32 ? key : null;
}

function normalizeOrigin(value) {
  if (!value || value === '*') return null;
  try {
    const parsed = new URL(value);
    if (!['http:', 'https:'].includes(parsed.protocol)) return null;
    if (parsed.username || parsed.password || parsed.pathname !== '/' || parsed.search || parsed.hash) return null;
    return parsed.origin;
  } catch (_) {
    return null;
  }
}

function readAdminConfig(source = process.env) {
  const jwtSecret = source.ADMIN_JWT_SECRET || '';
  const refreshSecret = source.ADMIN_REFRESH_SECRET || '';
  const encryptionKey = decodeEncryptionKey(source.ADMIN_TOTP_ENCRYPTION_KEY || '');
  const allowedOrigin = normalizeOrigin(source.ADMIN_ALLOWED_ORIGIN || '');
  const originSecure = source.NODE_ENV !== 'production' || Boolean(allowedOrigin && allowedOrigin.startsWith('https://'));
  const telegramConfigured = source.NODE_ENV !== 'production' || Boolean(source.TELEGRAM_BOT_TOKEN && source.TELEGRAM_ADMIN_CHAT_ID);
  const rawBootstrap = source.ADMIN_BOOTSTRAP_SECRET || '';
  const bootstrapSecret = Buffer.byteLength(rawBootstrap) >= 32 ? rawBootstrap : null;
  const rawAllowlist = (source.ADMIN_IP_ALLOWLIST || '').split(',').map((item) => item.trim()).filter(Boolean);
  const allowlistValid = rawAllowlist.every((item) => isIP(item) !== 0);
  const ipAllowlist = allowlistValid ? rawAllowlist : ['__invalid_allowlist__'];
  const secretsValid =
    Buffer.byteLength(jwtSecret) >= 32 &&
    Buffer.byteLength(refreshSecret) >= 32 &&
    jwtSecret !== refreshSecret &&
    encryptionKey !== null;

  return {
    enabled: secretsValid && allowedOrigin !== null && originSecure && allowlistValid && telegramConfigured,
    jwtSecret: secretsValid ? jwtSecret : null,
    refreshSecret: secretsValid ? refreshSecret : null,
    encryptionKey,
    allowedOrigin,
    ipAllowlist,
    secureCookies: source.NODE_ENV === 'production',
    telegramBotToken: source.TELEGRAM_BOT_TOKEN || null,
    telegramAdminChatId: source.TELEGRAM_ADMIN_CHAT_ID || null,
    bootstrapSecret,
    issuer: 'mybudget-admin',
    accessTtlSeconds: 15 * 60,
    refreshTtlSeconds: 8 * 60 * 60,
    idleTtlSeconds: 15 * 60,
  };
}

function readSecurityConfig(source = process.env) {
  const chatIds = (source.SECURITY_TELEGRAM_ADMIN_CHAT_IDS || '')
    .split(',').map((item) => item.trim()).filter((item) => /^-?\d{1,20}$/.test(item));
  return {
    telegramBotToken: source.SECURITY_TELEGRAM_BOT_TOKEN || null,
    telegramAdminChatIds: chatIds,
    telegramWebhookSecret: source.SECURITY_TELEGRAM_WEBHOOK_SECRET || null,
  };
}

module.exports = { readAdminConfig, readSecurityConfig, decodeEncryptionKey, normalizeOrigin };
