const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const jwt = require('jsonwebtoken');
const env = require('../config/env');
const ApiError = require('../utils/ApiError');
const { validatePassword } = require('../utils/passwordPolicy');
const userRepository = require('../repositories/userRepository');
const tokenRepository = require('../repositories/tokenRepository');
const { query, withTransaction } = require('../config/db');
const emailDeliveryService = require('./emailDeliveryService');

const BCRYPT_ROUNDS = 10;
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const REGISTRATION_OTP_TTL_MINUTES = 10;
const REGISTRATION_OTP_MAX_ATTEMPTS = 5;
const REGISTRATION_OTP_MAX_RESENDS = 2;

function signAccessToken(payload) {
  return jwt.sign(payload, env.jwt.secret, { expiresIn: env.jwt.accessExpiresIn });
}

function verifyAccessToken(token) {
  return jwt.verify(token, env.jwt.secret);
}

function hashToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}

function generateRefreshToken() {
  return crypto.randomBytes(48).toString('hex');
}

function clean(name) {
  return String(name || '').trim().replace(/\s+/g, ' ');
}

async function register({ displayName, email, password }) {
  const name = clean(displayName);
  const mail = String(email || '').trim().toLowerCase();
  const pass = String(password || '');

  if (name.length < 2 || name.length > 100) {
    throw ApiError.validation('Le nom complet doit contenir entre 2 et 100 caractères', { field: 'displayName' });
  }
  if (!EMAIL_RE.test(mail)) {
    throw ApiError.validation('Adresse e-mail invalide', { field: 'email' });
  }
  if (pass.length < 6) {
    throw ApiError.validation('Le mot de passe doit contenir au moins 6 caractères', { field: 'password' });
  }

  const existing = await userRepository.findByEmail(mail);
  if (existing) {
    throw ApiError.conflict('EMAIL_ALREADY_IN_USE', 'Un compte existe déjà avec cet e-mail', { field: 'email' });
  }

  const passwordHash = await bcrypt.hash(pass, BCRYPT_ROUNDS);
  const user = await userRepository.create({ displayName: name, email: mail, passwordHash });
  const tokens = await issueTokens(user.id);
  return { user, tokens };
}

function registrationValues({ displayName, email, password, acceptedTerms }) {
  const name = clean(displayName);
  const mail = String(email || '').trim().toLowerCase();
  const pass = String(password || '');
  if (name.length < 2 || name.length > 100) {
    throw ApiError.validation('Le nom complet doit contenir entre 2 et 100 caractères', { field: 'displayName' });
  }
  if (!EMAIL_RE.test(mail)) {
    throw ApiError.validation('Une adresse e-mail valide est requise pour vérifier le compte', { field: 'email' });
  }
  validatePassword(pass);
  if (acceptedTerms !== true) {
    throw ApiError.validation('Tu dois accepter les conditions et la politique de confidentialité', { field: 'acceptedTerms' });
  }
  return { name, mail, pass };
}

function registrationCodeHash(challengeId, code) {
  return crypto.createHmac('sha256', env.jwt.secret)
    .update(`registration-otp:${challengeId}:${code}`)
    .digest('hex');
}

function maskEmail(email) {
  const [local, domain] = email.split('@');
  return `${local.slice(0, 1)}${'*'.repeat(Math.max(2, Math.min(local.length - 1, 6)))}@${domain}`;
}

async function deliverRegistrationCode({ challengeId, name, email, code, expiresAt }) {
  await emailDeliveryService.sendRegistrationCode({
    email,
    name,
    code,
    expiresMinutes: REGISTRATION_OTP_TTL_MINUTES,
  });
  return {
    challengeId,
    channel: 'email',
    destination: maskEmail(email),
    expiresAt: expiresAt.toISOString(),
    expiresInSeconds: REGISTRATION_OTP_TTL_MINUTES * 60,
  };
}

