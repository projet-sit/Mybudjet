const https = require('node:https');
const { isIP } = require('node:net');

function formatFrDate(iso) {
  if (!iso) return '—';
  return new Date(iso).toLocaleString('fr-FR', {
    timeZone: 'Africa/Porto-Novo',
    weekday: 'short',
    year: 'numeric',
    month: 'numeric',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
  });
}

function maskIp(ip) {
  if (!ip) return '—';
  const s = String(ip).replace(/^::ffff:/, '');
  const parts = s.split('.');
  if (parts.length === 4) {
    return `${parts[0]}.${parts[1]}.${parts[2]}.xxx`;
  }
  return s.slice(0, 24) + '…';
}

function escapeHtml(text) {
  if (typeof text !== 'string') return String(text ?? '—');
  return text
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .slice(0, 300);
}

function parseUserAgent(userAgent = '') {
  const ua = String(userAgent).slice(0, 512);
  const lower = ua.toLowerCase();
  const os = lower.includes('android') ? 'Android'
    : /iphone|ipad|ipod/.test(lower) ? 'iOS'
      : lower.includes('windows') ? 'Windows'
        : /mac os|macintosh/.test(lower) ? 'macOS'
          : lower.includes('linux') ? 'Linux' : 'Indisponible';
  let model = null;
  if (os === 'Android') {
    model = ua.match(/Android[^;)]*;\s*([^;)]+?)(?:\s+Build\/[^;)]+)?[;)]/i)?.[1]?.trim();
    if (model && /^(?:wv|mobile|tablet|linux|arm|x86|en-us)$/i.test(model)) model = null;
  } else if (/iPhone/i.test(ua)) {
    const detected = ua.match(/\biPhone\s+(\d+(?:,\d+)?)/i);
    model = detected ? `iPhone ${detected[1]}` : 'iPhone';
  }
  else if (/iPad/i.test(ua)) model = 'iPad';
  const browser = /Edg\//.test(ua) ? 'Microsoft Edge'
    : /OPR\//.test(ua) ? 'Opera'
      : /Chrome\//.test(ua) ? 'Chrome'
        : /Firefox\//.test(ua) ? 'Firefox'
          : /Safari\//.test(ua) ? 'Safari'
            : /MyBudget\//.test(ua) ? 'Application Mes Budgets' : 'Indisponible';
  const platform = /ipad|tablet/i.test(lower) ? 'Tablette'
    : /mobile|iphone|android/i.test(lower) ? 'Mobile' : ua ? 'Ordinateur' : 'Indisponible';
  return { os, browser, platform, model };
}

function isPublicIp(ip) {
  const value = String(ip || '').replace(/^::ffff:/, '');
  if (!isIP(value)) return false;
  if (value.includes(':')) {
    const normalized = value.toLowerCase();
    return normalized !== '::1' && !normalized.startsWith('fc') && !normalized.startsWith('fd')
      && !normalized.startsWith('fe80:') && !normalized.startsWith('2001:db8:')
      && !normalized.startsWith('ff');
  }
  const [a, b, c] = value.split('.').map(Number);
  return a !== 10 && a !== 127 && a !== 0 && !(a === 169 && b === 254)
    && !(a === 172 && b >= 16 && b <= 31) && !(a === 192 && b === 168)
    && !(a === 100 && b >= 64 && b <= 127)
    && !(a === 192 && b === 0 && (c === 0 || c === 2))
    && !(a === 192 && b === 88 && c === 99)
    && !(a === 198 && (b === 18 || b === 19 || (b === 51 && c === 100)))
    && !(a === 203 && b === 0 && c === 113)
    && a < 224;
}

function isBot(userAgent) {
  if (!userAgent) return true;
  const ua = String(userAgent).toLowerCase();
  const botSignals = [
    'bot', 'crawl', 'spider', 'scrapy', 'curl', 'wget', 'python-requests',
    'httpclient', 'okhttp', 'axios', 'postman', 'insomnia', 'headless',
    'phantom', 'selenium', 'puppeteer', 'playwright', 'go-http', 'java/',
  ];
  return botSignals.some((s) => ua.includes(s));
}

