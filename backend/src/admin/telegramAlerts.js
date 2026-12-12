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
  const parts = String(ip).split('.');
  if (parts.length === 4) {
    return `${parts[0]}.${parts[1]}.${parts[2]}.xxx`;
  }
  return ip.slice(0, 24) + '…';
}

function escapeHtml(text) {
  if (typeof text !== 'string') return String(text ?? '—');
  return text
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .slice(0, 200);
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

async function sendConnectionAlert(config, event) {
  const message = [
    '<b>🔐 Nouvelle connexion MyBudget</b>',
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

async function sendErrorAlert(config, event) {
  const message = [
    '<b>⚠️ Erreur MyBudget</b>',
    '',
    `<b>Type :</b> ${escapeHtml(event.type || '—')}`,
    `<b>Message :</b> ${escapeHtml(event.message || '—')}`,
    `<b>Compte :</b> ${escapeHtml(event.account || '—')}`,
    `<b>IP :</b> <a href="https://www.google.com/search?q=${escapeHtml(event.ip || '—')}">${maskIp(event.ip)}</a>`,
    `<b>Lieu :</b> ${escapeHtml(event.location || '—')}`,
    `<b>Heure :</b> ${formatFrDate(event.date)}`,
  ].join('\n');
  return sendTelegram(config, message);
}

async function sendSecurityAlert(config, event) {
  const message = [
    '<b>🚨 Sécurité MyBudget</b>',
    '',
    `<b>Type :</b> ${escapeHtml(event.type || '—')}`,
    `<b>Détails :</b> ${escapeHtml(event.details || '—')}`,
    `<b>Compte :</b> ${escapeHtml(event.account || '—')}`,
    `<b>IP :</b> <a href="https://www.google.com/search?q=${escapeHtml(event.ip || '—')}">${maskIp(event.ip)}</a>`,
    `<b>Lieu :</b> ${escapeHtml(event.location || '—')}`,
    `<b>Heure :</b> ${formatFrDate(event.date)}`,
  ].join('\n');
  return sendTelegram(config, message);
}

module.exports = { sendTelegram, sendConnectionAlert, sendRegistrationAlert, sendPaymentAlert, sendErrorAlert, sendSecurityAlert };
