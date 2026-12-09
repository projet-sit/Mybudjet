const { test, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const jwt = require('jsonwebtoken');
const { startApp } = require('./setup.e2e');

let app;
let originalSend;
let originalResetSend;
let sent;

async function setup(t) {
  app = await startApp();
  const delivery = require('../../src/services/emailDeliveryService');
  originalSend = delivery.sendRegistrationCode;
  originalResetSend = delivery.sendPasswordResetCode;
  sent = [];
  delivery.sendRegistrationCode = async (message) => {
    sent.push(message);
    return { delivered: 'test' };
  };
  delivery.sendPasswordResetCode = async (message) => {
    sent.push({ ...message, purpose: 'password-reset' });
    return { delivered: 'test' };
  };
  t.after(async () => {
    delivery.sendRegistrationCode = originalSend;
    delivery.sendPasswordResetCode = originalResetSend;
    if (app?.server) await new Promise((resolve) => app.server.close(resolve));
    if (app?.pool) await app.pool.end();
    app = null;
  });
}

async function request(path, body, method = 'POST', token) {
  const response = await fetch(`${app.baseUrl}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  return { status: response.status, json: await response.json() };
}

afterEach(async () => {
  // Per-test cleanup is registered with t.after so each in-memory DB is isolated.
});

test('password reset emails a short-lived OTP, limits guesses and changes the password', async (t) => {
  await setup(t);
  const email = 'reset.user@example.test';
  const payload = {
    displayName: 'Reset User',
    email,
    password: 'StrongPass123',
    acceptedTerms: true,
  };
  const registration = await request('/auth/register/request-code', payload);
  const verified = await request('/auth/register/verify-code', {
    challengeId: registration.json.data.challengeId,
    code: sent[0].code,
  });
  assert.equal(verified.status, 201);

  const requested = await request('/auth/forgot-password', { email });
  assert.equal(requested.status, 200);
  assert.deepEqual(requested.json.data, { delivered: 'accepted' });
  const resetMail = sent.find((message) => message.purpose === 'password-reset');
  assert.match(resetMail.code, /^\d{6}$/);
  const tokenRow = (await app.pool.query(
    'SELECT token_hash, attempts, expires_at FROM password_reset_tokens WHERE user_id = $1',
    [verified.json.data.user.id],
  )).rows[0];
  assert.equal(tokenRow.token_hash, crypto.createHash('sha256').update(resetMail.code).digest('hex'));
  assert.equal(tokenRow.attempts, 0);
  assert.ok(new Date(tokenRow.expires_at).getTime() < Date.now() + 11 * 60_000);

  for (let attempt = 0; attempt < 5; attempt++) {
    const wrong = await request('/auth/reset-password', {
      email,
      token: '999999',
      newPassword: 'StrongPass456',
    });
    assert.equal(wrong.status, 409);
  }
  const locked = await request('/auth/reset-password', {
    email,
    token: resetMail.code,
    newPassword: 'StrongPass456',
  });
  assert.equal(locked.status, 409);

  await request('/auth/forgot-password', { email });
  const replacement = sent.filter((message) => message.purpose === 'password-reset').at(-1);
  const changed = await request('/auth/reset-password', {
    email,
    token: replacement.code,
    newPassword: 'StrongPass789',
  });
  assert.equal(changed.status, 200);
  assert.equal((await request('/auth/login', { email, password: 'StrongPass789' })).status, 200);
});

test('email signup remains pending until OTP, then verifies once and permits sessions', async (t) => {
  await setup(t);
  const email = 'awa.signup@example.test';
  const payload = {
    displayName: 'Awa Budget',
    email,
    password: 'StrongPass123',
    acceptedTerms: true,
  };

  const invalid = await request('/auth/register/request-code', { ...payload, email: 'bad-email' });
  assert.equal(invalid.status, 400);
  const weak = await request('/auth/register/request-code', { ...payload, password: 'secret123' });
  assert.equal(weak.status, 400);
  const noConsent = await request('/auth/register/request-code', { ...payload, acceptedTerms: false });
  assert.equal(noConsent.status, 400);

  const started = await request('/auth/register/request-code', payload);
  assert.equal(started.status, 200);
  assert.equal(sent.length, 1);
  assert.equal(sent[0].email, email);
  assert.match(sent[0].code, /^\d{6}$/);
  assert.equal(started.json.data.destination.includes(email), false);
  const user = (await app.pool.query('SELECT id, phone, email_verified, terms_accepted_at FROM users WHERE email = $1', [email])).rows[0];
  assert.equal(user.email_verified, false);
  assert.equal(user.phone, null);
  assert.ok(user.terms_accepted_at);
  const stored = (await app.pool.query('SELECT code_hash, password_hash FROM registration_otp_challenges WHERE id = $1', [started.json.data.challengeId])).rows[0];
  assert.notEqual(stored.code_hash, sent[0].code);
  assert.notEqual(stored.password_hash, payload.password);

  const duplicate = await request('/auth/register/request-code', payload);
  assert.equal(duplicate.status, 200, 'pending signup with matching password can safely request a fresh code');
  assert.equal(sent.length, 2);
  const third = await request('/auth/register/request-code', payload);
  assert.equal(third.status, 200);
  assert.equal(sent.length, 3);
  const limited = await request('/auth/register/request-code', payload);
  assert.equal(limited.status, 429);
  const activeChallenge = third.json.data.challengeId;
  const oldCode = await request('/auth/register/verify-code', { challengeId: started.json.data.challengeId, code: sent[0].code });
  assert.equal(oldCode.status, 409, 'a replaced code cannot verify the account');

  const loginBefore = await request('/auth/login', { email, password: payload.password });
  assert.equal(loginBefore.status, 409);
  const directToken = jwt.sign({ sub: user.id, sv: 0 }, process.env.JWT_SECRET, { expiresIn: '1h' });
  assert.equal((await request('/auth/me', null, 'GET', directToken)).status, 401);
  assert.equal((await request('/wallets', { name: 'No access', initialAmount: 0, startDate: '2026-12-01' }, 'POST', directToken)).status, 401);
  const pendingRefreshToken = 'unverified-refresh-token';
  const pendingRefreshHash = crypto.createHash('sha256').update(pendingRefreshToken).digest('hex');
  await app.pool.query('INSERT INTO refresh_tokens (user_id, token_hash, expires_at) VALUES ($1, $2, now() + interval \'1 hour\')', [user.id, pendingRefreshHash]);
  assert.equal((await request('/auth/refresh', { refreshToken: pendingRefreshToken })).status, 401);

  const wrong = await request('/auth/register/verify-code', { challengeId: activeChallenge, code: '999999' });
  assert.equal(wrong.status, 409);
  const verified = await request('/auth/register/verify-code', { challengeId: activeChallenge, code: sent[2].code });
  assert.equal(verified.status, 201);
  assert.equal(verified.json.data.user.emailVerified, true);
  assert.equal((await app.pool.query('SELECT email_verified FROM users WHERE id = $1', [user.id])).rows[0].email_verified, true);

  const replay = await request('/auth/register/verify-code', { challengeId: activeChallenge, code: sent[2].code });
  assert.equal(replay.status, 409);
  const loginAfter = await request('/auth/login', { email, password: payload.password });
  assert.equal(loginAfter.status, 200);
  assert.equal((await request('/auth/me', null, 'GET', verified.json.data.tokens.accessToken)).status, 200);
  const duplicateVerified = await request('/auth/register/request-code', payload);
  assert.equal(duplicateVerified.status, 409);
});

test('OTP expires, limits attempts, and supports password-authenticated resend for pending users', async (t) => {
  await setup(t);
  const email = 'resend.signup@example.test';
  const payload = { displayName: 'Resend User', email, password: 'StrongPass123', acceptedTerms: true };
  const started = await request('/auth/register/request-code', payload);
  assert.equal(started.status, 200);
  const challengeId = started.json.data.challengeId;

  const immediate = await request('/auth/register/resend-code', { challengeId });
  assert.equal(immediate.status, 429);
  await app.pool.query("UPDATE registration_otp_challenges SET last_sent_at = now() - interval '61 seconds' WHERE id = $1", [challengeId]);
  const resent = await request('/auth/register/resend-code', { challengeId });
  assert.equal(resent.status, 200);
  assert.notEqual(sent[0].code, sent[1].code);
  const replacedCode = await request('/auth/register/verify-code', { challengeId, code: sent[0].code });
  assert.equal(replacedCode.status, 409, 'resending invalidates the previous code');

  await app.pool.query('UPDATE registration_otp_challenges SET expires_at = now() - interval \'1 second\' WHERE id = $1', [challengeId]);
  const expired = await request('/auth/register/verify-code', { challengeId, code: sent[1].code });
  assert.equal(expired.status, 409);

  const wrongPassword = await request('/auth/register/resend-verification', { email, password: 'WrongPass123' });
  assert.equal(wrongPassword.status, 401);
  const replacement = await request('/auth/register/resend-verification', { email, password: payload.password });
  assert.equal(replacement.status, 200);
  const newId = replacement.json.data.challengeId;
  const newCode = sent.at(-1).code;
  for (let attempt = 0; attempt < 5; attempt++) {
    const wrong = await request('/auth/register/verify-code', { challengeId: newId, code: '000000' });
    assert.equal(wrong.status, 409);
  }
  const afterLimit = await request('/auth/register/verify-code', { challengeId: newId, code: newCode });
  assert.equal(afterLimit.status, 409);
  const stillBlocked = await request('/auth/login', { email, password: payload.password });
  assert.equal(stillBlocked.status, 409);
});

test('editing the address cancels the old challenge and releases the pending address', async (t) => {
  await setup(t);
  const first = await request('/auth/register/request-code', {
    displayName: 'Email Correction', email: 'old.address@example.test',
    password: 'StrongPass123', acceptedTerms: true,
  });
  assert.equal(first.status, 200);
  const cancel = await request('/auth/register/cancel-code', { challengeId: first.json.data.challengeId });
  assert.equal(cancel.status, 200);
  assert.equal((await app.pool.query('SELECT count(*)::int AS n FROM users WHERE email = $1', ['old.address@example.test'])).rows[0].n, 0);

  const rejectedOldCode = await request('/auth/register/verify-code', {
    challengeId: first.json.data.challengeId, code: sent[0].code,
  });
  assert.equal(rejectedOldCode.status, 409);
  const corrected = await request('/auth/register/request-code', {
    displayName: 'Email Correction', email: 'correct.address@example.test',
    password: 'StrongPass123', acceptedTerms: true,
  });
  assert.equal(corrected.status, 200);
  assert.equal(sent.at(-1).email, 'correct.address@example.test');
});
