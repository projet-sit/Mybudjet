const crypto = require('node:crypto');
const { isIP } = require('node:net');
const express = require('express');
const { readSecurityConfig } = require('./config');
const securityRepository = require('../repositories/securityRepository');
const { sendTelegramMessage } = require('../services/securityAlertWorker');
const { recordSecurityEvent } = require('../services/securityEventService');
const { blockedIps } = require('../middlewares/securityMonitor');
const { getSecurityAlertWorkerStatus } = require('../services/securityAlertWorker');
const db = require('../config/db');

const COMMANDS = ['start', 'status', 'security', 'connections', 'failed_logins', 'threats', 'blocked', 'incidents', 'unblock', 'confirm_unblock', 'help'];
const HELP = [
  'MES BUDGETS SECURITY MONITOR',
  '/status — état du service et de la file d’alertes',
  '/security — résumé des dernières 24 heures',
  '/connections — dernières connexions',
  '/failed_logins — derniers échecs d’authentification',
  '/threats — dernières menaces',
  '/blocked — adresses temporairement bloquées',
  '/incidents — incidents critiques',
  '/unblock <IP> — demander un déblocage',
  '/confirm_unblock <ID> — confirmer la demande dans les 5 minutes',
].join('\n');

function parseTelegramCommand(text) {
  if (typeof text !== 'string' || text.length > 256) return null;
  const match = text.trim().match(/^\/([a-z_]+)(?:@[a-z0-9_]+)?(?:\s+([\s\S]*))?$/i);
  if (!match) return null;
  const name = match[1].toLowerCase();
  if (!COMMANDS.includes(name)) return null;
  return { name, args: String(match[2] || '').trim() };
}

function isWebhookSecretValid(expected, actual) {
  if (typeof expected !== 'string' || expected.length < 32 || typeof actual !== 'string' || actual.length !== expected.length) return false;
  return crypto.timingSafeEqual(Buffer.from(expected), Buffer.from(actual));
}

function authorizedChat(config, chatId, chatType) {
  return chatType === 'private' && Array.isArray(config.telegramAdminChatIds) && config.telegramAdminChatIds.includes(String(chatId));
}

function shortRows(rows, includeAttempts = false) {
  if (!rows.length) return 'Aucun événement récent.';
  return rows.slice(0, 5).map((row) => {
    const time = new Date(row.occurredAt).toISOString();
    return `• ${row.type} | ${row.severity} | ${row.ip || 'IP inconnue'} | utilisateur ${row.userId || 'inconnu'} | ${time}${includeAttempts && row.details?.attempts ? ` | ${row.details.attempts} tentatives` : ''}`;
  }).join('\n');
}

async function commandReply(command, chatId, dependencies) {
  const repository = dependencies.repository || securityRepository;
  switch (command.name) {
    case 'start':
    case 'help':
      return HELP;
    case 'status': {
      const [dbStatus, summary] = await Promise.all([db.ping().then(() => 'disponible').catch(() => 'indisponible'), repository.getSummary()]);
      const worker = getSecurityAlertWorkerStatus();
      return [`Surveillance : ${dbStatus}`, `File Telegram : ${worker.status}`, `Alertes en attente : ${summary.pendingNotifications}`, `Blocages actifs : ${summary.blockedIps}`].join('\n');
    }
    case 'security': {
      const summary = await repository.getSummary();
      return [`Sécurité — 24 h`, `Connexions : ${summary.connections}`, `Connexions inhabituelles : ${summary.unusualConnections}`, `Échecs : ${summary.failedLogins}`, `Menaces : ${summary.threats}`, `Incidents critiques : ${summary.criticalIncidents}`, `IP bloquées : ${summary.blockedIps}`].join('\n');
    }
    case 'connections':
    case 'failed_logins':
    case 'threats':
    case 'incidents': {
      const type = { connections: 'new_login', failed_logins: 'authentication_failed' }[command.name];
      const severity = ['threats', 'incidents'].includes(command.name) ? (command.name === 'incidents' ? 'CRITICAL' : undefined) : undefined;
      const events = await repository.listEvents({ page: 1, pageSize: 5, type, severity });
      return shortRows(events.rows, command.name === 'failed_logins');
    }
    case 'blocked': {
      const blocks = await repository.listBlocks({ activeOnly: true, limit: 10 });
      if (!blocks.length) return 'Aucune adresse IP bloquée.';
      return blocks.map((block) => `• ${block.ip} | ${block.reason} | ${block.attempts} tentatives | expire ${new Date(block.expiresAt).toISOString()}`).join('\n');
    }
    case 'unblock': {
      if (!isIP(command.args)) return 'Usage : /unblock <adresse IP valide>';
      const request = await repository.requestUnblock({ ip: command.args, chatId });
      if (!request) return 'Cette adresse IP n’a pas de blocage actif.';
      return `Demande créée pour ${command.args}. Confirme avec /confirm_unblock ${request.id} dans les 5 minutes.`;
    }
    case 'confirm_unblock': {
      if (!/^[0-9a-f-]{36}$/i.test(command.args)) return 'Usage : /confirm_unblock <ID de demande>';
      const result = await repository.confirmUnblock({ requestId: command.args, chatId });
      if (result.status !== 'completed') return result.status === 'expired' ? 'La demande a expiré.' : 'Demande invalide ou adresse déjà débloquée.';
      blockedIps.delete(result.ip);
      await recordSecurityEvent({ type: 'manual_unblock', severity: 'WARNING', source: 'telegram', ip: result.ip, outcome: 'confirmed', details: { detector: 'authorized_admin_command' } });
      return `Déblocage confirmé pour ${result.ip}.`;
    }
    default:
      return HELP;
  }
}

async function handleTelegramUpdate(update, dependencies = {}) {
  const config = dependencies.config || readSecurityConfig();
  const message = update?.message;
  const chatId = message?.chat?.id;
  if (chatId === undefined || !authorizedChat(config, chatId, message?.chat?.type)) return 'ignored';
  const command = parseTelegramCommand(message.text);
  if (!command) return 'ignored';
  const reply = await commandReply(command, String(chatId), dependencies);
  const send = dependencies.send || sendTelegramMessage;
  const result = await send(config, String(chatId), String(reply).slice(0, 3500));
  return result?.ok ? 'sent' : 'delivery_failed';
}

function createSecurityTelegramRouter() {
  const router = express.Router();
  router.post('/webhook', async (req, res) => {
    const config = readSecurityConfig();
    if (!config.telegramBotToken || !config.telegramAdminChatIds.length || !config.telegramWebhookSecret) {
      return res.status(503).json({ error: 'SECURITY_BOT_NOT_CONFIGURED' });
    }
    const secret = req.get('x-telegram-bot-api-secret-token') || '';
    if (!isWebhookSecretValid(config.telegramWebhookSecret, secret)) return res.sendStatus(401);
    if (!req.body || typeof req.body !== 'object' || !Number.isInteger(req.body.update_id)) return res.sendStatus(400);
    try {
      await handleTelegramUpdate(req.body, { config });
      return res.sendStatus(200);
    } catch (_) {
      return res.status(503).json({ error: 'SECURITY_BOT_TEMPORARILY_UNAVAILABLE' });
    }
  });
  return router;
}

module.exports = { COMMANDS, parseTelegramCommand, isWebhookSecretValid, authorizedChat, commandReply, handleTelegramUpdate, createSecurityTelegramRouter };