async function requestRegistrationCode(input) {
  const { name, mail, pass } = registrationValues(input);
  await query(
    `DELETE FROM registration_otp_challenges
     WHERE expires_at < now() - interval '24 hours'
        OR consumed_at < now() - interval '24 hours'`,
  );
  const existingEmail = await userRepository.findByEmail(mail);
  if (existingEmail && existingEmail.email_verified !== false) {
    throw ApiError.conflict('EMAIL_ALREADY_IN_USE', 'Un compte existe déjà avec cet e-mail', { field: 'email' });
  }
  if (existingEmail && !(await bcrypt.compare(pass, existingEmail.password_hash))) {
    throw ApiError.conflict('EMAIL_ALREADY_IN_USE', 'Un compte existe déjà avec cet e-mail', { field: 'email' });
  }

  const rate = await query(
    `SELECT COUNT(*)::int AS count FROM registration_otp_challenges
     WHERE email = $1 AND created_at > now() - interval '1 hour'`,
    [mail],
  );
  if (rate.rows[0].count >= 3) {
    throw new ApiError(429, 'OTP_RATE_LIMITED', 'Trop de codes demandés. Réessaie dans une heure.');
  }

  const passwordHash = await bcrypt.hash(pass, BCRYPT_ROUNDS);
  const code = crypto.randomInt(0, 1_000_000).toString().padStart(6, '0');
  const challengeId = crypto.randomUUID();
  const expiresAt = new Date(Date.now() + REGISTRATION_OTP_TTL_MINUTES * 60_000);
  let userId = existingEmail?.id || null;
  try {
    const inserted = await withTransaction(async (client) => {
      let pending = userId
        ? (await client.query('SELECT id, email_verified FROM users WHERE id = $1 FOR UPDATE', [userId])).rows[0]
        : null;
      if (!pending) {
        const created = await client.query(
          `INSERT INTO users (display_name, email, password_hash, email_verified, terms_accepted_at)
           VALUES ($1, $2, $3, FALSE, now()) RETURNING id`,
          [name, mail, passwordHash],
        );
        userId = created.rows[0].id;
      } else if (pending.email_verified) {
        throw ApiError.conflict('EMAIL_ALREADY_IN_USE', 'Un compte existe déjà avec cet e-mail', { field: 'email' });
      } else {
        await client.query(
          'UPDATE users SET display_name = $1, password_hash = $2, terms_accepted_at = now(), updated_at = now() WHERE id = $3',
          [name, passwordHash, userId],
        );
      }
      await client.query(
        'UPDATE registration_otp_challenges SET consumed_at = now() WHERE user_id = $1 AND consumed_at IS NULL',
        [userId],
      );
      return client.query(
        `INSERT INTO registration_otp_challenges
         (id, user_id, display_name, email, password_hash, code_hash, expires_at, terms_accepted_at)
         VALUES ($1, $2, $3, $4, $5, $6, $7, now()) RETURNING id`,
        [challengeId, userId, name, mail, passwordHash, registrationCodeHash(challengeId, code), expiresAt],
      );
    });
    if (!inserted.rows[0]) throw new Error('OTP_CHALLENGE_INSERT_FAILED');
  } catch (error) {
    if (error.code === '23505') {
      throw ApiError.conflict('EMAIL_ALREADY_IN_USE', 'Un compte existe déjà avec cet e-mail', { field: 'email' });
    }
    throw error;
  }
  try {
    return await deliverRegistrationCode({ challengeId, name, email: mail, code, expiresAt });
  } catch (error) {
    await query('UPDATE registration_otp_challenges SET consumed_at = now() WHERE id = $1', [challengeId]);
    throw error;
  }
}

async function resendRegistrationCode({ challengeId }) {
  if (!challengeId || !/^[0-9a-f-]{36}$/i.test(String(challengeId))) {
    throw ApiError.validation('Demande de vérification invalide', { field: 'challengeId' });
  }
  const locked = await query(
    `SELECT id, email, display_name, resend_count, consumed_at, expires_at, last_sent_at
     FROM registration_otp_challenges WHERE id = $1 LIMIT 1`,
    [challengeId],
  );
  const row = locked.rows[0];
  if (!row || row.consumed_at || new Date(row.expires_at) <= new Date()) {
    throw ApiError.conflict('OTP_CHALLENGE_EXPIRED', 'La demande a expiré. Recommence l’inscription.');
  }
  if (row.resend_count >= REGISTRATION_OTP_MAX_RESENDS) {
    throw new ApiError(429, 'OTP_RESEND_LIMITED', 'Limite de renvoi atteinte. Recommence l’inscription.');
  }
  if (Date.now() - new Date(row.last_sent_at).getTime() < 60_000) {
    throw new ApiError(429, 'OTP_RESEND_TOO_SOON', 'Attends une minute avant de demander un autre code.');
  }
  const code = crypto.randomInt(0, 1_000_000).toString().padStart(6, '0');
  const expiresAt = new Date(Date.now() + REGISTRATION_OTP_TTL_MINUTES * 60_000);
  const rotated = await query(
    `UPDATE registration_otp_challenges
     SET code_hash = $1, expires_at = $2, resend_count = resend_count + 1, last_sent_at = now()
     WHERE id = $3 AND consumed_at IS NULL
       AND resend_count < $4 AND last_sent_at <= now() - interval '60 seconds'
     RETURNING id`,
    [registrationCodeHash(challengeId, code), expiresAt, challengeId, REGISTRATION_OTP_MAX_RESENDS],
  );
  if (!rotated.rows[0]) {
    throw new ApiError(429, 'OTP_RESEND_TOO_SOON', 'Attends une minute avant de demander un autre code.');
  }
  try {
    return await deliverRegistrationCode({ challengeId, name: row.display_name, email: row.email, code, expiresAt });
  } catch (error) {
    // Do not leave an undisclosed active secret after a delivery error.
    await query('UPDATE registration_otp_challenges SET consumed_at = now() WHERE id = $1', [challengeId]);
    throw error;
  }
}

