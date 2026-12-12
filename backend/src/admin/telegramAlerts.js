const https = require('node:https');

function formatFrDate(iso) {
  if (!iso) return '—';
  return new Date(iso).toLocaleString('fr-FR', {
    timeZone: 'Europe/Paris',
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
  const countryCode = String(event.country || '').trim().toUpperCase();
  const countryName = /^[A-Z]{2}$/.test(countryCode) && countryCode !== 'XX'
    ? new Intl.DisplayNames(['fr'], { type: 'region' }).of(countryCode)
    : null;
  const message = [
    '<b>🔐 Nouvelle connexion MyBudget</b>',
    '',
    `<b>Nom :</b> ${escapeHtml(event.account || '—')}`,
    `<b>Identifiant :</b> ${escapeHtml(event.identifier || '—')}`,
    `<b>Méthode :</b> ${escapeHtml(event.method || '—')}`,
    `<b>IP client :</b> ${escapeHtml(event.ip || '—')}`,
    `<b>Pays :</b> ${escapeHtml(countryName ? `${countryName} (${countryCode})` : countryCode === 'XX' ? 'Indisponible' : countryCode || 'Indisponible')}`,
    `<b>Appareil / navigateur :</b> ${escapeHtml(event.userAgent || 'Non transmis par le client')}`,
    `<b>Heure :</b> ${formatFrDate(event.date)}`,
  ].join('\n');
  return sendTelegram(config, message);
}

async function sendRegistrationAlert(config, event) {
  const message = [
    '<b>📝 Nouvelle inscription MyBudget</b>',
    '',
    `<b>Compte :</b> ${escapeHtml(event.account || '—')}`,
    `<b>Établissement :</b> ${escapeHtml(event.school || '—')}`,
    `<b>Méthode :</b> ${escapeHtml(event.method || '—')}`,
    `<b>IP :</b> <a href="https://www.google.com/search?q=${escapeHtml(event.ip || '—')}">${maskIp(event.ip)}</a>`,
    `<b>Lieu :</b> ${escapeHtml(event.location || '—')}`,
    `<b>Appareil :</b> ${escapeHtml(event.device || '—')}`,
    `<b>Heure :</b> ${formatFrDate(event.date)}`,
  ].join('\n');
  return sendTelegram(config, message);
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
};
