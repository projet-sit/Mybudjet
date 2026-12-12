const https = require('node:https');

async function sendTelegram(config, message) {
  if (!config.telegramBotToken || !config.telegramAdminChatId) {
    console.error('[telegram] not configured: missing TELEGRAM_BOT_TOKEN or TELEGRAM_ADMIN_CHAT_ID');
    return false;
  }
  const body = Buffer.from(JSON.stringify({ chat_id: config.telegramAdminChatId, text: String(message).slice(0, 3500) }));
  return new Promise((resolve) => {
    const req = https.request({
      hostname: 'api.telegram.org',
      path: `/bot${config.telegramBotToken}/sendMessage`,
      method: 'POST',
      headers: { 'content-type': 'application/json', 'content-length': body.length },
      timeout: 5000,
    }, (res) => {
      let data = '';
      res.on('data', (chunk) => { data += chunk; });
      res.on('end', () => {
        if (res.statusCode === 200) {
          console.log('[telegram] message sent to chat', config.telegramAdminChatId);
          resolve(true);
        } else {
          console.error('[telegram] HTTP', res.statusCode, data.slice(0, 300));
          resolve(false);
        }
      });
    });
    req.on('error', (err) => { console.error('[telegram] network error:', err.message); resolve(false); });
    req.on('timeout', () => { req.destroy(); console.error('[telegram] timeout'); resolve(false); });
    req.end(body);
  });
}

module.exports = { sendTelegram };