async function cancelRegistrationCode({ challengeId }) {
  if (!challengeId || !/^[0-9a-f-]{36}$/i.test(String(challengeId))) {
    throw ApiError.validation('Demande de vérification invalide', { field: 'challengeId' });
  }
  const { rows } = await query('SELECT user_id FROM registration_otp_challenges WHERE id = $1 LIMIT 1', [challengeId]);
  if (rows[0]?.user_id) {
    // Email correction abandons the entire unverified signup and invalidates
    // every code tied to it. Verified accounts can never be removed here.
    await query(
      'UPDATE registration_otp_challenges SET consumed_at = COALESCE(consumed_at, now()), user_id = NULL WHERE user_id = $1',
      [rows[0].user_id],
    );
    await query('DELETE FROM users WHERE id = $1 AND email_verified = FALSE', [rows[0].user_id]);
  } else {
    await query(
      'UPDATE registration_otp_challenges SET consumed_at = now() WHERE id = $1 AND consumed_at IS NULL',
      [challengeId],
    );
  }
  return true;
}

async function resendVerificationForAccount({ email, password }) {
  const mail = String(email || '').trim().toLowerCase();
  const pass = String(password || '');
  if (!EMAIL_RE.test(mail) || !pass) {
    throw ApiError.unauthorized('E-mail ou mot de passe incorrect');
  }
  const user = await userRepository.findByEmail(mail);
  if (!user || user.email_verified !== false || !(await bcrypt.compare(pass, user.password_hash))) {
    throw ApiError.unauthorized('E-mail ou mot de passe incorrect');
  }
  return requestRegistrationCode({
    displayName: user.display_name,
    email: mail,
    password: pass,
    acceptedTerms: true,
  });
}

async function verifyRegistrationCode({ challengeId, code }) {
  const id = String(challengeId || '');
  const entered = String(code || '').trim();
  if (!/^[0-9a-f-]{36}$/i.test(id) || !/^\d{6}$/.test(entered)) {
    throw ApiError.validation('Code de vérification invalide', { field: 'code' });
  }
  const result = await withTransaction(async (client) => {
    const selected = await client.query(
      'SELECT * FROM registration_otp_challenges WHERE id = $1 FOR UPDATE',
      [id],
    );
    const row = selected.rows[0];
    if (!row || row.consumed_at || new Date(row.expires_at) <= new Date()) {
      return { error: 'expired' };
    }
    if (row.attempts >= REGISTRATION_OTP_MAX_ATTEMPTS) {
      return { error: 'attempts' };
    }
    const expected = Buffer.from(row.code_hash, 'hex');
    const actual = Buffer.from(registrationCodeHash(id, entered), 'hex');
    if (expected.length !== actual.length || !crypto.timingSafeEqual(expected, actual)) {
      const attempts = row.attempts + 1;
      await client.query(
        `UPDATE registration_otp_challenges
         SET attempts = $1, consumed_at = CASE WHEN $1 >= $2 THEN now() ELSE consumed_at END
         WHERE id = $3`,
        [attempts, REGISTRATION_OTP_MAX_ATTEMPTS, id],
      );
      return { error: attempts >= REGISTRATION_OTP_MAX_ATTEMPTS ? 'attempts' : 'invalid' };
    }
    let created;
    if (row.user_id) {
      created = await client.query(
        `UPDATE users SET email_verified = TRUE, email_verified_at = now(), updated_at = now()
         WHERE id = $1 AND email = $2 AND email_verified = FALSE RETURNING *`,
        [row.user_id, row.email],
      );
      if (!created.rows[0]) return { error: 'expired' };
    } else {
      // Compatibility for a challenge issued by a previous release before
      // pending users were introduced.
      created = await client.query(
        `INSERT INTO users (display_name, email, password_hash, email_verified, email_verified_at, terms_accepted_at)
         VALUES ($1, $2, $3, TRUE, now(), $4) RETURNING *`,
        [row.display_name, row.email, row.password_hash, row.terms_accepted_at || new Date()],
      );
    }
    // Successful challenges no longer need to retain the submitted PII or hashes.
    await client.query('DELETE FROM registration_otp_challenges WHERE id = $1', [id]);
    return { user: userRepository.toPublicUser(created.rows[0]) };
  });
  if (result.error === 'expired') {
    throw ApiError.conflict('OTP_CHALLENGE_EXPIRED', 'Le code a expiré. Recommence l’inscription.');
  }
  if (result.error === 'attempts') {
    throw ApiError.conflict('OTP_ATTEMPTS_EXCEEDED', 'Trop de codes incorrects. Recommence l’inscription.');
  }
  if (result.error) {
    throw ApiError.conflict('OTP_INVALID', 'Code incorrect. Vérifie le code reçu et réessaie.');
  }
  const tokens = await issueTokens(result.user.id);
  return { user: result.user, tokens };
}

