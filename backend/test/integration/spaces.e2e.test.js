// Tests e2e : sélection de l'espace (personnel / entreprise), persistance du
// choix, activation de l'essai gratuit de 14 jours et isolation entre comptes.
// Lancement : npm run test:e2e

const { test, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const { startApp } = require('./setup.e2e');

let app = null;

const api = async (path, { method = 'GET', token, body } = {}) => {
  const response = await fetch(`${app.baseUrl}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  let json = null;
  try {
    json = await response.json();
  } catch (_) {
    // Réponses sans corps.
  }
  return { status: response.status, json };
};

const register = async (label) => {
  const email = `spaces_${label}_${Date.now()}_${Math.floor(Math.random() * 1e6)}@mybudget.app`;
  const res = await api('/auth/register', {
    method: 'POST',
    body: { displayName: `Test ${label}`, email, password: 'StrongPass123' },
  });
  assert.equal(res.status, 201, 'register doit aboutir');
  return res.json.data.tokens.accessToken;
};

afterEach(async () => {
  if (app && app.server) {
    await new Promise((resolve) => app.server.close(resolve));
    if (app.pool && typeof app.pool.end === 'function') {
      await app.pool.end();
    }
  }
  app = null;
});

test('nouvel utilisateur : aucun espace choisi, personnel disponible, entreprise non configurée', async () => {
  app = await startApp();
  const token = await register('fresh');

  const res = await api('/spaces', { token });
  assert.equal(res.status, 200);
  assert.equal(res.json.data.lastSpace, null);
  assert.equal(res.json.data.spaces.length, 2);

  const personal = res.json.data.spaces.find((s) => s.type === 'personal');
  const enterprise = res.json.data.spaces.find((s) => s.type === 'enterprise');
  assert.equal(personal.enabled, true);
  assert.equal(enterprise.configured, false);
  assert.equal(enterprise.state, 'none');
  assert.equal(enterprise.trial, null);
});

test('sélection de l’espace : persistée, exposée dans /auth/me, valeurs invalides refusées', async () => {
  app = await startApp();
  const token = await register('select');

  const invalid = await api('/spaces/select', { method: 'POST', token, body: { space: 'autre' } });
  assert.equal(invalid.status, 400);

  const missing = await api('/spaces/select', { method: 'POST', token, body: {} });
  assert.equal(missing.status, 400);

  const ok = await api('/spaces/select', { method: 'POST', token, body: { space: 'enterprise' } });
  assert.equal(ok.status, 200);
  assert.equal(ok.json.data.lastSpace, 'enterprise');

  const me = await api('/auth/me', { token });
  assert.equal(me.status, 200);
  assert.equal(me.json.data.user.lastSpace, 'enterprise', 'le choix doit survivre à une reconnexion');

  // Re-sélection : pas d’effet de bord, l’état reste cohérent.
  const back = await api('/spaces/select', { method: 'POST', token, body: { space: 'personal' } });
  assert.equal(back.json.data.lastSpace, 'personal');
});

test('création d’une entreprise : configuration complète, essai 14 jours activé une seule fois', async () => {
  app = await startApp();
  const token = await register('trial');

  const profile = await api('/enterprise/profile', {
    method: 'PUT',
    token,
    body: {
      name: 'Chez Awa SARL',
      address: 'Cotonou, Bénin',
      phone: '+22997000000',
      email: 'contact@chewa.example',
      sector: 'Commerce de détail',
      countryCode: 'BJ',
      companySize: 'petite',
      currency: 'XOF',
    },
  });
  assert.equal(profile.status, 200, JSON.stringify(profile.json));
  assert.equal(profile.json.data.profile.sector, 'Commerce de détail');
  assert.equal(profile.json.data.profile.countryCode, 'BJ');
  assert.equal(profile.json.data.profile.companySize, 'petite');
  assert.equal(profile.json.data.profile.subscriptionStatus, 'trial');
  assert.equal(profile.json.data.profile.trial.active, true);
  assert.equal(profile.json.data.profile.trial.daysLeft, 14);

  // Le propriétaire devient membre « owner ».
  const members = await app.pool.query(
    "SELECT role FROM enterprise_members m JOIN enterprise_profiles p ON p.id = m.profile_id WHERE p.user_id = (SELECT id FROM users WHERE email LIKE 'spaces_trial_%' LIMIT 1)"
  );
  assert.equal(members.rows.length, 1);
  assert.equal(members.rows[0].role, 'owner');

  // L’espace entreprise est maintenant configuré, l’essai actif.
  const spaces = await api('/spaces', { token });
  const enterprise = spaces.json.data.spaces.find((s) => s.type === 'enterprise');
  assert.equal(enterprise.configured, true);
  assert.equal(enterprise.state, 'trial');
  assert.equal(enterprise.trial.daysLeft, 14);

  // Re-sauvegarde du profil : l’essai NE redémarre jamais.
  const firstEnds = enterprise.trial.endsAt;
  const again = await api('/enterprise/profile', {
    method: 'PUT',
    token,
    body: { name: 'Chez Awa SARL (modifié)', currency: 'XOF' },
  });
  assert.equal(again.status, 200);
  const againEnds = again.json.data.profile.trial.endsAt;
  assert.equal(
    new Date(againEnds).toISOString(),
    new Date(firstEnds).toISOString(),
    'la date de fin de l’essai ne doit jamais être repoussée'
  );
});

test('expiration de l’essai : état « expired » après 14 jours, aucune donnée supprimée', async () => {
  app = await startApp();
  const token = await register('expire');

  await api('/enterprise/profile', {
    method: 'PUT',
    token,
    body: { name: 'Entreprise Expirée', currency: 'XOF' },
  });

  // Simule la fin de l’essai (15 jours après le début).
  await app.pool.query(
    "UPDATE enterprise_profiles SET trial_started_at = now() - interval '15 days', trial_ends_at = now() - interval '1 day'"
  );

  const spaces = await api('/spaces', { token });
  const enterprise = spaces.json.data.spaces.find((s) => s.type === 'enterprise');
  assert.equal(enterprise.configured, true, 'le profil reste configuré après expiration');
  assert.equal(enterprise.state, 'expired');
  assert.equal(enterprise.trial.active, false);
  assert.equal(enterprise.trial.daysLeft, 0);

  // Le profil entreprise reste consultable (données conservées).
  const profile = await api('/enterprise/profile', { token });
  assert.equal(profile.status, 200);
  assert.equal(profile.json.data.profile.name, 'Entreprise Expirée');
});

test('isolation : les choix et espaces d’un compte ne fuient jamais vers un autre', async () => {
  app = await startApp();
  const tokenA = await register('isoA');
  const tokenB = await register('isoB');

  await api('/spaces/select', { method: 'POST', token: tokenA, body: { space: 'enterprise' } });
  await api('/enterprise/profile', {
    method: 'PUT',
    token: tokenA,
    body: { name: 'Entreprise A', currency: 'XOF' },
  });

  const spacesA = await api('/spaces', { token: tokenA });
  assert.equal(spacesA.json.data.lastSpace, 'enterprise');
  assert.equal(
    spacesA.json.data.spaces.find((s) => s.type === 'enterprise').configured,
    true
  );

  const spacesB = await api('/spaces', { token: tokenB });
  assert.equal(spacesB.json.data.lastSpace, null, 'B ne doit pas hériter du choix de A');
  assert.equal(
    spacesB.json.data.spaces.find((s) => s.type === 'enterprise').configured,
    false,
    'B ne doit pas voir l’entreprise de A'
  );

  const profileB = await api('/enterprise/profile', { token: tokenB });
  assert.equal(profileB.status, 200);
  assert.equal(profileB.json.data.profile, null, 'pas de profil entreprise pour B');
});

test('espaces protégés : sans jeton ni jeton invalide, accès refusé', async () => {
  app = await startApp();
  assert.equal((await api('/spaces')).status, 401);
  assert.equal((await api('/spaces', { token: 'jeton-faux' })).status, 401);
  assert.equal(
    (await api('/spaces/select', { method: 'POST', body: { space: 'personal' } })).status,
    401
  );
});
