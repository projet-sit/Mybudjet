// Tests e2e : paiements d'abonnement et webhooks SasPay.
//
// Ce fichier vérifie les règles de sûreté du paiement, sans jamais appeler le
// réseau SasPay :
// - signature de webhook obligatoire, horodatage borné, corps brut exact ;
// - idempotence des livraisons (payment_events) ;
// - activation uniquement après vérification serveur du statut fournisseur ;
// - anti-double activation (une session payée n'active qu'un abonnement) ;
// - un paiement échoué n'active jamais d'abonnement ;
// - plan gratuit : activation directe sans passerelle.
//
// Lancement : npm run test:e2e

const { test, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { startApp } = require('./setup.e2e');

const WEBHOOK_SECRET = 'whsec_e2e_test_only';
const API_KEY = 'sk_test_e2e0000000000000000';

// Doit être défini avant le premier chargement de config/env (fait par startApp).
process.env.SASPAY_WEBHOOK_SECRET = WEBHOOK_SECRET;
process.env.SASPAY_API_KEY = API_KEY;
process.env.SASPAY_ENV = 'sandbox';

let app = null;

const api = async (path, { method = 'GET', token, body } = {}) => {
  const response = await fetch(`${app.baseUrl}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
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
  const email = `pay_${label}_${Date.now()}_${Math.floor(Math.random() * 1e6)}@mybudget.app`;
  const res = await api('/auth/register', {
    method: 'POST',
    body: { displayName: `Paiement ${label}`, email, password: 'StrongPass123' },
  });
  assert.equal(res.status, 201, 'register doit aboutir');
  const me = await api('/auth/me', { token: res.json.data.tokens.accessToken });
  assert.equal(me.status, 200);
  return {
    token: res.json.data.tokens.accessToken,
    email,
    userId: me.json.data.user.id,
  };
};

const createProfile = async (token) => {
  const res = await api('/enterprise/profile', {
    method: 'PUT',
    token,
    body: { name: 'Entreprise Paiement', email: 'pay@example.com' },
  });
  assert.equal(res.status, 200, 'le profil entreprise doit être créé');
  return res.json.data.profile;
};

const createPlan = async (priceXof) => {
  const { rows } = await app.pool.query(
    `INSERT INTO subscription_plans (name, description, price_xof, billing_period, features, is_active)
     VALUES ($1, '', $2, 'monthly', '[]'::jsonb, true)
     RETURNING *`,
    [`Plan ${priceXof}`, priceXof],
  );
  return rows[0];
};

const createPendingPayment = async ({ userId, profileId, planId, reference }) => {
  const id = crypto.randomUUID();
  await app.pool.query(
    `INSERT INTO subscription_payments
       (id, user_id, profile_id, plan_id, provider, provider_reference,
        provider_status, amount_xof, currency, status, description, customer_email, customer_name)
     VALUES ($1, $2, $3, $4, 'saspay', $5, 'PENDING', 5000, 'XOF', 'pending', '', 'pay@example.com', 'Payeur')
     RETURNING *`,
    [id, userId, profileId, planId, reference],
  );
  return id;
};

const subscriptionsOf = async (profileId) => {
  const { rows, rowCount } = await app.pool.query(
    'SELECT * FROM enterprise_subscriptions WHERE profile_id = $1',
    [profileId],
  );
  return { rows, count: rowCount ?? rows.length };
};

const signedHeaders = (body, { timestamp = Math.floor(Date.now() / 1000), secret = WEBHOOK_SECRET } = {}) => ({
  'Content-Type': 'application/json',
  'X-Webhook-Signature': crypto
    .createHmac('sha256', secret)
    .update(`${timestamp}.${body}`)
    .digest('hex'),
  'X-Webhook-Timestamp': String(timestamp),
  'X-Webhook-Event': 'webhook.test',
});

const postWebhook = async (body, headers) => {
  const response = await fetch(`${app.baseUrl}/saspay/webhook`, {
    method: 'POST',
    headers,
    body,
  });
  let json = null;
  try {
    json = await response.json();
  } catch (_) {
    // Réponse sans corps.
  }
  return { status: response.status, json };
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

test('webhook : signature obligatoire, horodatage borné et livraisons idempotentes', async () => {
  app = await startApp();
  // Le harness pg-mem retire les index uniques (limite du moteur en mémoire).
  // On recrée celui de production pour que ON CONFLICT soit accepté.
  await app.pool.query(
    'CREATE UNIQUE INDEX IF NOT EXISTS uq_payment_events_key_e2e ON payment_events (provider, event_key)',
  );
  const eventId = `evt_${Date.now()}`;
  const body = JSON.stringify({
    event: 'webhook.test',
    data: { id: eventId },
  });

  const rejected = await postWebhook(body, {
    'Content-Type': 'application/json',
    'X-Webhook-Signature': 'deadbeef',
    'X-Webhook-Timestamp': String(Math.floor(Date.now() / 1000)),
  });
  assert.equal(rejected.status, 401);
  assert.equal(rejected.json.error.code, 'WEBHOOK_SIGNATURE_INVALID');

  const oldTimestamp = Math.floor(Date.now() / 1000) - 3600;
  const expired = await postWebhook(
    body,
    signedHeaders(body, { timestamp: oldTimestamp }),
  );
  assert.equal(expired.status, 401, 'un horodatage trop ancien doit être refusé');

  const headers = signedHeaders(body);
  const first = await postWebhook(body, headers);
  assert.equal(first.status, 200);
  assert.equal(first.json.data.duplicate, false);
  assert.equal(first.json.data.eventType, 'webhook.test');

  // pg-mem ne renvoie pas un jeu de lignes vide pour ON CONFLICT DO NOTHING
  // (contrairement à PostgreSQL). On émule ici la contrainte unique de
  // production (uq_payment_events_key) pour vérifier la logique d'idempotence
  // du service, pas le comportement du moteur de test.
  const dbModule = require('../../src/config/db');
  const originalQuery = dbModule.query;
  const seen = new Set([`webhook.test:${eventId}`]);
  dbModule.query = async (text, params) => {
    if (/INSERT\s+INTO\s+payment_events/i.test(text)) {
      const key = params?.[0];
      if (seen.has(key)) return { rows: [], rowCount: 0 };
      seen.add(key);
    }
    return originalQuery(text, params);
  };

  try {
    const second = await postWebhook(body, headers);
    assert.equal(second.status, 200);
    assert.equal(second.json.data.duplicate, true, 'la même livraison ne doit pas être rejouée');
  } finally {
    dbModule.query = originalQuery;
  }

  const { rows } = await app.pool.query(
    "SELECT * FROM payment_events WHERE event_type = 'webhook.test'",
  );
  assert.equal(rows.length, 1, 'un seul événement doit être enregistré');
  assert.equal(rows[0].outcome, 'test');
});

test('plan gratuit : activation directe, sans passerelle ni demande de paiement', async () => {
  app = await startApp();
  const { token, userId } = await register('free');
  const profile = await createProfile(token);
  const plan = await createPlan(0);

  const checkout = await api(`/subscription/${plan.id}`, {
    method: 'POST',
    token,
    body: { returnUrl: 'mybudget://paiement/retour' },
  });
  assert.equal(checkout.status, 201);
  assert.equal(checkout.json.data.payment.status, 'paid');
  assert.equal(checkout.json.data.payment.amountXof, 0);

  const status = await api('/subscription/status', { token });
  assert.equal(status.status, 200);
  assert.equal(status.json.data.state, 'subscribed');
  assert.equal(status.json.data.allowed, true);
  assert.equal(status.json.data.plan.id, plan.id);

  const { rows, count } = await subscriptionsOf(profile.id);
  assert.equal(count, 1);
  assert.equal(rows[0].status, 'active');
  assert.equal(rows[0].plan_id, plan.id);

  // Le paiement est rattaché au bon utilisateur : aucun autre compte ne le voit.
  const other = await register('free_other');
  const otherPayments = await api('/saspay/payments', { token: other.token });
  assert.equal(otherPayments.status, 200);
  assert.deepEqual(otherPayments.json.data.payments, []);
  assert.notEqual(other.userId, userId);
});

test('paiement payé : activation après vérification serveur, jamais deux abonnements', async () => {
  app = await startApp();
  const { token, userId } = await register('paid');
  const profile = await createProfile(token);
  const plan = await createPlan(5000);
  const paymentId = await createPendingPayment({
    userId,
    profileId: profile.id,
    planId: plan.id,
    reference: `sess_${crypto.randomUUID()}`,
  });

  // Le fournisseur n'est pas contacté : on simule uniquement sa réponse pour
  // vérifier que l'activation suit bien la vérification de statut serveur.
  const saspay = require('../../src/services/saspayService');
  const paymentService = require('../../src/services/paymentService');
  const originalGetStatus = saspay.getCheckoutStatus;
  saspay.getCheckoutStatus = async () => ({
    status: 'PAID',
    transaction_status: 'SUCCESS',
    transaction_id: 'trx_e2e_verified',
  });

  try {
    const first = await paymentService.getPaymentStatus(userId, paymentId);
    assert.equal(first.status, 'paid');
    assert.equal(first.transactionReference, 'trx_e2e_verified');
    assert.equal(first.syncError, null);

    let subs = await subscriptionsOf(profile.id);
    assert.equal(subs.count, 1, 'un paiement activé crée un abonnement');
    assert.equal(subs.rows[0].status, 'active');
    assert.equal(subs.rows[0].payment_reference, 'trx_e2e_verified');

    // Deuxième vérification : rien n'est activé une seconde fois.
    const second = await paymentService.getPaymentStatus(userId, paymentId);
    assert.equal(second.status, 'paid');
    subs = await subscriptionsOf(profile.id);
    assert.equal(subs.count, 1, 'une session déjà payée ne réactive pas un abonnement');

    // Un webhook rejoué ne peut pas non plus doubler l'activation.
    const replay = await paymentService.activatePayment({ id: paymentId });
    assert.equal(replay.alreadyPaid, true);
    subs = await subscriptionsOf(profile.id);
    assert.equal(subs.count, 1);

    // L'état exposé au mobile est bien « abonné », plan réel compris.
    const status = await api('/subscription/status', { token });
    assert.equal(status.status, 200);
    assert.equal(status.json.data.state, 'subscribed');
    assert.equal(status.json.data.allowed, true);
    assert.equal(status.json.data.plan.id, plan.id);
    assert.ok(status.json.data.subscription.endsAt);
  } finally {
    saspay.getCheckoutStatus = originalGetStatus;
  }
});

test('paiement échoué : marqué échoué, aucun abonnement activé', async () => {
  app = await startApp();
  const { token, userId } = await register('failed');
  const profile = await createProfile(token);
  const plan = await createPlan(5000);
  const paymentId = await createPendingPayment({
    userId,
    profileId: profile.id,
    planId: plan.id,
    reference: `sess_${crypto.randomUUID()}`,
  });

  const saspay = require('../../src/services/saspayService');
  const paymentService = require('../../src/services/paymentService');
  const originalGetStatus = saspay.getCheckoutStatus;
  saspay.getCheckoutStatus = async () => ({ status: 'FAILED' });

  try {
    const payment = await paymentService.getPaymentStatus(userId, paymentId);
    assert.equal(payment.status, 'failed');
    const subs = await subscriptionsOf(profile.id);
    assert.equal(subs.count, 0, 'un paiement échoué ne doit jamais activer un abonnement');

    const status = await api('/subscription/status', { token });
    assert.equal(status.json.data.state, 'trial', "l'essai reste intact après un échec");
  } finally {
    saspay.getCheckoutStatus = originalGetStatus;
  }
});
