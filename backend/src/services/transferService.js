const ApiError = require('../utils/ApiError');
const walletService = require('./walletService');
const transferRepository = require('../repositories/transferRepository');

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const TIME_RE = /^\d{2}:\d{2}$/;
const UUID_RE = /^[0-9a-f-]{36}$/i;

function validateDate(value) {
  const date = value ? String(value).slice(0, 10) : new Date().toISOString().slice(0, 10);
  if (!DATE_RE.test(date) || Number.isNaN(Date.parse(date))) {
    throw ApiError.validation('La date doit être au format YYYY-MM-DD', { field: 'date' });
  }
  return date;
}

function validateTime(value) {
  const time = value ? String(value) : new Date().toISOString().slice(11, 16);
  if (!TIME_RE.test(time)) {
    throw ApiError.validation("L'heure doit être au format HH:mm", { field: 'time' });
  }
  return time;
}

function validateWalletId(value, field = 'toWalletId') {
  const id = String(value || '');
  if (!UUID_RE.test(id)) {
    throw ApiError.validation('Identifiant de compte invalide', { field });
  }
  return id;
}

async function create(uid, fromWalletId, body = {}) {
  await walletService.getWallet(uid, fromWalletId); // isolation source
  const toWalletId = validateWalletId(body.toWalletId);
  await walletService.getWallet(uid, toWalletId); // isolation destination

  const amount = Number(body.amount);
  if (!Number.isInteger(amount) || amount <= 0) {
    throw ApiError.validation('Le montant du transfert doit être un entier positif', {
      field: 'amount',
    });
  }

  let transferId = null;
  if (body.transferId !== undefined && body.transferId !== null) {
    const candidate = String(body.transferId);
    if (!UUID_RE.test(candidate)) {
      throw ApiError.validation('Identifiant de transfert invalide', { field: 'transferId' });
    }
    transferId = candidate;
  }

  const description = body.description
    ? String(body.description).trim().slice(0, 200)
    : null;

  return transferRepository.createTransfer({
    userId: uid,
    fromWalletId,
    toWalletId,
    amount,
    description,
    date: validateDate(body.date),
    time: validateTime(body.time),
    transferId,
  });
}

async function remove(uid, txId) {
  return transferRepository.deleteTransfer({ userId: uid, txId });
}

module.exports = { create, remove };
