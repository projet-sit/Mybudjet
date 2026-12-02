const https = require('node:https');

async function sendTelegram(config, message) {
  if (!config.telegramBotToken || !config.telegramAdminChatId) return;
  const body = Buffer.from(JSON.stringify({ chat_id: config.telegramAdminChatId, text: String(message).slice(0, 3500) }));
  await new Promise((resolve) => {
    const req = https.request({
      hostname: 'api.telegram.org',
      path: `/bot${config.telegramBotToken}/sendMessage`,
      method: 'POST',
      headers: { 'content-type': 'application/json', 'content-length': body.length },
      timeout: 5000,
    }, (res) => { res.resume(); res.on('end', resolve); });
    req.on('error', resolve);
    req.on('timeout', () => { req.destroy(); resolve(); });
    req.end(body);
  });
}

module.exports = { sendTelegram };
