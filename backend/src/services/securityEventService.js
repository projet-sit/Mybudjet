const { isIP } = require('node:net');
const crypto = require('node:crypto');
const db = require('../config/db');
const env = require('../config/env');
const { readSecurityConfig } = require('../admin/config');

const LEVELS = new Set(['INFORMATION', 'WARNING', 'HIGH', 'CRITICAL']);
const DETAIL_KEYS = new Set(['attempts', 'windowMinutes', 'blockMinutes', 'routeClass', 'detector', 'botClassification', 'newIp', 'authMethod', 'statusCode', 'requestCount']);
const EVENT_LABELS = {
  new_login: 'Nouvelle connexion', unusual_login: 'Connexion inhabituelle',
  authentication_failed: 'Échec d’authentification', brute_force: 'Attaque par force brute',
  automated_activity: 'Activité automatisée', injection_probe: 'Tentative d’injection',
  path_traversal: 'Exploration de chemin', access_denied: 'Accès non autorisé',
  rate_limited: 'Limitation de requêtes', financial_read: 'Consultation financière', financial_write: 'Opération financière',
  suspicious_financial_activity: 'Activité financière suspecte', admin_permission_change: 'Modification de permission',
  backend_error: 'Erreur critique du backend', notification_delivery_failed: 'Échec de livraison d’alerte',
  financial_delete: 'Suppression de donnée financière', account_sensitive_change: 'Modification sensible du compte',
  session_changed: 'Changement de session',
  credential_stuffing: 'Credential stuffing', protection_failed: 'Protection non confirmée', manual_ip_block: 'Blocage manuel', manual_unblock: 'Déblocage manuel',
};

function safeText(value, max = 512) {
  return String(value ?? '').replace(/[\r\n\0<>]/g, ' ').slice(0, max);
}

function safePath(value) {
  const path = safeText(value, 256).split('?')[0];
  return path.startsWith('/') ? path : '/';
}

function sanitizeDetails(details = {}) {
  if (!details || typeof details !== 'object' || Array.isArray(details)) return {};
  const result = {};
  for (const [key, value] of Object.entries(details)) {
    if (!DETAIL_KEYS.has(key)) continue;
    if (typeof value === 'boolean' || (typeof value === 'number' && Number.isFinite(value))) result[key] = value;
    else if (typeof value === 'string') result[key] = safeText(value, 64);
  }
  return result;
}

function fingerprintAccount(identifier) {
  const normalized = String(identifier || '').trim().toLowerCase();
  if (!normalized || normalized.length > 254) return null;
  return crypto.createHmac('sha256', env.jwt.secret).update(`security-account:${normalized}`).digest('hex');
}

function recipients(config) {
  if (Array.isArray(config.telegramAdminChatIds)) return config.telegramAdminChatIds.map(String).filter(Boolean);
  return [];
}

function formatSecurityAlert(event) {
  const severity = LEVELS.has(event.severity) ? event.severity : 'WARNING';
  const details = sanitizeDetails(event.details);
  const occurredAt = new Date(event.occurredAt || Date.now());
  const lines = [
    `ALERTE DE SÉCURITÉ — ${severity}`,
    'MES BUDGETS SECURITY MONITOR',
    `Type : ${EVENT_LABELS[event.type] || safeText(event.type, 64) || 'Événement de sécurité'}`,
    `Utilisateur : ${event.userId || 'non identifié'}`,
    `IP : ${event.ip || 'indisponible'}`,
    `Localisation : ${event.country || 'indisponible'}`,
    `Route : ${safePath(event.path)}`,
    `Statut : ${event.outcome || 'observé'}`,
    `Heure : ${Number.isNaN(occurredAt.getTime()) ? 'indisponible' : occurredAt.toISOString()}`,
  ];
  if (details.attempts !== undefined) lines.push(`Tentatives : ${details.attempts}${details.windowMinutes ? ` en ${details.windowMinutes} min` : ''}`);
  if (details.blockMinutes !== undefined) lines.push(`Blocage temporaire : ${details.blockMinutes} min`);
  if (details.botClassification) lines.push(`Automatisation : ${details.botClassification}`);
  if (details.authMethod) lines.push(`Méthode : ${safeText(details.authMethod, 32)}`);
  if (event.userAgent) lines.push(`Appareil : ${safeText(event.userAgent, 180)}`);
  // Never include request bodies, query strings, tokens, passwords, or finance values.
  return lines.join('\n').slice(0, 3500);
}

async function recordSecurityEvent(input, options = {}) {
  const config = options.config || readSecurityConfig();
  const occurredAt = options.now || new Date();
  const ip = safeText(input.ip, 64);
  const country = /^[A-Za-z]{2}$/.test(String(input.country || '')) ? String(input.country).toUpperCase() : null;
  const severity = LEVELS.has(input.severity) ? input.severity : 'INFORMATION';
  const type = safeText(input.type || 'security_event', 64);
  const details = sanitizeDetails(input.details);
  const userId = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(String(input.userId || '')) ? input.userId : null;
  const shouldNotify = input.notify === true || ['WARNING', 'HIGH', 'CRITICAL'].includes(severity) || type === 'new_login';
  const message = shouldNotify
    ? formatSecurityAlert({ ...input, type, severity, userId, ip: isIP(ip) ? ip : '', country, details, occurredAt })
    : null;
  const id = await db.withTransaction(async (tx) => {
    const inserted = await tx.query(
      `INSERT INTO security_events
        (event_type,severity,source,user_id,account_fingerprint,ip_address,country_code,user_agent,http_method,route_path,http_status,outcome,details,occurred_at)
       VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13::jsonb,$14) RETURNING id`,
      [type, severity, safeText(input.source || 'api', 32), userId,
      /^[a-f0-9]{64}$/i.test(String(input.accountFingerprint || '')) ? input.accountFingerprint : null,
      isIP(ip) ? ip : '', country, safeText(input.userAgent, 512), safeText(input.method, 12), safePath(input.path),
      Number.isInteger(input.status) && input.status >= 100 && input.status <= 599 ? input.status : null,
        safeText(input.outcome || 'observed', 24), JSON.stringify(details), occurredAt]
    );
    const eventId = inserted.rows[0]?.id;
    if (eventId && shouldNotify) {
      for (const chatId of recipients(config)) {
        await tx.query(
          `INSERT INTO security_alert_outbox(event_id,destination_chat_id,message)
           VALUES($1,$2,$3) ON CONFLICT(event_id,destination_chat_id) DO NOTHING`,
          [eventId, chatId, message]
        );
      }
    }
    return eventId;
  });
  if (!id) return { id: null };
  return { id };
}

module.exports = { recordSecurityEvent, formatSecurityAlert, sanitizeDetails, safePath, fingerprintAccount };
