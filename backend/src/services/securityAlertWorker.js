const https = require('node:https');
const db = require('../config/db');
const { readSecurityConfig } = require('../admin/config');

const MAX_ATTEMPTS = 12;
const BATCH_SIZE = 10;
const LEASE_MS = 2 * 60 * 1000;
const state = { running: false, lastRunAt: null, lastSuccessAt: null, lastErrorAt: null, delivered: 0, failed: 0 };

function retryDelayMs(attemptCount) {
  return Math.min(60 * 60 * 1000, 5000 * (2 ** Math.max(0, Number(attemptCount) || 0)));
}

function sendTelegramMessage(config, chatId, message) {
  if (!config.telegramBotToken || !chatId) return Promise.resolve({ ok: false, error: 'telegram_not_configured' });
  const body = Buffer.from(JSON.stringify({ chat_id: String(chatId), text: String(message).slice(0, 3500), disable_web_page_preview: true }));
  return new Promise((resolve) => {
    let settled = false;
    const finish = (result) => { if (!settled) { settled = true; resolve(result); } };
    const request = https.request({
      hostname: 'api.telegram.org',
      path: `/bot${config.telegramBotToken}/sendMessage`,
      method: 'POST',
      headers: { 'content-type': 'application/json', 'content-length': body.length },
      timeout: 8000,
    }, (response) => {
      response.resume();
      response.on('end', () => finish(response.statusCode === 200
        ? { ok: true }
        : { ok: false, error: `telegram_http_${response.statusCode || 'unknown'}` }));
    });
    request.on('error', () => finish({ ok: false, error: 'telegram_network_error' }));
    request.on('timeout', () => { request.destroy(); finish({ ok: false, error: 'telegram_timeout' }); });
    request.end(body);
  });
}

async function processOutboxRow(row, dependencies = {}) {
  const config = dependencies.config || readSecurityConfig();
  const send = dependencies.send || sendTelegramMessage;
  const now = dependencies.now ?? Date.now();
  let delivery;
  try {
    delivery = await send(config, row.destination_chat_id, row.message);
  } catch (_) {
    delivery = { ok: false, error: 'telegram_network_error' };
  }
  if (delivery?.ok) {
    await db.query(
      `UPDATE security_alert_outbox SET status='sent',sent_at=$2,lease_until=NULL,last_error=NULL
       WHERE id=$1 AND status='sending'`, [row.id, new Date(now)]
    );
    state.delivered++;
    state.lastSuccessAt = new Date(now).toISOString();
    return 'sent';
  }
  const attempts = Number(row.attempt_count || 0) + 1;
  const exhausted = attempts >= MAX_ATTEMPTS;
  const nextAttemptAt = new Date(now + retryDelayMs(attempts));
  const errorCode = /^telegram_[a-z0-9_]+$/i.test(String(delivery?.error || '')) ? delivery.error : 'telegram_delivery_failed';
  await db.query(
    `UPDATE security_alert_outbox
     SET status=$2,attempt_count=$3,next_attempt_at=$4,lease_until=NULL,last_error=$5
     WHERE id=$1 AND status='sending'`,
    [row.id, exhausted ? 'failed' : 'pending', attempts, nextAttemptAt, errorCode]
  );
  if (exhausted) state.failed++;
  state.lastErrorAt = new Date(now).toISOString();
  return exhausted ? 'failed' : 'retry';
}

async function claimBatch(limit = BATCH_SIZE) {
  const result = await db.query(
    `WITH due AS (
       SELECT id FROM security_alert_outbox
       WHERE (status='pending' AND next_attempt_at <= now())
          OR (status='sending' AND lease_until <= now())
       ORDER BY created_at ASC
       FOR UPDATE SKIP LOCKED
       LIMIT $1
     )
     UPDATE security_alert_outbox AS queue
     SET status='sending',lease_until=now()+($2 * interval '1 millisecond')
     FROM due WHERE queue.id=due.id
     RETURNING queue.id,queue.destination_chat_id,queue.message,queue.attempt_count`,
    [limit, LEASE_MS]
  );
  return result.rows;
}

async function pumpOnce() {
  if (state.running) return 0;
  state.running = true;
  state.lastRunAt = new Date().toISOString();
  try {
    const batch = await claimBatch();
    for (const row of batch) await processOutboxRow(row);
    return batch.length;
  } catch (_) {
    state.lastErrorAt = new Date().toISOString();
    return 0;
  } finally {
    state.running = false;
  }
}

let timer = null;
function startSecurityAlertWorker({ intervalMs = 5000 } = {}) {
  if (timer) return state;
  void pumpOnce();
  timer = setInterval(() => { void pumpOnce(); }, intervalMs);
  timer.unref?.();
  return state;
}

function stopSecurityAlertWorker() {
  if (timer) clearInterval(timer);
  timer = null;
}

function getSecurityAlertWorkerStatus() {
  const config = readSecurityConfig();
  const configured = Boolean(config.telegramBotToken && config.telegramAdminChatIds.length);
  return {
    status: !configured ? 'not_configured'
      : !state.lastRunAt ? 'starting'
        : state.lastErrorAt && Date.now() - Date.parse(state.lastErrorAt) < 60_000 ? 'degraded' : 'running',
    configured,
    webhookConfigured: Boolean(config.telegramWebhookSecret && config.telegramWebhookSecret.length >= 32),
    running: state.running,
    lastRunAt: state.lastRunAt,
    lastSuccessAt: state.lastSuccessAt,
    lastErrorAt: state.lastErrorAt,
    delivered: state.delivered,
    failed: state.failed,
  };
}

module.exports = { processOutboxRow, retryDelayMs, sendTelegramMessage, startSecurityAlertWorker, stopSecurityAlertWorker, pumpOnce, claimBatch, getSecurityAlertWorkerStatus };