async function sendTelegram(config, message) {
  if (!config.telegramBotToken || !config.telegramAdminChatId) {
    console.error('[telegram] not configured');
    return false;
  }
  const body = Buffer.from(JSON.stringify({
    chat_id: config.telegramAdminChatId,
    text: message,
    parse_mode: 'HTML',
    disable_web_page_preview: true,
  }));
  return new Promise((resolve) => {
    const req = https.request({
      hostname: 'api.telegram.org',
      path: `/bot${config.telegramBotToken}/sendMessage`,
      method: 'POST',
      headers: { 'content-type': 'application/json', 'content-length': body.length },
      timeout: 8000,
    }, (res) => {
      let data = '';
      res.on('data', (chunk) => { data += chunk; });
      res.on('end', () => {
        if (res.statusCode === 200) resolve(true);
        else { console.error('[telegram] HTTP', res.statusCode, data.slice(0, 300)); resolve(false); }
      });
    });
    req.on('error', (err) => { console.error('[telegram] error:', err.message); resolve(false); });
    req.on('timeout', () => { req.destroy(); console.error('[telegram] timeout'); resolve(false); });
    req.end(body);
  });
}

// ---------------------------------------------------------------- alertes métier

async function sendConnectionAlert(config, event) {
  const agent = parseUserAgent(event.userAgent);
  const countryCode = String(event.country || '').trim().toUpperCase();
  const countryName = /^[A-Z]{2}$/.test(countryCode) && countryCode !== 'XX'
    ? new Intl.DisplayNames(['fr'], { type: 'region' }).of(countryCode)
    : null;
  const message = [
    `<b>🔐 ${event.eventTitle || 'Nouvelle connexion'} MES BUDGETS</b>`,
    '',
    `<b>Compte :</b> ${escapeHtml(event.account || 'Indisponible')}`,
    `<b>E-mail :</b> ${escapeHtml(event.email || 'Indisponible')}`,
    `<b>ID :</b> ${escapeHtml(event.userId || event.identifier || 'Indisponible')}`,
    `<b>Méthode :</b> ${escapeHtml(event.method || '—')}`,
    `<b>Type :</b> ${escapeHtml(event.accountType || 'Personnel')}`,
    `<b>Statut :</b> ${escapeHtml(event.status || 'Connexion réussie')}`,
    '',
    `<b>IP publique observée :</b> ${escapeHtml(isPublicIp(event.ip) ? event.ip : 'Indisponible (IP locale ou non publique)')}`,
    `<b>Lieu estimé par IP :</b> ${escapeHtml(event.location || (countryName ? `${countryName} (estimation IP)` : 'Indisponible'))}`,
    `<b>Appareil :</b> ${escapeHtml(event.device || agent.model || agent.platform)}`,
    `<b>Navigateur :</b> ${escapeHtml(event.browser || agent.browser)}`,
    `<b>Système :</b> ${escapeHtml(event.os || agent.os)}`,
    `<b>Plateforme :</b> ${escapeHtml(event.platform || agent.platform)}`,
    ...(event.newIp ? ['<b>Événement :</b> Nouvelle adresse IP'] : []),
    ...(event.newDevice ? ['<b>Événement :</b> Nouvel appareil'] : []),
    `<b>Date / heure (Africa/Porto-Novo) :</b> ${formatFrDate(event.date)}`,
    `<b>Événement :</b> ${escapeHtml(event.eventName || (event.eventTitle || 'Nouvelle connexion'))}`,
    `<b>Résultat :</b> ${escapeHtml(event.result || 'Réussi')}`,
  ].join('\n');
  return sendTelegram(config, message);
}

async function sendRegistrationAlert(config, event) {
  return sendConnectionAlert(config, {
    ...event,
    eventTitle: 'NOUVELLE INSCRIPTION',
    eventName: 'Nouvelle inscription',
    status: 'Compte vérifié et actif',
    result: 'Inscription réussie',
    accountType: 'Personnel',
  });
}

async function sendPaymentAlert(config, event) {
  const message = [
    '<b>💰 Nouveau paiement MyBudget</b>',
    '',
    `<b>Compte :</b> ${escapeHtml(event.account || '—')}`,
    `<b>Montant :</b> ${escapeHtml(event.amount || '—')} ${escapeHtml(event.currency || 'XOF')}`,
    `<b>Référence :</b> ${escapeHtml(event.reference || '—')}`,
    `<b>Statut :</b> ${escapeHtml(event.status || '—')}`,
    `<b>IP :</b> <a href="https://www.google.com/search?q=${escapeHtml(event.ip || '—')}">${maskIp(event.ip)}</a>`,
    `<b>Lieu :</b> ${escapeHtml(event.location || '—')}`,
    `<b>Appareil :</b> ${escapeHtml(event.device || '—')}`,
    `<b>Heure :</b> ${formatFrDate(event.date)}`,
  ].join('\n');
  return sendTelegram(config, message);
}

// ---------------------------------------------------------------- alertes sécurité / attaques

