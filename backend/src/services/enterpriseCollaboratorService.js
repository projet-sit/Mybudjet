const db = require('../config/db');
const ApiError = require('../utils/ApiError');
const emailDelivery = require('./emailDeliveryService');

const PERMISSIONS = new Set([
  'viewFinances', 'addExpense', 'addIncome', 'createInvoice',
  'viewTransactions', 'performOperations', 'viewReports', 'manageUsers',
]);
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function normalizePermissions(input) {
  const raw = Array.isArray(input) ? input : input ? [input] : ['viewFinances'];
  const values = [...new Set(raw.map((item) => String(item)))];
  if (!values.length || values.some((permission) => !PERMISSIONS.has(permission))) {
    throw ApiError.validation('Une ou plusieurs permissions sont invalides');
  }
  return values;
}

function dto(row) {
  const expired = row.status === 'pending' && new Date(row.expires_at) <= new Date();
  return {
    id: row.id,
    profileId: row.profile_id,
    profileName: row.profile_name,
    inviterName: row.inviter_name || null,
    name: row.name,
    email: row.email,
    permissions: row.permissions || ['viewFinances'],
    status: expired ? 'expired' : row.status,
    invitedAt: new Date(row.invited_at).toISOString(),
    expiresAt: new Date(row.expires_at).toISOString(),
    acceptedAt: row.accepted_at ? new Date(row.accepted_at).toISOString() : null,
  };
}

function cleanText(value, max, field) {
  const text = String(value ?? '').trim();
  if (!text || text.length > max) throw ApiError.validation(`${field} est requis (maximum ${max} caractères)`);
  return text;
}

async function list(profileId) {
  const { rows } = await db.query(
    `SELECT c.*, p.name AS profile_name, iu.display_name AS inviter_name
       FROM enterprise_collaborators c
       JOIN enterprise_profiles p ON p.id = c.profile_id
       LEFT JOIN users iu ON iu.id = c.invited_by
      WHERE c.profile_id = $1
      ORDER BY CASE c.status WHEN 'pending' THEN 0 WHEN 'accepted' THEN 1 ELSE 2 END,
               c.invited_at DESC`,
    [profileId],
  );
  return rows.map(dto);
}

async function invite(profileId, inviterId, input = {}) {
  const name = cleanText(input.name, 100, 'Nom');
  const email = cleanText(input.email, 254, 'Adresse e-mail').toLowerCase();
  const permissions = normalizePermissions(input.permissions ?? input.permission);
  if (!EMAIL_RE.test(email)) throw ApiError.validation('Adresse e-mail invalide');
  const { rows: inviterRows } = await db.query(
      `SELECT u.email AS owner_email, iu.email AS inviter_email, iu.display_name AS inviter_name, p.name AS profile_name
       FROM enterprise_profiles p JOIN users u ON u.id = p.user_id JOIN users iu ON iu.id = $2
      WHERE p.id = $1 AND p.user_id = $2`,
    [profileId, inviterId],
  );
  // The caller may be an authorized manager; profileId is resolved by middleware.
  const { rows: profileRows } = inviterRows.length
    ? { rows: inviterRows }
    : await db.query(
        `SELECT u.email AS owner_email, iu.email AS inviter_email, iu.display_name AS inviter_name, p.name AS profile_name
           FROM enterprise_profiles p JOIN users u ON u.id = p.user_id JOIN users iu ON iu.id = $2
          WHERE p.id = $1`,
        [profileId, inviterId],
      );
  const profile = profileRows[0];
  if (!profile) throw ApiError.notFound('Entreprise introuvable');
  if ([profile.owner_email, profile.inviter_email].some((value) => value?.toLowerCase() === email)) {
    throw ApiError.conflict('COLLABORATOR_SELF_INVITE', 'Le propriétaire ne peut pas s’inviter lui-même');
  }

  const collaborator = await db.withTransaction(async (client) => {
    await client.query('SELECT id FROM enterprise_profiles WHERE id = $1 FOR UPDATE', [profileId]);
    const existing = await client.query(
      `SELECT * FROM enterprise_collaborators
        WHERE profile_id = $1 AND lower(email) = $2 FOR UPDATE`,
      [profileId, email],
    );
    let result;
    if (existing.rows[0]) {
      const previous = existing.rows[0];
      if (previous.status === 'accepted') {
        throw ApiError.conflict('COLLABORATOR_EXISTS', 'Cette personne est déjà collaboratrice');
      }
      result = await client.query(
        `UPDATE enterprise_collaborators
            SET invited_by = $2, user_id = NULL, name = $3, permissions = $4,
                status = 'pending', invited_at = now(), expires_at = now() + interval '7 days',
                accepted_at = NULL, updated_at = now()
          WHERE id = $1 RETURNING *`,
        [previous.id, inviterId, name, permissions],
      );
    } else {
      result = await client.query(
        `INSERT INTO enterprise_collaborators
          (profile_id, invited_by, name, email, permissions)
         VALUES ($1, $2, $3, $4, $5) RETURNING *`,
        [profileId, inviterId, name, email, permissions],
      );
    }
    return result.rows[0];
  });

  try {
    await emailDelivery.sendEnterpriseInvitation({
      email,
      name,
      companyName: profile.profile_name,
      inviterName: profile.inviter_name,
      expiresDays: 7,
    });
  } catch (error) {
    await db.query(
      `UPDATE enterprise_collaborators SET status = 'revoked', updated_at = now()
        WHERE id = $1 AND status = 'pending'`,
      [collaborator.id],
    );
    throw error;
  }
  return dto({ ...collaborator, profile_name: profile.profile_name, inviter_name: profile.inviter_name });
}