async function login({ email, phone, password }) {
  // Connexion par e-mail ; le champ `phone` reste accepté pour les clients
  // qui envoient l'identifiant saisi dans ce champ.
  const identifier = String(phone || email || '').trim();
  const pass = String(password || '');

  if (!identifier || pass.length === 0) {
    throw ApiError.validation('E-mail et mot de passe requis');
  }

  const user = await userRepository.findByEmail(identifier.toLowerCase());
  if (!user) {
    throw ApiError.unauthorized('E-mail ou mot de passe incorrect');
  }

  const match = await bcrypt.compare(pass, user.password_hash);
  if (!match) {
    throw ApiError.unauthorized('E-mail ou mot de passe incorrect');
  }

  if (user.email_verified === false) {
    throw ApiError.conflict('EMAIL_NOT_VERIFIED', 'Vérifie ton adresse e-mail avant de te connecter.');
  }

  const tokens = await issueTokens(user.id);
  return { user: userRepository.toPublicUser(user), tokens };
}

async function issueTokens(userId) {
  const { rows } = await query('SELECT email_verified FROM users WHERE id = $1 LIMIT 1', [userId]);
  const currentUser = rows[0];
  if (!currentUser || currentUser.email_verified === false) {
    throw ApiError.unauthorized('Session invalide, reconnecte-toi');
  }
  const refreshToken = generateRefreshToken();
  const expiresAt = new Date(Date.now() + parseDurationMs(env.jwt.refreshExpiresIn));
  await tokenRepository.saveRefreshToken({ userId, tokenHash: hashToken(refreshToken), expiresAt });
  const accessToken = signAccessToken({ sub: userId });
  return { accessToken, refreshToken };
}

function parseDurationMs(value) {
  const match = String(value).match(/^(\d+)([smhd])?$/);
  if (!match) return 30 * 24 * 3600 * 1000;
  const n = parseInt(match[1], 10);
  const unit = match[2] || 's';
  const factor = { s: 1000, m: 60000, h: 3600000, d: 86400000 }[unit];
  return n * factor;
}

async function refresh({ refreshToken }) {
  if (!refreshToken) {
    throw ApiError.validation('Refresh token manquant', { field: 'refreshToken' });
  }
  const row = await tokenRepository.findRefreshToken(hashToken(refreshToken));
  if (!row || row.revoked_at || new Date(row.expires_at) < new Date()) {
    throw ApiError.unauthorized('Session invalide, reconnecte-toi');
  }
  await tokenRepository.revokeRefreshToken(hashToken(refreshToken));
  const tokens = await issueTokens(row.user_id);
  return tokens;
}

async function logout({ refreshToken }) {
  if (refreshToken) {
    await tokenRepository.revokeRefreshToken(hashToken(refreshToken));
  }
  return true;
}