async function sendSecurityAlert(config, event) {
  const message = [
    '<b>🚨 Sécurité MyBudget</b>',
    '',
    `<b>Type :</b> ${escapeHtml(event.type || '—')}`,
    `<b>Détails :</b> ${escapeHtml(event.details || '—')}`,
    `<b>Compte :</b> ${escapeHtml(event.account || '—')}`,
    `<b>IP :</b> <a href="https://www.google.com/search?q=${escapeHtml(event.ip || '—')}">${maskIp(event.ip)}</a>`,
    `<b>Robot :</b> ${event.isBot ? 'Oui' : 'Non'}`,
    `<b>User-Agent :</b> ${escapeHtml(event.userAgent || '—')}`,
    `<b>Lieu :</b> ${escapeHtml(event.location || '—')}`,
    `<b>Heure :</b> ${formatFrDate(event.date)}`,
  ].join('\n');
  return sendTelegram(config, message);
}

async function sendBruteForceAlert(config, event) {
  const message = [
    '<b>⚠️ Force brute détectée</b>',
    '',
    `<b>Cible :</b> ${escapeHtml(event.target || '—')}`,
    `<b>Tentatives :</b> ${event.attempts} en ${event.windowMinutes} min`,
    `<b>IP :</b> <a href="https://www.google.com/search?q=${escapeHtml(event.ip || '—')}">${maskIp(event.ip)}</a>`,
    `<b>Robot :</b> ${event.isBot ? 'Oui' : 'Non'}`,
    `<b>User-Agent :</b> ${escapeHtml(event.userAgent || '—')}`,
    `<b>Heure :</b> ${formatFrDate(event.date)}`,
  ].join('\n');
  return sendTelegram(config, message);
}

async function sendSuspiciousRequestAlert(config, event) {
  const message = [
    '<b>🕵️ Requête suspecte</b>',
    '',
    `<b>Type :</b> ${escapeHtml(event.type || '—')}`,
    `<b>Chemin :</b> ${escapeHtml(event.path || '—')}`,
    `<b>Méthode :</b> ${escapeHtml(event.method || '—')}`,
    `<b>IP :</b> <a href="https://www.google.com/search?q=${escapeHtml(event.ip || '—')}">${maskIp(event.ip)}</a>`,
    `<b>Robot :</b> ${event.isBot ? 'Oui' : 'Non'}`,
    `<b>Détails :</b> ${escapeHtml(event.details || '—')}`,
    `<b>Heure :</b> ${formatFrDate(event.date)}`,
  ].join('\n');
  return sendTelegram(config, message);
}

async function sendAdminAccessAlert(config, event) {
  const message = [
    '<b>🔒 Accès Admin refusé</b>',
    '',
    `<b>Raison :</b> ${escapeHtml(event.reason || '—')}`,
    `<b>Chemin :</b> ${escapeHtml(event.path || '—')}`,
    `<b>IP :</b> <a href="https://www.google.com/search?q=${escapeHtml(event.ip || '—')}">${maskIp(event.ip)}</a>`,
    `<b>Robot :</b> ${event.isBot ? 'Oui' : 'Non'}`,
    `<b>User-Agent :</b> ${escapeHtml(event.userAgent || '—')}`,
    `<b>Heure :</b> ${formatFrDate(event.date)}`,
  ].join('\n');
  return sendTelegram(config, message);
}

async function sendErrorAlert(config, event) {
  const message = [
    '<b>⚠️ Erreur serveur MyBudget</b>',
    '',
    `<b>Type :</b> ${escapeHtml(event.type || '—')}`,
    `<b>Message :</b> ${escapeHtml(event.message || '—')}`,
    `<b>Compte :</b> ${escapeHtml(event.account || '—')}`,
    `<b>IP :</b> <a href="https://www.google.com/search?q=${escapeHtml(event.ip || '—')}">${maskIp(event.ip)}</a>`,
    `<b>Robot :</b> ${event.isBot ? 'Oui' : 'Non'}`,
    `<b>Heure :</b> ${formatFrDate(event.date)}`,
  ].join('\n');
  return sendTelegram(config, message);
}

module.exports = {
  sendTelegram,
  sendConnectionAlert,
  sendRegistrationAlert,
  sendPaymentAlert,
  sendSecurityAlert,
  sendBruteForceAlert,
  sendSuspiciousRequestAlert,
  sendAdminAccessAlert,
  sendErrorAlert,
  isBot,
  formatFrDate,
  maskIp,
  parseUserAgent,
  isPublicIp,
};
