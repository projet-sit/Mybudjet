const crypto = require('node:crypto');
const argon2 = require('argon2');

const COMMON_PASSWORDS = new Set([
  'password1234', 'password123456', '123456789012', '1234567890',
  'qwerty123456', 'azerty123456', 'motdepasse123', 'iloveyou1234',
  'admin12345678', 'welcome123456',
  'bonjour2024!', 'bonjour2025!', 'bonjour2026!', 'soleil123456',
  'benin2024!', 'benin2025!', 'benin2026!', 'mybudget2026',
  'monbudget2026', 'football2026', 'letmein123456', 'adminadmin123',
  'password2026!', 'passw0rd2026!', 'motdepasse2026', '123456789012345',
]);

function validateStrongPassword(password) {
  if (typeof password !== 'string' || password.length < 12) {
    return 'Le mot de passe doit contenir au moins 12 caractères.';
  }
  if (password.length > 128) return 'Le mot de passe ne peut pas dépasser 128 caractères.';
  const normalized = password.trim().toLowerCase();
  const deLeeted = normalized.replace(/[013457@$!]/g, (character) => ({ '0': 'o', '1': 'i', '3': 'e', '4': 'a', '5': 's', '7': 't', '@': 'a', '$': 's', '!': 'i' })[character] || character);
  if (
    COMMON_PASSWORDS.has(normalized) || COMMON_PASSWORDS.has(deLeeted) ||
    ['password', 'motdepasse', 'qwerty', 'azerty', 'letmein', 'welcome', 'bonjour', 'soleil', 'benin', 'mybudget', 'monbudget', 'iloveyou', 'football', 'adminadmin'].some((part) => deLeeted.includes(part)) ||
    ['12345678', '23456789', '34567890', '87654321', '98765432', 'qwerty', 'azerty', 'asdfgh', 'zxcvbn'].some((part) => deLeeted.includes(part)) ||
    /^(.)\1+$/.test(normalized) ||
    /^(0123456789|1234567890|9876543210|abcdefghijklmnopqrstuvwxyz)$/.test(normalized)
  ) {
    return 'Choisis un mot de passe moins courant.';
  }
  return null;
}

async function hashPassword(password) {
  return argon2.hash(password, {
    type: argon2.argon2id,
    memoryCost: 65536,
    timeCost: 3,
    parallelism: 1,
  });
}

async function verifyPassword(hash, password) {
  try {
    return await argon2.verify(hash, password, { type: argon2.argon2id });
  } catch (_) {
    return false;
  }
}

function hmacHex(secret, value) {
  return crypto.createHmac('sha256', secret).update(value).digest('hex');
}

function safeEqualHex(a, b) {
  if (!/^[a-f0-9]+$/i.test(a || '') || !/^[a-f0-9]+$/i.test(b || '')) return false;
  const left = Buffer.from(a, 'hex');
  const right = Buffer.from(b, 'hex');
  return left.length === right.length && crypto.timingSafeEqual(left, right);
}

function isNewAdminLogin(admin, ipAddress, userAgent) {
  return !admin?.last_login_at || admin.last_login_ip !== ipAddress || admin.last_login_user_agent !== userAgent;
}

module.exports = {
  validateStrongPassword,
  hashPassword,
  verifyPassword,
  hmacHex,
  safeEqualHex,
  isNewAdminLogin,
};
