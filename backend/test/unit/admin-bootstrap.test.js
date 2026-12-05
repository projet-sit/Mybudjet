const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const express = require('express');
const { verifyPassword } = require('../../src/admin/security');

const VALID_PASSWORD = '7vQ!z3@Lk9#p2W';
const BOOTSTRAP_SECRET = 'bootstrap-secret-32-bytes-minimum-key';

function makeFakeDatabase(initialAdmins = []) {
  const state = {
    admins: [...initialAdmins],
    challenges: [],
    sessions: [],
    attempts: [],
    audits: [],
  };

  async function query(sql, params = []) {
    const q = String(sql).replace(/\s+/g, ' ').trim().toLowerCase();
    if (q.startsWith('lock table admins')) return { rows: [], rowCount: 0 };
    if (q.startsWith('select count(*)::int as n from admin_login_attempts')) {
      return { rows: [{ n: state.attempts.filter((a) => a.ip === params[0]).length }], rowCount: 1 };
    }
    if (q.startsWith("select count(*)::int as count from admins where role='super_admin'")) {
      const count = state.admins.filter((a) => a.role === 'super_admin').length;
      return { rows: [{ count }], rowCount: 1 };
    }
    if (q.startsWith('select * from admins where lower(email)=$1')) {
      const row = state.admins.find((a) => a.email === params[0]);
      return { rows: row ? [{ ...row }] : [], rowCount: row ? 1 : 0 };
    }
    if (q.startsWith('insert into admins')) {
      const [email, passwordHash] = params;
      if (state.admins.some((a) => a.email === email)) {
        const err = new Error('duplicate key');
        err.code = '23505';
        throw err;
      }
      const row = {
        id: crypto.randomUUID(),
        email,
        password_hash: passwordHash,
        role: 'super_admin',
        status: 'actif',
        totp_enabled: false,
        failed_login_count: 0,
        locked_until: null,
      };
      state.admins.push(row);
      return { rows: [{ id: row.id, email: row.email, role: row.role }], rowCount: 1 };
    }
    if (q.startsWith('update admin_auth_challenges set consumed_at=now()')) {
      return { rows: [], rowCount: 0 };
    }
    if (q.startsWith('update admins set pending_totp_secret_encrypted=null')) {
      return { rows: [], rowCount: 0 };
    }
    if (q.startsWith('insert into admin_auth_challenges')) {
      const [id, adminId, challengeHash, purpose, ip, userAgent] = params;
      state.challenges.push({ id, admin_id: adminId, challenge_hash: challengeHash, purpose, ip, userAgent });
      return { rows: [], rowCount: 1 };
    }
    if (q.startsWith('insert into admin_login_attempts')) {
      const [email, ip, userAgent, fourth, reason] = params;
      state.attempts.push({ email, ip, userAgent, reason: reason || fourth });
      return { rows: [], rowCount: 1 };
    }
    if (q.startsWith('insert into admin_audit_log')) {
      state.audits.push({ sql: q, params });
      return { rows: [], rowCount: 1 };
    }
    throw new Error(`Unexpected SQL in test fake: ${q}`);
  }

  return {
    state,
    query,
    withTransaction: (fn) => fn({ query }),
  };
}

function setupEnv(withBootstrapSecret = true) {
  process.env.NODE_ENV = 'test';
  process.env.ADMIN_JWT_SECRET = '12345678901234567890123456789012';
  process.env.ADMIN_REFRESH_SECRET = 'abcdefghijklmnopqrstuvwxyz123456';
  process.env.ADMIN_TOTP_ENCRYPTION_KEY = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
  process.env.ADMIN_ALLOWED_ORIGIN = 'https://admin.example.test';
  delete process.env.ADMIN_IP_ALLOWLIST;
  if (withBootstrapSecret) {
    process.env.ADMIN_BOOTSTRAP_SECRET = BOOTSTRAP_SECRET;
  } else {
    delete process.env.ADMIN_BOOTSTRAP_SECRET;
  }
}

