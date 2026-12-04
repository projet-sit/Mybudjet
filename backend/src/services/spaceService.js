const db = require('../config/db');
const ApiError = require('../utils/ApiError');

/**
 * Espaces d'un utilisateur : personnel et/ou entreprise.
 * - personnel : toujours disponible (espace historique de MyBudjet).
 * - entreprise : disponible dès la création du profil professionnel.
 *
 * Le choix est persisté côté serveur (users.last_space) pour être retrouvé
 * sur un nouvel appareil ou après réinstallation. L'essai gratuit de
 * 14 jours est créé à la première sauvegarde du profil entreprise.
 */
const SPACES = new Set(['personal', 'enterprise']);
const TRIAL_DAYS = 14;

function trialDto(row) {
  if (!row.trial_ends_at) return null;
  const ends = new Date(row.trial_ends_at).getTime();
  const started = row.trial_started_at ? new Date(row.trial_started_at).getTime() : ends;
  const msLeft = Math.max(0, ends - Date.now());
  return {
    startedAt: new Date(started).toISOString(),
    endsAt: new Date(ends).toISOString(),
    daysLeft: Math.ceil(msLeft / (24 * 60 * 60 * 1000)),
    active: ends > Date.now(),
  };
}

async function list(uid) {
  const { rows } = await db.query(
    `SELECT u.last_space,
            p.id AS profile_id,
            p.name AS profile_name,
            p.admin_status AS profile_status,
            p.trial_started_at,
            p.trial_ends_at,
            p.subscription_status
     FROM users u
     LEFT JOIN enterprise_profiles p ON p.user_id = u.id
     WHERE u.id = $1
     LIMIT 1`,
    [uid]
  );
  const row = rows[0];
  if (!row) throw ApiError.notFound('Utilisateur introuvable');

  const hasEnterprise = Boolean(row.profile_id);
  const trial = trialDto(row);
  let enterpriseState = 'none'; // none | trial | subscribed | expired
  if (hasEnterprise) {
    if (row.subscription_status === 'active') enterpriseState = 'subscribed';
    else if (trial && trial.active) enterpriseState = 'trial';
    else enterpriseState = 'expired';
  }

  return {
    lastSpace: row.last_space || null,
    spaces: [
      { type: 'personal', enabled: true, configured: true },
      {
        type: 'enterprise',
        enabled: hasEnterprise,
        configured: hasEnterprise,
        profileName: row.profile_name || null,
        state: enterpriseState,
        trial,
      },
    ],
  };
}

async function select(uid, space) {
  if (!SPACES.has(space)) {
    throw ApiError.validation('Espace invalide', { field: 'space' });
  }
  // « enterprise » peut être choisi avant la configuration : l'utilisateur
  // est alors redirigé vers le formulaire de création, son choix est déjà mémorisé.
  await db.query('UPDATE users SET last_space = $1, updated_at = now() WHERE id = $2', [space, uid]);
  return list(uid);
}

module.exports = { list, select, TRIAL_DAYS };
