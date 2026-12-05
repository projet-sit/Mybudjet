const db = require('../config/db');
const ApiError = require('../utils/ApiError');

/**
 * Gestion des plans d'abonnement (SESACO / abonnements payants).
 * - Les plans sont définis une fois côté admin (table subscription_plans).
 * - Chaque profil d'entreprise peut avoir un abonnement actif, en essai ou expiré.
 * - Le gating essai expiré : si trial_ends_at est passé et que status ≠ 'active',
 *   l'accès pro est bloqué (renvoi 403 ENTERPRISE_SUBSCRIPTION_REQUIRED).
 */

const TYPES = new Set(['trial', 'active', 'canceled', 'expired']);

function text(value, max, field, required = false) {
  const result = String(value ?? '').trim();
  if (required && !result) throw ApiError.validation(`${field} est requis`);
  if (result.length > max) throw ApiError.validation(`${field} est trop long`);
  return result;
}

function uuid(value, field) {
  const result = String(value ?? '');
  const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
  if (!UUID_RE.test(result)) throw ApiError.validation(`${field} est invalide`);
  return result;
}

function subStatus(value) {
  const result = String(value ?? '');
  if (!TYPES.has(result)) throw ApiError.validation(
    "Status invalide ('trial'|'active'|'canceled'|'expired')"
  );
  return result;
}

// ---------------------------------------------------------------- plans

async function listPlans() {
  const { rows } = await db.query('SELECT * FROM subscription_plans WHERE is_active = true');
  return rows;
}

function planDto(row) {
  return {
    id: row.id,
    name: row.name,
    description: row.description,
    priceXof: Number(row.price_xof),
    billingPeriod: row.billing_period,
    features: row.features || [],
    isActive: row.is_active,
  };
}

// ---------------------------------------------------------------- abonnements

/** Profil d'entreprise avec état d'essai / abonnement. */
async function requireProfileWithStatus(userId, client = db) {
  const { rows } = await client.query(
    `SELECT * FROM enterprise_profiles WHERE user_id = $1`,
    [userId],
  );
  if (!rows[0]) {
    throw ApiError.conflict('ENTERPRISE_PROFILE_REQUIRED',
      "Complète d'abord le profil de ton entreprise");
  }
  return rows[0];
}

/** Abonnement du profil (404 s'il n'existe pas). */
async function requireSubscription(profileId, client = db) {
  const { rows } = await client.query(
    `SELECT * FROM enterprise_subscriptions WHERE profile_id = $1`,
    [profileId],
  );
  if (!rows[0]) throw ApiError.notFound('Aucun abonnement trouvé');
  return rows[0];
}

/** Vérifie que l'essai n'est pas expiré ; 403 si la période est écoulée. */
async function checkTrialExpiry(profile) {
  if (profile.subscription_status !== 'trial') return null;
  if (!profile.trial_ends_at) return null;
  if (new Date(profile.trial_ends_at) > new Date()) return null; // encore actif
  // Essai écoulé → bascule en 'none' côté service (voir gating).
  return 'expired';
}

// ---------------------------------------------------------------- plans (lecture)

async function getPlan(id) {
  const { rows } = await db.query(
    'SELECT * FROM subscription_plans WHERE id = $1',
    [id],
  );
  if (!rows[0]) throw ApiError.notFound('Plan introuvable');
  return planDto(rows[0]);
}

async function listActivePlans() {
  const { rows } = await db.query(
    'SELECT * FROM subscription_plans WHERE is_active = true ORDER BY price_xof ASC',
  );
  return rows.map(planDto);
}

/**
 * Liste complète des plans pour l'administration : inclut les plans désactivés
 * afin qu'ils restent visibles et puissent être réactivés. Les tarifs sont des
 * entiers XOF, jamais des flottants.
 */
async function listAllPlans() {
  const { rows } = await db.query(
    'SELECT * FROM subscription_plans ORDER BY price_xof ASC, created_at ASC',
  );
  return rows.map(planDto);
}

async function createSubscriptionPlan({ name, description = '', price_xof, billing_period = 'monthly', features = [] }) {
  const cleanName = text(name, 80, 'name', true);
  const cleanDescription = text(description, 1000, 'description', false);
  const price = Number(price_xof);
  if (!Number.isFinite(price) || !Number.isInteger(price) || price < 0) {
    throw ApiError.validation('price_xof doit être un entier positif ou nul');
  }
  if (!['monthly', 'yearly'].includes(billing_period)) {
    throw ApiError.validation("billing_period doit être 'monthly' ou 'yearly'");
  }
  const cleanFeatures = Array.isArray(features) ? features.slice(0, 50).map((f) => String(f)) : [];
  const { rows } = await db.query(
    `INSERT INTO subscription_plans (name, description, price_xof, billing_period, features, is_active)
     VALUES ($1, $2, $3, $4, $5::jsonb, true)
     RETURNING *`,
    [cleanName, cleanDescription, price, billing_period, JSON.stringify(cleanFeatures)],
  );
  return planDto(rows[0]);
}