async function startAdminApp(fakeDb) {
  const dbPath = require.resolve('../../src/config/db');
  const authPath = require.resolve('../../src/admin/authRoutes');
  delete require.cache[dbPath];
  delete require.cache[authPath];
  require.cache[dbPath] = { id: dbPath, filename: dbPath, loaded: true, exports: fakeDb };
  const authRoutes = require('../../src/admin/authRoutes');
  const app = express();
  app.use(express.json());
  app.use('/admin/api/v1/auth', authRoutes);
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const baseUrl = `http://127.0.0.1:${server.address().port}/admin/api/v1/auth`;
  return { server, baseUrl };
}

async function fetchCsrf(baseUrl) {
  const res = await fetch(`${baseUrl}/csrf`);
  assert.equal(res.status, 200);
  const { csrfToken } = await res.json();
  const cookie = res.headers.get('set-cookie').split(';')[0];
  return { csrfToken, cookie };
}

test('bootstrap est désactivé (404) sans ADMIN_BOOTSTRAP_SECRET valide', async (t) => {
  setupEnv(false);
  const fakeDb = makeFakeDatabase();
  const { server, baseUrl } = await startAdminApp(fakeDb);
  t.after(() => new Promise((r) => server.close(r)));

  const { csrfToken, cookie } = await fetchCsrf(baseUrl);
  const res = await fetch(`${baseUrl}/bootstrap`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Cookie: cookie,
      'X-Admin-CSRF': csrfToken,
      'X-Admin-Bootstrap-Secret': BOOTSTRAP_SECRET,
    },
    body: JSON.stringify({ email: 'root@example.test', password: VALID_PASSWORD }),
  });
  assert.equal(res.status, 404);
  const body = await res.json();
  assert.equal(body.error.code, 'BOOTSTRAP_DISABLED');
  assert.equal(fakeDb.state.admins.length, 0);
});

test('bootstrap respecte la protection CSRF (403 sans jeton CSRF)', async (t) => {
  setupEnv(true);
  const fakeDb = makeFakeDatabase();
  const { server, baseUrl } = await startAdminApp(fakeDb);
  t.after(() => new Promise((r) => server.close(r)));

  const res = await fetch(`${baseUrl}/bootstrap`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Admin-Bootstrap-Secret': BOOTSTRAP_SECRET,
    },
    body: JSON.stringify({ email: 'root@example.test', password: VALID_PASSWORD }),
  });
  assert.equal(res.status, 403);
  const body = await res.json();
  assert.equal(body.error.code, 'CSRF_INVALID');
  assert.equal(fakeDb.state.admins.length, 0);
});

test('bootstrap refuse un secret manquant ou invalide (403) sans exposer le secret', async (t) => {
  setupEnv(true);
  const fakeDb = makeFakeDatabase();
  const { server, baseUrl } = await startAdminApp(fakeDb);
  t.after(() => new Promise((r) => server.close(r)));

  const { csrfToken, cookie } = await fetchCsrf(baseUrl);
  const wrongSecret = 'wrong-secret-attempt-value-123456';
  const res = await fetch(`${baseUrl}/bootstrap`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Cookie: cookie,
      'X-Admin-CSRF': csrfToken,
      'X-Admin-Bootstrap-Secret': wrongSecret,
    },
    body: JSON.stringify({ email: 'root@example.test', password: VALID_PASSWORD }),
  });
  assert.equal(res.status, 403);
  const text = await res.text();
  assert.equal(JSON.parse(text).error.code, 'BOOTSTRAP_FORBIDDEN');
  assert.equal(text.includes(BOOTSTRAP_SECRET), false);
  assert.equal(text.includes(wrongSecret), false);
  assert.equal(fakeDb.state.admins.length, 0);
});

test('bootstrap refuse un mot de passe faible (400)', async (t) => {
  setupEnv(true);
  const fakeDb = makeFakeDatabase();
  const { server, baseUrl } = await startAdminApp(fakeDb);
  t.after(() => new Promise((r) => server.close(r)));

  const { csrfToken, cookie } = await fetchCsrf(baseUrl);
  const res = await fetch(`${baseUrl}/bootstrap`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Cookie: cookie,
      'X-Admin-CSRF': csrfToken,
      'X-Admin-Bootstrap-Secret': BOOTSTRAP_SECRET,
    },
    body: JSON.stringify({ email: 'root@example.test', password: 'password123456' }),
  });
  assert.equal(res.status, 400);
  const body = await res.json();
  assert.equal(body.error.code, 'WEAK_PASSWORD');
  assert.equal(fakeDb.state.admins.length, 0);
});

