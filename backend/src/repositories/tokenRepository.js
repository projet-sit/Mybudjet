const { query } = require('../config/db');

async function saveRefreshToken({ userId, tokenHash, expiresAt }) {
  await query(
    'INSERT INTO refresh_tokens (user_id, token_hash, expires_at) VALUES ($1, $2, $3)',
    [userId, tokenHash, expiresAt]
  );
  return true;
}

async function findRefreshToken(tokenHash) {
  const { rows } = await query(
    'SELECT * FROM refresh_tokens WHERE token_hash = $1 LIMIT 1',
    [tokenHash]
  );
  return rows[0] || null;
}

async function revokeRefreshToken(tokenHash) {
  await query(
    'UPDATE refresh_tokens SET revoked_at = now() WHERE token_hash = $1 AND revoked_at IS NULL',
    [tokenHash]
  );
  return true;
}

async function revokeAllRefreshTokens(userId) {
  await query(
    'UPDATE refresh_tokens SET revoked_at = now() WHERE user_id = $1 AND revoked_at IS NULL',
    [userId]
  );
  return true;
}

async function saveResetToken({ userId, tokenHash, expiresAt }) {
  await query(
    'UPDATE password_reset_tokens SET used_at = COALESCE(used_at, now()) WHERE user_id = $1 AND used_at IS NULL',
    [userId]
  );
  await query(
    'INSERT INTO password_reset_tokens (user_id, token_hash, expires_at, attempts) VALUES ($1, $2, $3, 0)',
    [userId, tokenHash, expiresAt]
  );
  return true;
}

async function findResetToken(tokenHash, userId) {
  const { rows } = await query(
    'SELECT * FROM password_reset_tokens WHERE token_hash = $1 AND user_id = $2 LIMIT 1',
    [tokenHash, userId]
  );
  return rows[0] || null;
}

async function incrementResetAttempts(userId) {
  await query(
    `UPDATE password_reset_tokens SET attempts = attempts + 1
     WHERE id = (SELECT id FROM password_reset_tokens
       WHERE user_id = $1 AND used_at IS NULL AND expires_at > now() AND attempts < 5
       ORDER BY created_at DESC LIMIT 1)
       AND attempts < 5`,
    [userId]
  );
  return true;
}

async function markResetTokenUsed(tokenHash) {
  await query(
    'UPDATE password_reset_tokens SET used_at = now() WHERE token_hash = $1 AND used_at IS NULL',
    [tokenHash]
  );
  return true;
}

module.exports = {
  saveRefreshToken,
  findRefreshToken,
  revokeRefreshToken,
  revokeAllRefreshTokens,
  saveResetToken,
  findResetToken,
  incrementResetAttempts,
  markResetTokenUsed,
};
