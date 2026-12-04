const ApiError = require('../utils/ApiError');
const { isValidAmount } = require('../utils/money');
const { todayIso } = require('../utils/dates');
const walletService = require('./walletService');
const recurringRepository = require('../repositories/recurringRepository');
const categoryRepository = require('../repositories/categoryRepository');
const transactionRepository = require('../repositories/transactionRepository');

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const FREQUENCIES = ['daily', 'weekly', 'monthly', 'yearly'];
const PAYMENT_METHODS = ['Espèces', 'Mobile Money', 'Carte', 'Virement'];

function validateDate(value, field, { required = true } = {}) {
  if (value === undefined || value === null || value === '') {
    if (!required) return null;
    throw ApiError.validation(`La date ${field} est obligatoire`, { field });
  }
  const date = String(value).slice(0, 10);
  if (!DATE_RE.test(date) || Number.isNaN(Date.parse(date))) {
    throw ApiError.validation(`La date ${field} doit être au format YYYY-MM-DD`, { field });
  }
  return date;
}

function validateType(value) {
  const type = String(value || '');
  if (!['expense', 'income'].includes(type)) {
    throw ApiError.validation("Le type doit être 'expense' ou 'income'", { field: 'type' });
  }
  return type;
}

function validateAmount(value) {
  const amount = Number(value);
  if (!isValidAmount(amount)) {
    throw ApiError.validation('Le montant doit être un entier positif (FCFA)', {
      field: 'amount',
    });
  }
  return amount;
}

function validateFrequency(value) {
  const frequency = String(value || 'monthly');
  if (!FREQUENCIES.includes(frequency)) {
    throw ApiError.validation('Fréquence invalide', { field: 'frequency', allowed: FREQUENCIES });
  }
  return frequency;
}

function validatePaymentMethod(value) {
  if (value === undefined || value === null || value === '') return null;
  const method = String(value);
  if (!PAYMENT_METHODS.includes(method)) {
    throw ApiError.validation('Mode de paiement invalide', { field: 'paymentMethod' });
  }
  return method;
}

function addInterval(isoDate, frequency) {
  const [year, month, day] = isoDate.split('-').map(Number);
  if (frequency === 'daily') {
    return new Date(Date.UTC(year, month - 1, day + 1)).toISOString().slice(0, 10);
  }
  if (frequency === 'weekly') {
    return new Date(Date.UTC(year, month - 1, day + 7)).toISOString().slice(0, 10);
  }
  if (frequency === 'yearly') {
    return new Date(Date.UTC(year + 1, month - 1, day)).toISOString().slice(0, 10);
  }
  // Mensuel : même jour le mois suivant, ramené au dernier jour si nécessaire.
  const lastDay = new Date(Date.UTC(year, month, 0)).getUTCDate();
  const safeDay = Math.min(day, lastDay);
  return new Date(Date.UTC(year, month, safeDay)).toISOString().slice(0, 10);
}

async function list(uid, walletId) {
  const wallet = await walletService.getWallet(uid, walletId);
  const items = await recurringRepository.list(wallet.id);
  const today = todayIso();
  return {
    operations: items.map((item) => ({
      ...item,
      due: item.nextRunDate <= today,
    })),
    today,
  };
}

async function buildData(uid, body, existing = null) {
  const type = validateType(body.type ?? existing?.type);
  const amount = validateAmount(body.amount ?? existing?.amount);
  const frequency = validateFrequency(body.frequency ?? existing?.frequency);
  const nextRunDate = validateDate(
    body.nextRunDate ?? existing?.nextRunDate ?? todayIso(),
    'nextRunDate'
  );
  const endDate = validateDate(
    body.endDate !== undefined ? body.endDate : existing?.endDate,
    'endDate',
    { required: false }
  );
  if (endDate && endDate < nextRunDate) {
    throw ApiError.validation('La date de fin doit suivre la prochaine échéance', {
      field: 'endDate',
    });
  }

  const categoryId = body.categoryId !== undefined ? body.categoryId : existing?.categoryId;
  const categoryName = body.category !== undefined ? body.category : existing?.category;
  const cat = await categoryRepository.resolve(uid, type, {
    categoryId: categoryId || undefined,
    category: categoryName || undefined,
  });

  return {
    type,
    amount,
    frequency,
    nextRunDate,
    endDate,
    category: cat.name,
    categoryId: cat.id,
    description: body.description !== undefined
      ? (body.description ? String(body.description).trim().slice(0, 200) : null)
      : existing?.description ?? null,
    paymentMethod: body.paymentMethod !== undefined
      ? validatePaymentMethod(body.paymentMethod)
      : existing?.paymentMethod ?? null,
    autoCreate: body.autoCreate !== undefined ? body.autoCreate === true : existing?.autoCreate ?? false,
  };
}

async function create(uid, walletId, body = {}) {
  const wallet = await walletService.getWallet(uid, walletId);
  const data = await buildData(uid, body);
  const operation = await recurringRepository.create({
    userId: uid,
    walletId: wallet.id,
    ...data,
  });
  return { operation };
}

async function update(uid, walletId, id, body = {}) {
  const wallet = await walletService.getWallet(uid, walletId);
  const existing = await recurringRepository.findById(wallet.id, id);
  if (!existing) throw ApiError.notFound('Opération récurrente introuvable');
  const data = await buildData(uid, body, existing);
  const operation = await recurringRepository.update({
    walletId: wallet.id,
    id,
    ...data,
  });
  return { operation };
}

async function remove(uid, walletId, id) {
  const wallet = await walletService.getWallet(uid, walletId);
  return recurringRepository.remove(wallet.id, id);
}

/**
 * Exécute une échéance récurrente (après confirmation de l'utilisateur).
 * Crée une VRAIE opération via le moteur de transactions (contrôles de solde
 * et de budget identiques à une saisie manuelle), puis avance l'échéance.
 * L'identifiant client `rec_<id>_<date>` rend l'exécution idempotente.
 */
async function run(uid, walletId, id, body = {}) {
  const wallet = await walletService.getWallet(uid, walletId);
  const operation = await recurringRepository.findById(wallet.id, id);
  if (!operation) throw ApiError.notFound('Opération récurrente introuvable');

  const date = validateDate(body.date ?? todayIso(), 'date');
  const time = body.time ? String(body.time).slice(0, 5) : new Date().toISOString().slice(11, 16);

  const result = await transactionRepository.createTransaction({
    walletId: wallet.id,
    type: operation.type,
    amount: operation.amount,
    category: operation.category,
    categoryId: operation.categoryId,
    description: operation.description,
    date,
    time,
    paymentMethod: operation.paymentMethod,
    clientId: `rec_${operation.id}_${operation.nextRunDate}`,
  });

  const nextRunDate = addInterval(operation.nextRunDate, operation.frequency);
  const active = !operation.endDate || nextRunDate <= operation.endDate;
  const updated = await recurringRepository.markRun({
    walletId: wallet.id,
    id: operation.id,
    runDate: operation.nextRunDate,
    nextRunDate,
    active,
  });

  return {
    operation: updated,
    transaction: result.transaction,
    newBalance: result.newBalance,
    idempotent: result.idempotent === true,
  };
}

module.exports = { list, create, update, remove, run, addInterval };
