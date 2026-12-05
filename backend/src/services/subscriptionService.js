const db = require('../config/db');
const ApiError = require('../utils/ApiError');
const { readAdminConfig } = require('../admin/config');
const { sendTelegram } = require('../admin/alerts');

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

async function createSubscription(userId, planId) {
  const profile = await requireProfileWithStatus(userId);
  // Si le profil est déjà en essai actif ou abonnement actif, on refuse.
  if (profile.subscription_status === 'active') {
    throw ApiError.conflict('SUBSCRIPTION_ALREADY_ACTIVE',
      'Vous avez déjà un abonnement actif');
  }
  if (profile.subscription_status === 'trial' && profile.trial_ends_at) {
    if (new Date(profile.trial_ends_at) > new Date()) {
      throw ApiError.conflict('TRIAL_STILL_ACTIVE',
        'Votre essai gratuit est toujours actif');
    }
    // Essai expiré → on le remplace par l'abonnement choisi.
  }

  const plan = await getPlan(planId);
  const now = new Date();
  const endsAt = new Date(now);
  endsAt.setMonth(endsAt.getMonth() + (plan.billing_period === 'yearly' ? 12 : 1));

  const { rows } = await db.query(
    `INSERT INTO enterprise_subscriptions
      (profile_id, plan_id, status, started_at, ends_at)
     VALUES ($1, $2, 'active', $3, $4)
     RETURNING *`,
    [profile.id, plan.id, now, endsAt],
  );

  // Mise à jour du statut du profil.
  await db.query(
    `UPDATE enterprise_profiles
       SET subscription_status = 'active',
         subscription_started_at = $1,
         subscription_ends_at = $2
     WHERE user_id = $3`,
    [now, endsAt, userId],
  );

  try {
    void sendTelegram(
      readAdminConfig(),
      `Nouvel abonnement MyBudget : ${profile.name || 'Entreprise'} — plan ${plan.name} (${plan.priceXof} XOF / ${plan.billingPeriod}).`,
    ).catch(() => {});
  } catch (_) { /* best-effort notification */ }

  return rows[0];
}

async function cancelSubscription(userId) {
  const profile = await requireProfileWithStatus(userId);
  const sub = await requireSubscription(profile.id);

  if (sub.status === 'canceled') {
    throw ApiError.conflict('ALREADY_CANCELED', 'L\'abonnement est déjà annulé');
  }

  const now = new Date();
  await db.query(
    `UPDATE enterprise_subscriptions
       SET status = 'canceled', cancelled_at = $1
     WHERE id = $2`,
    [now, sub.id],
  );

  // Si c'était un abonnement payant (pas essai), on repasse en 'none'.
  // Si c'était un essai, on repasse simplement en 'none'.
  const newStatus = sub.status === 'trial' ? 'none' : 'none';
  await db.query(
    `UPDATE enterprise_profiles
       SET subscription_status = $1,
         subscription_started_at = NULL,
         subscription_ends_at = NULL
     WHERE user_id = $2`,
    [newStatus, userId],
  );

  return { canceled: true };
}

// ---------------------------------------------------------------- gating

/**
 * Middleware de gating : vérifie que l'utilisateur a un accès pro valide.
 * - Si pas de profil → 409 ENTERPRISE_PROFILE_REQUIRED (déjà existant).
 * - Si en essai actif (trial) → 200, accès autorisé (essai de 14 j).
 * - Si essai expiré → 403 ENTERPRISE_SUBSCRIPTION_REQUIRED.
 * - Si abonnement actif → 200, accès autorisé.
 * - Si aucun des ci-dessus → 403.
 */
async function requireEnterpriseAccess(req, res, next) {
  try {
    const uid = req.uid; // mis par le middleware authenticate
    if (!uid) return next();

    const profile = await requireProfileWithStatus(uid);

    // Cas 1 : aucun état d'essai/abonnement → bloqué
    if (!profile.subscription_status) {
      return res.status(403).json({
        success: false,
        error: { code: 'ENTERPRISE_SUBSCRIPTION_REQUIRED',
          message: 'Abonnement requis. Configure un essai ou un plan.' },
      });
    }

    // Cas 2 : essai actif
    if (profile.subscription_status === 'trial') {
      if (profile.trial_ends_at && new Date(profile.trial_ends_at) <= new Date()) {
        // Essai expiré → repasser en none et bloquer
        await db.query(
          `UPDATE enterprise_profiles SET subscription_status = 'none'
           WHERE user_id = $1`,
          [uid],
        );
        return res.status(403).json({
          success: false,
          error: { code: 'ENTERPRISE_SUBSCRIPTION_REQUIRED',
            message: 'Essai expiré. Souscrivez un plan.' },
        });
      }
      // Essai toujours valide → autoriser
      return next();
    }

    // Cas 3 : abonnement actif
    if (profile.subscription_status === 'active') {
      return next();
    }

    // Cas 4 : tout autre état (canceled, expired) → bloqué
    return res.status(403).json({
      success: false,
      error: { code: 'ENTERPRISE_SUBSCRIPTION_REQUIRED',
        message: 'Abonnement requis. Configure un essai ou un plan.' },
    });

  } catch (error) {
    next(error);
  }
}

// ---------------------------------------------------------------- exports

module.exports = {
  listPlans,
  listActivePlans,
  getPlan,
  createSubscriptionPlan,
  updateSubscriptionPlan,
  deleteSubscriptionPlan,
  createSubscription,
  cancelSubscription,
  requireEnterpriseAccess,
  // Exported for focused unit coverage of the validation rules.
  subStatus,
  text,
  uuid,
};