test('bootstrap crée le premier super_admin puis refuse toute réutilisation (409)', async (t) => {
  setupEnv(true);
  const fakeDb = makeFakeDatabase();
  const { server, baseUrl } = await startAdminApp(fakeDb);
  t.after(() => new Promise((r) => server.close(r)));

  const { csrfToken, cookie } = await fetchCsrf(baseUrl);

  // 1. Création réussie du premier super_admin
  const createRes = await fetch(`${baseUrl}/bootstrap`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Cookie: cookie,
      'X-Admin-CSRF': csrfToken,
      'X-Admin-Bootstrap-Secret': BOOTSTRAP_SECRET,
    },
    body: JSON.stringify({ email: 'Owner@Example.test', password: VALID_PASSWORD }),
  });
  assert.equal(createRes.status, 201);
  const createText = await createRes.text();
  assert.equal(createText.includes(BOOTSTRAP_SECRET), false);
  assert.equal(createText.includes(VALID_PASSWORD), false);

  const created = JSON.parse(createText);
  assert.equal(created.success, true);
  assert.equal(created.admin.email, 'owner@example.test');
  assert.equal(created.admin.role, 'super_admin');
  assert.equal(created.nextStep, 'login_and_setup_totp');

  assert.equal(fakeDb.state.admins.length, 1);
  assert.equal(await verifyPassword(fakeDb.state.admins[0].password_hash, VALID_PASSWORD), true);
  assert.equal(fakeDb.state.admins[0].totp_enabled, false);

  // Vérifier que les logs d'audit ne contiennent ni le secret ni le mot de passe
  const serializedAudits = JSON.stringify(fakeDb.state.audits);
  assert.equal(serializedAudits.includes(BOOTSTRAP_SECRET), false);
  assert.equal(serializedAudits.includes(VALID_PASSWORD), false);

  // 2. La connexion classique fonctionne ensuite et impose la configuration TOTP
  const loginRes = await fetch(`${baseUrl}/login`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Cookie: cookie,
      'X-Admin-CSRF': csrfToken,
    },
    body: JSON.stringify({ email: 'owner@example.test', password: VALID_PASSWORD }),
  });
  assert.equal(loginRes.status, 200);
  const loginBody = await loginRes.json();
  assert.equal(loginBody.nextStep, 'setup');
  assert.ok(loginBody.challengeToken);

  // 3. Toute réutilisation du secret est bloquée (409)
  const reuseRes = await fetch(`${baseUrl}/bootstrap`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Cookie: cookie,
      'X-Admin-CSRF': csrfToken,
      'X-Admin-Bootstrap-Secret': BOOTSTRAP_SECRET,
    },
    body: JSON.stringify({ email: 'second@example.test', password: VALID_PASSWORD }),
  });
  assert.equal(reuseRes.status, 409);
  const reuseBody = await reuseRes.json();
  assert.equal(reuseBody.error.code, 'BOOTSTRAP_ALREADY_COMPLETED');
  assert.equal(fakeDb.state.admins.length, 1);
});

test('authRoutes ne réutilise jamais $1 non typé entre admin_id (UUID) et target_id (VARCHAR) sur admin_audit_log', () => {
  const fs = require('node:fs');
  const path = require('node:path');
  const src = fs.readFileSync(path.join(__dirname, '../../src/admin/authRoutes.js'), 'utf8');
  const auditInserts = src.match(/INSERT\s+INTO\s+admin_audit_log[\s\S]*?VALUES\s*\([^)]+\)/gi) || [];
  assert.ok(auditInserts.length > 0);
  for (const stmt of auditInserts) {
    const valuesPart = stmt.slice(stmt.toUpperCase().indexOf('VALUES'));
    assert.equal(
      /\(\$1\s*,[^)]*,\s*\$1\s*,/.test(valuesPart),
      false,
      `Paramètre $1 non typé réutilisé pour admin_id et target_id : ${stmt}`
    );
  }
});
