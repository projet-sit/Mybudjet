const db = require('../config/db');
const ApiError = require('../utils/ApiError');
const { evaluateAccess } = require('../services/subscriptionService');

async function resolveEnterpriseAccess(req, next, allowSetupOwner) {
  try {
    const { rows } = await db.query(
      `SELECT p.id AS profile_id, p.user_id AS owner_id,
              p.subscription_status, p.subscription_ends_at, p.trial_ends_at,
              COALESCE(c.permissions, ARRAY[]::text[]) AS permissions
         FROM enterprise_profiles p
         LEFT JOIN enterprise_collaborators c
           ON c.profile_id = p.id AND c.user_id = $1
          AND c.status = 'accepted'
        WHERE p.user_id = $1 OR c.user_id = $1
        ORDER BY (p.user_id = $1) DESC LIMIT 1`,
      [req.uid],
    );
    if (!rows[0]) {
      if (allowSetupOwner) {
        const { rows: owned } = await db.query('SELECT id FROM enterprise_profiles WHERE user_id = $1 LIMIT 1', [req.uid]);
        if (!owned[0]) {
          req.enterpriseProfileId = null;
          req.enterpriseIsOwner = true;
          req.enterprisePermissions = [];
          return next();
        }
      }
      throw ApiError.conflict('ENTERPRISE_PROFILE_REQUIRED', 'Complète d’abord le profil de ton entreprise');
    }
    req.enterpriseProfileId = rows[0].profile_id;
    req.enterpriseIsOwner = rows[0].owner_id === req.uid;
    req.enterprisePermissions = rows[0].permissions;

    // Le profil et les paramètres restent accessibles (allowSetupOwner), mais
    // les opérations métier exigent un essai ou un abonnement valide. Les
    // données ne sont jamais supprimées, l'accès est seulement bloqué.
    if (!allowSetupOwner) {
      const access = evaluateAccess(rows[0]);
      if (!access.allowed) {
        if (access.state === 'expired' && rows[0].subscription_status !== 'expired') {
          try {
            await db.query(
              "UPDATE enterprise_profiles SET subscription_status = 'expired', updated_at = now() WHERE id = $1",
              [rows[0].profile_id],
            );
          } catch (_) {
            // Best-effort : le blocage reste effectif même si l'update échoue.
          }
        }
        return next(new ApiError(
          403,
          'ENTERPRISE_SUBSCRIPTION_REQUIRED',
          'Abonnement requis ou expiré. Choisis une offre pour accéder à ton espace entreprise.',
        ));
      }
    }

    return next();
  } catch (error) {
    return next(error);
  }
}

function loadEnterpriseAccess(req, _res, next) {
  return resolveEnterpriseAccess(req, next, false);
}

function loadEnterpriseAccessOrSetupOwner(req, _res, next) {
  return resolveEnterpriseAccess(req, next, true);
}

function requireOwner({ allowMissingProfile = false } = {}) {
  return async (req, _res, next) => {
    try {
      const { rows } = await db.query('SELECT id FROM enterprise_profiles WHERE user_id = $1 LIMIT 1', [req.uid]);
      if (rows[0]) {
        req.enterpriseProfileId = rows[0].id;
        req.enterpriseIsOwner = true;
        req.enterprisePermissions = [];
        return next();
      }
      if (allowMissingProfile) return next();
      throw ApiError.forbidden('Cette action est réservée au propriétaire de l’entreprise');
    } catch (error) {
      return next(error);
    }
  };
}

function requirePermission(...required) {
  return (req, _res, next) => {
    if (req.enterpriseIsOwner || required.some((permission) => req.enterprisePermissions?.includes(permission))) return next();
    return next(ApiError.forbidden('Cette action n’est pas autorisée pour votre rôle entreprise'));
  };
}

function requireTransactionPermission(req, _res, next) {
  if (req.enterpriseIsOwner) return next();
  const permission = req.body?.type === 'income' ? 'addIncome' : 'addExpense';
  if (req.enterprisePermissions?.includes(permission) || req.enterprisePermissions?.includes('performOperations')) return next();
  return next(ApiError.forbidden('Vous ne pouvez pas ajouter ce type d’opération'));
}

module.exports = { loadEnterpriseAccess, loadEnterpriseAccessOrSetupOwner, requireOwner, requirePermission, requireTransactionPermission };
