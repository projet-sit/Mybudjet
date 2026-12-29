const express = require('express');
const { query } = require('../config/db');
const { success } = require('../utils/response');
const ApiError = require('../utils/ApiError');
const { authenticate } = require('../middlewares/authenticate');
const walletService = require('../services/walletService');
const transactionService = require('../services/transactionService');
const { todayIso } = require('../utils/dates');

const router = express.Router();
router.use(authenticate);

const requireUuid = (value, label) => {
  if (!value || !/^[0-9a-f-]{36}$/i.test(value)) {
    throw ApiError.validation(`Identifiant ${label} invalide`);
  }
  return value;
};

function toRecurring(row) {
  return {
    id: row.id,
    userId: row.user_id,
    walletId: row.wallet_id,
    type: row.type,
    amount: Number(row.amount),
    category: row.category,
    description: row.description || null,
    dayOfMonth: Number(row.day_of_month),
    paymentMethod: row.payment_method || null,
    lastAppliedMonth: row.last_applied_month || null,
    active: row.active !== false,
    createdAt: row.created_at,
  };
}

function validatePayload(body = {}, partial = false) {
  const out = {};
  if (!partial || body.type !== undefined) {
    const type = body.type === 'income' ? 'income' : 'expense';
    out.type = type;
  }
  if (!partial || body.amount !== undefined) {
    const amount = Number(body.amount);
    if (!Number.isInteger(amount) || amount <= 0) {
      throw ApiError.validation('Le montant doit être un entier positif (FCFA)', { field: 'amount' });
    }
    out.amount = amount;
  }
  if (!partial || body.category !== undefined) {
    const category = String(body.category || '').trim();
    if (!category || category.length > 50) {
      throw ApiError.validation('Catégorie requise', { field: 'category' });
    }
    out.category = category;
  }
  if (!partial || body.description !== undefined) {
    const desc = body.description ? String(body.description).trim().slice(0, 200) : null;
    out.description = desc || null;
  }
  if (!partial || body.dayOfMonth !== undefined) {
    const day = Number(body.dayOfMonth ?? 1);
    if (!Number.isInteger(day) || day < 1 || day > 31) {
      throw ApiError.validation('Le jour du mois doit être entre 1 et 31', { field: 'dayOfMonth' });
    }
    out.dayOfMonth = day;
  }
  if (!partial || body.paymentMethod !== undefined) {
    out.paymentMethod = body.paymentMethod ? String(body.paymentMethod).trim().slice(0, 30) : null;
  }
  if (body.active !== undefined) {
    out.active = Boolean(body.active);
  }
  return out;
}

router.get('/:walletId/recurring', async (req, res, next) => {
  try {
    const walletId = requireUuid(req.params.walletId, 'de portefeuille');
    await walletService.getWallet(req.uid, walletId);
    const { rows } = await query(
      `SELECT * FROM recurring_transactions
       WHERE wallet_id = $1
       ORDER BY active DESC, day_of_month ASC, created_at ASC`,
      [walletId]
    );
    return success(res, {
      recurring: rows.map(toRecurring),
      currentMonth: todayIso().slice(0, 7),
    });
  } catch (err) {
    return next(err);
  }
});

router.post('/:walletId/recurring', async (req, res, next) => {
  try {
    const walletId = requireUuid(req.params.walletId, 'de portefeuille');
    await walletService.getWallet(req.uid, walletId);
    const v = validatePayload(req.body);
    const { rows } = await query(
      `INSERT INTO recurring_transactions
         (user_id, wallet_id, type, amount, category, description, day_of_month, payment_method, active)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, TRUE)
       RETURNING *`,
      [req.uid, walletId, v.type, v.amount, v.category, v.description, v.dayOfMonth, v.type === 'expense' ? (v.paymentMethod || 'Espèces') : null]
    );
    return success(res, { recurring: toRecurring(rows[0]) }, 201);
  } catch (err) {
    return next(err);
  }
});

router.patch('/:walletId/recurring/:id', async (req, res, next) => {
  try {
    const walletId = requireUuid(req.params.walletId, 'de portefeuille');
    const id = requireUuid(req.params.id, 'd’opération récurrente');
    await walletService.getWallet(req.uid, walletId);
    const existingRes = await query(
      'SELECT * FROM recurring_transactions WHERE id = $1 AND wallet_id = $2',
      [id, walletId]
    );
    if (!existingRes.rows[0]) throw ApiError.notFound('Opération récurrente introuvable');
    const cur = existingRes.rows[0];
    const v = validatePayload(req.body, true);
    const nextType = v.type ?? cur.type;

    const { rows } = await query(
      `UPDATE recurring_transactions
       SET type = $3,
           amount = $4,
           category = $5,
           description = $6,
           day_of_month = $7,
           payment_method = $8,
           active = $9,
           updated_at = now()
       WHERE id = $1 AND wallet_id = $2
       RETURNING *`,
      [
        id,
        walletId,
        nextType,
        v.amount ?? Number(cur.amount),
        v.category ?? cur.category,
        v.description !== undefined ? v.description : cur.description,
        v.dayOfMonth ?? Number(cur.day_of_month),
        nextType === 'expense' ? (v.paymentMethod !== undefined ? v.paymentMethod : cur.payment_method) : null,
        v.active !== undefined ? v.active : cur.active,
      ]
    );
    return success(res, { recurring: toRecurring(rows[0]) });
  } catch (err) {
    return next(err);
  }
});

router.delete('/:walletId/recurring/:id', async (req, res, next) => {
  try {
    const walletId = requireUuid(req.params.walletId, 'de portefeuille');
    const id = requireUuid(req.params.id, 'd’opération récurrente');
    await walletService.getWallet(req.uid, walletId);
    const { rowCount } = await query(
      'DELETE FROM recurring_transactions WHERE id = $1 AND wallet_id = $2',
      [id, walletId]
    );
    if (rowCount === 0) throw ApiError.notFound('Opération récurrente introuvable');
    return success(res, { deleted: true });
  } catch (err) {
    return next(err);
  }
});

router.post('/:walletId/recurring/:id/apply', async (req, res, next) => {
  try {
    const walletId = requireUuid(req.params.walletId, 'de portefeuille');
    const id = requireUuid(req.params.id, 'd’opération récurrente');
    await walletService.getWallet(req.uid, walletId);
    const existingRes = await query(
      'SELECT * FROM recurring_transactions WHERE id = $1 AND wallet_id = $2',
      [id, walletId]
    );
    const item = existingRes.rows[0];
    if (!item) throw ApiError.notFound('Opération récurrente introuvable');

    const currentMonth = todayIso().slice(0, 7);
    if (item.last_applied_month === currentMonth) {
      throw ApiError.conflict(
        'ALREADY_APPLIED',
        'Cette opération récurrente a déjà été enregistrée pour ce mois.'
      );
    }

    const today = todayIso();
    const txResult = await transactionService.create(req.uid, walletId, {
      type: item.type,
      amount: Number(item.amount),
      category: item.category,
      description: item.description || `${item.category} (récurrent)`,
      date: today,
      time: new Date().toISOString().slice(11, 16),
      paymentMethod: item.type === 'expense' ? (item.payment_method || 'Espèces') : null,
    });

    const updatedRes = await query(
      `UPDATE recurring_transactions
       SET last_applied_month = $3, updated_at = now()
       WHERE id = $1 AND wallet_id = $2
       RETURNING *`,
      [id, walletId, currentMonth]
    );

    return success(res, {
      recurring: toRecurring(updatedRes.rows[0]),
      transaction: txResult.transaction,
      newBalance: txResult.newBalance,
    });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