async function forgotPassword({ email }) {
  const mail = String(email || '').trim().toLowerCase();
  if (!EMAIL_RE.test(mail)) {
    throw ApiError.validation('Adresse e-mail invalide', { field: 'email' });
  }

  const user = await userRepository.findByEmail(mail);
  if (user) {
    // Code numérique à 6 chiffres facile à saisir sur mobile (expire en 1 heure).
    const code = crypto.randomInt(0, 1_000_000).toString().padStart(6, '0');
    const expiresAt = new Date(Date.now() + 3600 * 1000);
    await tokenRepository.saveResetToken({ userId: user.id, tokenHash: hashToken(code), expiresAt });

    if (env.exposeDevResetToken) {
      console.log(`[auth] reset code pour ${mail} : ${code}`);
      return { resetToken: code, delivered: 'development' };
    }
    if (emailDeliveryService.isConfigured()) {
      await emailDeliveryService.sendPasswordResetCode({
        email: mail,
        name: user.display_name,
        code,
        expiresMinutes: 60,
      });
      return { delivered: 'email' };
    }
  }
  // Réponse strictement identique que l'e-mail existe ou non : pas
  // d'énumération de comptes, ni de divulgation du code.
  return { delivered: 'email' };
}

async function resetPassword({ token, newPassword }) {
  const pass = String(newPassword || '');
  if (pass.length < 6) {
    throw ApiError.validation('Le mot de passe doit contenir au moins 6 caractères', { field: 'newPassword' });
  }
  if (!token) {
    throw ApiError.validation('Token de réinitialisation manquant', { field: 'token' });
  }

  const row = await tokenRepository.findResetToken(hashToken(token));
  if (!row || row.used_at || new Date(row.expires_at) < new Date()) {
    throw ApiError.conflict('RESET_TOKEN_INVALID', 'Lien de réinitialisation invalide ou expiré');
  }

  const passwordHash = await bcrypt.hash(pass, BCRYPT_ROUNDS);
  await userRepository.updatePassword(row.user_id, passwordHash);
  // row.token_hash est déjà le hash stocké en base. Le hacher une seconde
  // fois empêchait de marquer le token comme consommé.
  await tokenRepository.markResetTokenUsed(row.token_hash);
  // Sécurité : révoquer toutes les sessions existantes après un changement de mot de passe.
  await tokenRepository.revokeAllRefreshTokens(row.user_id);
  return true;
}

async function getProfile(uid) {
  const user = await userRepository.findById(uid);
  if (!user) throw ApiError.notFound('Utilisateur introuvable');
  if (user.email_verified === false) {
    throw ApiError.unauthorized('Adresse e-mail non vérifiée');
  }
  return userRepository.toPublicUser(user);
}

async function updateProfile(uid, { displayName, photoUrl, currency }) {
  const updates = {};
  if (displayName !== undefined) {
    const name = clean(displayName);
    if (name.length < 2 || name.length > 100) {
      throw ApiError.validation('Le nom complet doit contenir entre 2 et 100 caractères', { field: 'displayName' });
    }
    updates.display_name = name;
  }
  if (photoUrl !== undefined) {
    updates.photo_url = photoUrl ? String(photoUrl).slice(0, 500) : null;
  }
  if (currency !== undefined) {
    if (typeof currency !== 'string' || currency.length > 8) {
      throw ApiError.validation('Devise invalide', { field: 'currency' });
    }
    updates.currency = currency;
  }
  if (Object.keys(updates).length === 0) {
    throw ApiError.validation('Aucune modification fournie');
  }
  const updated = await userRepository.updateFields(uid, updates);
  if (!updated) throw ApiError.notFound('Utilisateur introuvable');
  return userRepository.toPublicUser(updated);
}

async function changePassword(uid, { currentPassword, newPassword }) {
  const current = String(currentPassword || '');
  const next = String(newPassword || '');
  if (!current) {
    throw ApiError.validation('Mot de passe actuel requis', { field: 'currentPassword' });
  }
  validatePassword(next);

  const user = await userRepository.findById(uid);
  if (!user) throw ApiError.notFound('Utilisateur introuvable');

  const ok = await bcrypt.compare(current, user.password_hash);
  if (!ok) {
    throw ApiError.unauthorized('Mot de passe actuel incorrect');
  }
  if (current === next) {
    throw ApiError.validation('Le nouveau mot de passe doit être différent de l’ancien', {
      field: 'newPassword',
    });
  }

  const passwordHash = await bcrypt.hash(next, BCRYPT_ROUNDS);
  await userRepository.updatePassword(uid, passwordHash);
  return true;
}

async function deleteAccount(uid) {
  await userRepository.deleteById(uid);
  return true;
}

module.exports = {
  register,
  requestRegistrationCode,
  resendRegistrationCode,
  cancelRegistrationCode,
  resendVerificationForAccount,
  verifyRegistrationCode,
  login,
  refresh,
  logout,
  forgotPassword,
  resetPassword,
  changePassword,
  getProfile,
  updateProfile,
  deleteAccount,
  verifyAccessToken,
};