async function updatePermissions(profileId, id, input = {}) {
  const permissions = normalizePermissions(input.permissions);
  const { rows } = await db.query(
    `UPDATE enterprise_collaborators
        SET permissions = $3, updated_at = now()
      WHERE id = $1 AND profile_id = $2 AND status IN ('pending', 'accepted')
      RETURNING *`,
    [id, profileId, permissions],
  );
  if (!rows[0]) throw ApiError.notFound('Collaborateur introuvable');
  return dto(rows[0]);
}

async function revoke(profileId, id) {
  const { rows } = await db.query(
    `UPDATE enterprise_collaborators
        SET status = 'revoked', user_id = NULL, updated_at = now()
      WHERE id = $1 AND profile_id = $2 AND status IN ('pending', 'accepted')
      RETURNING id`,
    [id, profileId],
  );
  if (!rows[0]) throw ApiError.notFound('Collaborateur introuvable');
  return { revoked: true };
}

async function myInvitations(userId) {
  const { rows } = await db.query(
    `SELECT c.*, p.name AS profile_name, iu.display_name AS inviter_name
       FROM enterprise_collaborators c
       JOIN enterprise_profiles p ON p.id = c.profile_id
       LEFT JOIN users iu ON iu.id = c.invited_by
       JOIN users u ON u.id = $1
      WHERE lower(c.email) = lower(u.email) AND c.status = 'pending'
        AND c.expires_at > now()
      ORDER BY c.invited_at DESC`,
    [userId],
  );
  return rows.map(dto);
}

async function respondToInvitation(userId, id, accept) {
  return db.withTransaction(async (client) => {
    const { rows: userRows } = await client.query(
      'SELECT email, email_verified FROM users WHERE id = $1 FOR UPDATE',
      [userId],
    );
    const user = userRows[0];
    if (!user || !user.email_verified) throw ApiError.forbidden('Vérifie ton adresse e-mail avant d’accepter une invitation');
    const { rows } = await client.query(
      `SELECT c.*, p.name AS profile_name, iu.display_name AS inviter_name
         FROM enterprise_collaborators c
         JOIN enterprise_profiles p ON p.id = c.profile_id
         LEFT JOIN users iu ON iu.id = c.invited_by
        WHERE c.id = $1 AND lower(c.email) = lower($2)
        FOR UPDATE OF c`,
      [id, user.email],
    );
    const invitation = rows[0];
    if (!invitation || invitation.status !== 'pending' || new Date(invitation.expires_at) <= new Date()) {
      throw ApiError.notFound('Invitation introuvable ou expirée');
    }
    const status = accept ? 'accepted' : 'declined';
    const { rows: updated } = await client.query(
      `UPDATE enterprise_collaborators
          SET status = $2, user_id = CASE WHEN $2 = 'accepted' THEN $3 ELSE NULL END,
              accepted_at = CASE WHEN $2 = 'accepted' THEN now() ELSE NULL END,
              updated_at = now()
        WHERE id = $1 RETURNING *`,
      [id, status, userId],
    );
    return dto({ ...updated[0], profile_name: invitation.profile_name, inviter_name: invitation.inviter_name });
  });
}

module.exports = { list, invite, updatePermissions, revoke, myInvitations, respondToInvitation, normalizePermissions };