async function updateSubscriptionPlan(id, { name, description, price_xof, billing_period, features, is_active }) {
  const planId = uuid(id, 'planId');
  const existing = await getPlan(planId);
  const cleanName = name !== undefined ? text(name, 80, 'name', true) : existing.name;
  const cleanDescription = description !== undefined ? text(description, 1000, 'description', false) : existing.description;
  const price = price_xof !== undefined && !Number.isNaN(Number(price_xof)) ? Number(price_xof) : existing.priceXof;
  if (!Number.isFinite(price) || !Number.isInteger(price) || price < 0) {
    throw ApiError.validation('price_xof doit être un entier positif ou nul');
  }
  const period = billing_period !== undefined ? billing_period : existing.billingPeriod;
  if (!['monthly', 'yearly'].includes(period)) {
    throw ApiError.validation("billing_period doit être 'monthly' ou 'yearly'");
  }
  const cleanFeatures = features !== undefined
    ? (Array.isArray(features) ? features.slice(0, 50).map((f) => String(f)) : [])
    : existing.features;
  const active = is_active !== undefined ? Boolean(is_active) : existing.isActive;
  const { rows } = await db.query(
    `UPDATE subscription_plans
       SET name = $2, description = $3, price_xof = $4, billing_period = $5, features = $6::jsonb, is_active = $7, updated_at = now()
     WHERE id = $1
     RETURNING *`,
    [planId, cleanName, cleanDescription, price, period, JSON.stringify(cleanFeatures), active],
  );
  return planDto(rows[0]);
}

async function deleteSubscriptionPlan(id) {
  const planId = uuid(id, 'planId');
  const { rowCount } = await db.query(
    'UPDATE subscription_plans SET is_active = false, updated_at = now() WHERE id = $1',
    [planId],
  );
  if (rowCount === 0) throw ApiError.notFound('Plan introuvable');
  return true;
}

// ---------------------------------------------------------------- abonnements

/**
 * Démarre le paiement d'un plan. Aucun abonnement n'est activé ici : on crée
 * une session de checkout SasPay (ou une activation directe si le plan est
 * gratuit). L'activation réelle se fait dans paymentService après vérification
 * serveur fiable.
 */
async function createSubscription(userId, planId, options = {}) {
  // Import paresseux pour éviter un cycle subscriptionService <-> paymentService.
  const paymentService = require('./paymentService');
  return paymentService.createSubscriptionCheckout(userId, planId, options);
}

function trialDto(profile) {
  if (!profile?.trial_ends_at) return null;
  const ends = new Date(profile.trial_ends_at).getTime();
  const started = profile.trial_started_at ? new Date(profile.trial_started_at).getTime() : ends;
  const msLeft = Math.max(0, ends - Date.now());
  return {
    startedAt: new Date(started).toISOString(),
    endsAt: new Date(ends).toISOString(),
    daysLeft: Math.ceil(msLeft / (24 * 60 * 60 * 1000)),
    active: ends > Date.now(),
  };
}

/**
 * État complet de l'abonnement d'un utilisateur (essai, abonnement payant,
 * échéance, plan courant). Les données ne sont jamais supprimées : un essai
 * expiré conserve ses dates et l'historique des paiements.
 */
async function getStatus(userId) {
  const profile = await requireProfileWithStatus(userId);
  const trial = trialDto(profile);

  const { rows: subscriptionRows } = await db.query(
    `SELECT * FROM enterprise_subscriptions
      WHERE profile_id = $1
      ORDER BY created_at DESC
      LIMIT 1`,
    [profile.id],
  );
  const subscription = subscriptionRows[0] || null;

  let plan = null;
  if (subscription) {
    const { rows: planRows } = await db.query(
      'SELECT * FROM subscription_plans WHERE id = $1',
      [subscription.plan_id],
    );
    if (planRows[0]) plan = planDto(planRows[0]);
  }

  const now = Date.now();
  const endsAtMs = profile.subscription_ends_at
    ? new Date(profile.subscription_ends_at).getTime()
    : null;
  const trialActive = Boolean(trial?.active);
  const paidActive = profile.subscription_status === 'active'
    && (endsAtMs === null || endsAtMs > now);
  const canceledButRunning = profile.subscription_status === 'canceled'
    && endsAtMs !== null && endsAtMs > now;

  let state = 'none';
  if (paidActive || canceledButRunning) state = 'subscribed';
  else if (profile.subscription_status === 'trial' && trialActive) state = 'trial';
  else if (trial || subscription) state = 'expired';
  if (profile.subscription_status === 'active' && endsAtMs !== null && endsAtMs <= now) {
    state = 'expired';
  }

  return {
    state,
    subscriptionStatus: profile.subscription_status || 'none',
    allowed: state === 'trial' || state === 'subscribed',
    trial,
    subscription: subscription
      ? {
          id: subscription.id,
          status: subscription.status,
          startedAt: subscription.started_at,
          endsAt: subscription.ends_at,
          cancelledAt: subscription.cancelled_at || null,
          paymentReference: subscription.payment_reference || null,
        }
      : null,
    plan,
  };
}

