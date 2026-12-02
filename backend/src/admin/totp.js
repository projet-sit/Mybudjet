const crypto = require('node:crypto');

const BASE32_ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

function base32Encode(input) {
  const bytes = Buffer.isBuffer(input) ? input : Buffer.from(input);
  let bits = 0;
  let value = 0;
  let output = '';
  for (const byte of bytes) {
    value = (value << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      output += BASE32_ALPHABET[(value >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }
  if (bits > 0) output += BASE32_ALPHABET[(value << (5 - bits)) & 31];
  return output;
}

function base32Decode(input) {
  const normalized = String(input).toUpperCase().replace(/=+$/g, '').replace(/\s+/g, '');
  let bits = 0;
  let value = 0;
  const output = [];
  for (const char of normalized) {
    const index = BASE32_ALPHABET.indexOf(char);
    if (index < 0) throw new Error('Invalid base32 secret');
    value = (value << 5) | index;
    bits += 5;
    if (bits >= 8) {
      output.push((value >>> (bits - 8)) & 255);
      bits -= 8;
    }
  }
  return Buffer.from(output);
}

function generateSecret() {
  return base32Encode(crypto.randomBytes(20));
}

function totpAt(secret, timeMs = Date.now(), stepSeconds = 30, digits = 6) {
  const counter = Math.floor(timeMs / 1000 / stepSeconds);
  const counterBytes = Buffer.alloc(8);
  counterBytes.writeBigUInt64BE(BigInt(counter));
  const digest = crypto.createHmac('sha1', base32Decode(secret)).update(counterBytes).digest();
  const offset = digest[digest.length - 1] & 0x0f;
  const binary = ((digest[offset] & 0x7f) << 24) |
    ((digest[offset + 1] & 0xff) << 16) |
    ((digest[offset + 2] & 0xff) << 8) |
    (digest[offset + 3] & 0xff);
  return String(binary % (10 ** digits)).padStart(digits, '0');
}

function matchTotpCounter(secret, token, timeMs = Date.now(), window = 1, lastCounter = null) {
  if (typeof token !== 'string' || !/^\d{6}$/.test(token)) return null;
  const last = lastCounter == null ? -1 : Number(lastCounter);
  const current = Math.floor(timeMs / 1000 / 30);
  let matched = null;
  for (let offset = -window; offset <= window; offset += 1) {
    const counter = current + offset;
    if (counter <= last) continue;
    const expected = totpAt(secret, counter * 30_000);
    if (crypto.timingSafeEqual(Buffer.from(expected), Buffer.from(token)) && (matched === null || counter > matched)) {
      matched = counter;
    }
  }
  return matched;
}

function verifyTotp(secret, token, timeMs = Date.now(), window = 1) {
  return matchTotpCounter(secret, token, timeMs, window) !== null;
}

function encryptSecret(secret, key) {
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  const ciphertext = Buffer.concat([cipher.update(secret, 'utf8'), cipher.final()]);
  return [iv, cipher.getAuthTag(), ciphertext].map((part) => part.toString('base64url')).join('.');
}

function decryptSecret(value, key) {
  const [ivPart, tagPart, cipherPart] = String(value || '').split('.');
  if (!ivPart || !tagPart || !cipherPart) throw new Error('Invalid encrypted TOTP secret');
  const decipher = crypto.createDecipheriv('aes-256-gcm', key, Buffer.from(ivPart, 'base64url'));
  decipher.setAuthTag(Buffer.from(tagPart, 'base64url'));
  return Buffer.concat([
    decipher.update(Buffer.from(cipherPart, 'base64url')),
    decipher.final(),
  ]).toString('utf8');
}

function generateBackupCodes(count = 10) {
  return Array.from({ length: count }, () => {
    const raw = crypto.randomBytes(6).toString('hex').toUpperCase();
    return raw.slice(0, 4) + '-' + raw.slice(4, 8) + '-' + raw.slice(8);
  });
}

function otpauthUrl(email, secret) {
  const label = encodeURIComponent('MyBudget Admin:' + email);
  const issuer = encodeURIComponent('MyBudget Admin');
  return 'otpauth://totp/' + label + '?secret=' + secret + '&issuer=' + issuer +
    '&algorithm=SHA1&digits=6&period=30';
}

module.exports = {
  base32Encode,
  base32Decode,
  generateSecret,
  totpAt,
  matchTotpCounter,
  verifyTotp,
  encryptSecret,
  decryptSecret,
  generateBackupCodes,
  otpauthUrl,
};
