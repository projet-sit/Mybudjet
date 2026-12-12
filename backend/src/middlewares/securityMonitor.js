const {
  sendSecurityAlert,
  sendBruteForceAlert,
  sendSuspiciousRequestAlert,
  sendAdminAccessAlert,
  isBot,
} = require('../admin/telegramAlerts');
const { readAdminConfig } = require('../admin/config');

// Stores en mémoire pour détecter les attaques en temps réel.
// En production multi-instance, ces données pourraient venir de Redis.
// Clé : IP, valeur : { attempts: number, firstAttempt: Date, lastAttempt: Date }
const failedAuthByIp = new Map();
// Clé : IP, valeur : { count: number, windowStart: Date }
const requestsByIp = new Map();

const WINDOW_MS = 5 * 60 * 1000; // 5 minutes
const BRUTE_FORCE_THRESHOLD = 10; // 10 échecs en 5 min
const SUSPICIOUS_REQUEST_THRESHOLD = 100; // 100 requêtes en 5 min depuis une IP

function now() { return new Date(); }

function cleanupMaps() {
  const t = now().getTime();
  for (const [ip, data] of failedAuthByIp.entries()) {
    if (t - data.lastAttempt.getTime() > WINDOW_MS) failedAuthByIp.delete(ip);
  }
  for (const [ip, data] of requestsByIp.entries()) {
    if (t - data.windowStart.getTime() > WINDOW_MS) requestsByIp.delete(ip);
  }
}
const cleanupTimer = setInterval(cleanupMaps, 60_000);
cleanupTimer.unref?.();

function normalizeIp(value) {
  return String(value || '').replace(/^::ffff:/i, '');
}

function looksLikeInjection(value) {
  if (typeof value !== 'string') return false;
  const lower = value.toLowerCase();
  const signals = [
    'select ', 'union ', 'drop ', 'insert ', 'delete ', 'update ',
    '<script', 'javascript:', 'onerror=', 'onload=', '../',
    'exec(', 'xp_', 'sp_', '1=1', '1=0', 'or ', 'and ', '--',
  ];
  return signals.some((s) => lower.includes(s));
}

function inspectBodyForInjection(body) {
  if (!body || typeof body !== 'object') return false;
  const str = JSON.stringify(body);
  return looksLikeInjection(str);
}

function inspectQueryForInjection(query) {
  if (!query || typeof query !== 'object') return false;
  const str = JSON.stringify(query);
  return looksLikeInjection(str);
}

async function securityMonitor(req, _res, next) {
  const config = readAdminConfig();
  const ip = normalizeIp(req.ip);
  const ua = String(req.get('user-agent') || '');
  const bot = isBot(ua);
  const path = String(req.originalUrl || '');
  const method = String(req.method || '');

  // Détection requêtes suspectes par volume
  const nowTs = now().getTime();
  let ipData = requestsByIp.get(ip);
  if (!ipData || nowTs - ipData.windowStart.getTime() > WINDOW_MS) {
    ipData = { count: 1, windowStart: now() };
    requestsByIp.set(ip, ipData);
  } else {
    ipData.count++;
    if (ipData.count > SUSPICIOUS_REQUEST_THRESHOLD && ipData.count % 50 === 0) {
      void sendSuspiciousRequestAlert(config, {
        type: 'Volume anormal de requêtes',
        path,
        method,
        ip,
        userAgent: ua,
        details: `${ipData.count} requêtes en 5 min depuis cette IP`,
        isBot: bot,
        date: now().toISOString(),
      }).catch(() => {});
    }
  }

  // Détection patterns d'injection dans le corps ou query
  if (method === 'POST' || method === 'PATCH' || method === 'PUT') {
    if (inspectBodyForInjection(req.body)) {
      void sendSuspiciousRequestAlert(config, {
        type: 'Tentative d’injection dans le corps',
        path,
        method,
        ip,
        userAgent: ua,
        details: 'Contenu contient des mots-clés SQL/XSS suspects',
        isBot: bot,
        date: now().toISOString(),
      }).catch(() => {});
    }
  }
  if (inspectQueryForInjection(req.query)) {
    void sendSuspiciousRequestAlert(config, {
      type: 'Tentative d’injection dans l’URL',
      path,
      method,
      ip,
      userAgent: ua,
      details: 'Query string contient des mots-clés suspects',
      isBot: bot,
      date: now().toISOString(),
    }).catch(() => {});
  }

  // Marque la requête pour détection d'échec d'authentification ensuite
  req._security = { ip, ua, bot, path, method };

  next();
}

async function recordAuthFailure(req, res, next) {
  // On intercepte les réponses 401/403 sur les routes d'authentification
  const origSend = res.send.bind(res);
  res.send = function (body) {
    try {
      const parsed = typeof body === 'string' ? JSON.parse(body) : body;
      if (res.statusCode === 401 || res.statusCode === 403) {
        const ip = req._security?.ip || normalizeIp(req.ip);
        const ua = req._security?.ua || String(req.get('user-agent') || '');
        const bot = req._security?.bot ?? isBot(ua);
        const path = req._security?.path || String(req.originalUrl || '');

        // Enregistrement pour force brute
        const data = failedAuthByIp.get(ip) || { attempts: 0, firstAttempt: now(), lastAttempt: now() };
        data.attempts++;
        data.lastAttempt = now();
        if (!data.firstAttempt) data.firstAttempt = now();
        failedAuthByIp.set(ip, data);

        // Alerte force brute si seuil dépassé
        if (data.attempts === BRUTE_FORCE_THRESHOLD) {
          void sendBruteForceAlert({
            target: path,
            attempts: data.attempts,
            windowMinutes: 5,
            ip,
            userAgent: ua,
            isBot: bot,
            date: now().toISOString(),
          }).catch(() => {});
        }

        // Alerte sécurité pour chaque échec (compte inconnu ou mot de passe)
        void sendSecurityAlert({
          type: 'Échec d’authentification',
          details: `Code ${res.statusCode} sur ${path}`,
          account: 'inconnu',
          ip,
          userAgent: ua,
          isBot: bot,
          location: '—',
          date: now().toISOString(),
        }).catch(() => {});
      }
    } catch (_) {
      // Ignore les erreurs de parsing
    }
    return origSend(body);
  };
  next();
}

module.exports = { securityMonitor, recordAuthFailure, failedAuthByIp };