async function cancelSubscription(userId) {
  const profile = await requireProfileWithStatus(userId);
  const { rows } = await db.query(
    `SELECT * FROM enterprise_subscriptions
      WHERE profile_id = $1
      ORDER BY created_at DESC
      LIMIT 1`,
    [profile.id],
  );
  const sub = rows[0] || null;

  if (sub && sub.status === 'canceled') {
    throw ApiError.conflict('ALREADY_CANCELED', "L'abonnement est déjà annulé");
  }
  if (!sub && profile.subscription_status !== 'trial') {
    throw ApiError.notFound('Aucun abonnement trouvé');
  }

  const now = new Date();
  if (sub) {
    await db.query(
      `UPDATE enterprise_subscriptions
         SET status = 'canceled', cancelled_at = $1, updated_at = now()
       WHERE id = $2`,
      [now, sub.id],
    );
  }

  // L'accès reste ouvert jusqu'à la fin de la période déjà payée (ou de
  // l'essai). Aucune donnée n'est supprimée, l'historique est conservé.
  await db.query(
    `UPDATE enterprise_profiles
        SET subscription_status = 'canceled',
            subscription_ends_at = COALESCE(subscription_ends_at, trial_ends_at),
            updated_at = now()
      WHERE user_id = $1`,
    [userId],
  );

  return { canceled: true, accessUntil: sub?.ends_at || profile.trial_ends_at || null };
}

// ---------------------------------------------------------------- gating

/**
 * Évalue l'accès pro à partir d'un profil (pur, sans I/O) — utilisé par le
 * middleware des routes enterprise et par requireEnterpriseAccess.
 */
function evaluateAccess(profile, now = Date.now()) {
  if (!profile) return { allowed: false, state: 'none' };
  const endsAtMs = profile.subscription_ends_at
    ? new Date(profile.subscription_ends_at).getTime()
    : null;
  const trialEndsMs = profile.trial_ends_at
    ? new Date(profile.trial_ends_at).getTime()
    : null;

  if (profile.subscription_status === 'active') {
    if (endsAtMs !== null && endsAtMs <= now) return { allowed: false, state: 'expired' };
    return { allowed: true, state: 'subscribed' };
  }
  if (profile.subscription_status === 'canceled' && endsAtMs !== null && endsAtMs > now) {
    return { allowed: true, state: 'subscribed' };
  }
  if (profile.subscription_status === 'trial' && trialEndsMs !== null && trialEndsMs > now) {
    return { allowed: true, state: 'trial' };
  }
  if (profile.subscription_status === 'trial') return { allowed: false, state: 'expired' };
  return { allowed: false, state: profile.subscription_status || 'none' };
}

/**
 * Middleware de gating : vérifie que l'utilisateur a un accès pro valide.
 * - Pas de profil → 409 ENTERPRISE_PROFILE_REQUIRED (comportement existant).
 * - Essai actif → 200.
 * - Abonnement payant actif (ou annulé mais encore dans la période payée) → 200.
 * - Essai/abonnement expiré → 403 ENTERPRISE_SUBSCRIPTION_REQUIRED.
 *
 * Le gating ne supprime jamais aucune donnée : il bloque seulement les
 * opérations métier. Le profil et l'historique restent consultables via les
 * routes de statut/paramètres.
 */
async function requireEnterpriseAccess(req, res, next) {
  try {
    const uid = req.uid; // mis par le middleware authenticate
    if (!uid) return next();

    const profile = req.enterpriseProfileId
      ? (await db.query('SELECT * FROM enterprise_profiles WHERE id = $1', [req.enterpriseProfileId])).rows[0]
      : await requireProfileWithStatus(uid);
    if (!profile) {
      throw ApiError.conflict(
        'ENTERPRISE_PROFILE_REQUIRED',
        "Complète d'abord le profil de ton entreprise",
      );
    }

    const access = evaluateAccess(profile);
    if (access.allowed) return next();

    if (access.state === 'expired' && profile.subscription_status !== 'expired') {
      await db.query(
        "UPDATE enterprise_profiles SET subscription_status = 'expired', updated_at = now() WHERE id = $1",
        [profile.id],
      );
    }

    return res.status(403).json({
      success: false,
      error: {
        code: 'ENTERPRISE_SUBSCRIPTION_REQUIRED',
        message: profile.subscription_status === 'trial'
          ? 'Essai expiré. Choisis une offre pour continuer.'
          : 'Abonnement requis ou expiré. Choisis une offre pour accéder à ton espace entreprise.',
      },
    });
  } catch (error) {
    next(error);
  }
}

// ---------------------------------------------------------------- exports

module.exports = {
  listPlans,
  listActivePlans,
  listAllPlans,
  getPlan,
  createSubscriptionPlan,
  updateSubscriptionPlan,
  deleteSubscriptionPlan,
  createSubscription,
  cancelSubscription,
  getStatus,
  evaluateAccess,
  requireProfileWithStatus,
  requireEnterpriseAccess,
  // Exported for focused unit coverage of the validation rules.
  subStatus,
  text,
  uuid,
};
