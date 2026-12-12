const crypto = require('crypto');
const db = require('../config/db');
const ApiError = require('../utils/ApiError');
const logger = require('../utils/logger');
const env = require('../config/env');
const saspay = require('./saspayService');
const subscriptionService = require('./subscriptionService');
const userRepository = require('../repositories/userRepository');
const { readAdminConfig } = require('../admin/config');
const { sendTelegram } = require('../admin/alerts');
const { sendPaymentAlert } = require('../admin/telegramAlerts');

/**
 * Paiements d'abonnement et activation.
 *
 * Invariant central : un abonnement n'est activé qu'après une vérification
 * serveur fiable de l'état réel chez SasPay (webhook signé ou polling du statut
 * de session). Un simple retour du navigateur vers une URL de succès ne suffit
 * jamais. L'activation est idempotente et verrouille la ligne de paiement.
 */

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const TERMINAL_PROVIDER_STATUSES = new Set(['FAILED', 'CANCELLED', 'CANCELED', 'EXPIRED']);

function uuid(value, field = 'paymentId') {
  const result = String(value ?? '');
  if (!UUID_RE.test(result)) throw ApiError.validation(`${field} est invalide`);
  return result;
}

function paymentDto(row) {
  if (!row) return null;
  return {
    id: row.id,
    planId: row.plan_id,
    provider: row.provider,
    providerReference: row.provider_reference,
    transactionReference: row.transaction_reference || null,
    providerStatus: row.provider_status || null,
    status: row.status,
    amountXof: Number(row.amount_xof),
    currency: row.currency,
    checkoutUrl: row.checkout_url || null,
    description: row.description,
    paidAt: row.paid_at || null,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function addMonths(date, months) {
  const result = new Date(date.getTime());
  const day = result.getUTCDate();
  result.setUTCDate(1);
  result.setUTCMonth(result.getUTCMonth() + months);
  const lastDay = new Date(Date.UTC(result.getUTCFullYear(), result.getUTCMonth() + 1, 0)).getUTCDate();
  result.setUTCDate(Math.min(day, lastDay));
  return result;
}

function sanitizeReturnUrl(value) {
  const fallback = value || env.saspay.returnUrl || null;
  if (!fallback) return undefined;
  const raw = String(fallback).trim();
  if (!raw || raw.length > 1000) throw ApiError.validation('URL de retour invalide');
  let parsed;
  try {
    parsed = new URL(raw);
  } catch (_) {
    throw ApiError.validation('URL de retour invalide');
  }
  if (!['http:', 'https:', 'mybudget:'].includes(parsed.protocol)) {
    throw ApiError.validation('URL de retour non autorisée');
  }
  return parsed.toString();
}

async function requireProfileForUser(userId, client = db) {
  const { rows } = await client.query(
    'SELECT * FROM enterprise_profiles WHERE user_id = $1 LIMIT 1',
    [userId],
  );
  if (!rows[0]) {
    throw ApiError.conflict(
      'ENTERPRISE_PROFILE_REQUIRED',
      "Complète d'abord le profil de ton entreprise",
    );
  }
  return rows[0];
}

async function findPaymentForUser(userId, paymentId) {
  const { rows } = await db.query(
    'SELECT * FROM subscription_payments WHERE id = $1 AND user_id = $2 LIMIT 1',
    [uuid(paymentId), userId],
  );
  return rows[0] || null;
}

async function markProviderStatus(row, providerStatus, rawPayload) {
  const { rows } = await db.query(
    `UPDATE subscription_payments
        SET provider_status = $2, raw_payload = $3::jsonb, updated_at = now()
      WHERE id = $1 AND status = 'pending'
      RETURNING *`,
    [row.id, providerStatus || null, JSON.stringify(rawPayload || {})],
  );
  return rows[0] || row;
}

async function markTerminal(row, status, providerStatus, rawPayload) {
  const { rows } = await db.query(
    `UPDATE subscription_payments
        SET status = $2, provider_status = $3, raw_payload = $4::jsonb, updated_at = now()
      WHERE id = $1 AND status = 'pending'
      RETURNING *`,
    [row.id, status, providerStatus || null, JSON.stringify(rawPayload || {})],
  );
  return rows[0] || { ...row, status };
}

/**
 * Active un paiement vérifié et crée/renouvelle l'abonnement.
 * Idempotent : une ligne déjà payée n'active rien une seconde fois.
 */
async function activatePayment(row, { transactionId = null, providerStatus = null, rawPayload = {} } = {}) {
  const result = await db.withTransaction(async (client) => {
    const locked = await client.query(
      'SELECT * FROM subscription_payments WHERE id = $1 FOR UPDATE',
      [row.id],
    );
    const payment = locked.rows[0];
    if (!payment) throw ApiError.notFound('Paiement introuvable');
    if (payment.status === 'paid') {
      return { payment, subscription: null, alreadyPaid: true };
    }
    if (payment.status !== 'pending') {
      throw ApiError.conflict('PAYMENT_NOT_PENDING', "Ce paiement n'est plus en attente");
    }

    const planResult = await client.query(
      'SELECT * FROM subscription_plans WHERE id = $1',
      [payment.plan_id],
    );
    const plan = planResult.rows[0];
    if (!plan) throw ApiError.notFound('Plan introuvable');

    const profileResult = await client.query(
      'SELECT * FROM enterprise_profiles WHERE id = $1 FOR UPDATE',
      [payment.profile_id],
    );
    const profile = profileResult.rows[0];
    if (!profile) throw ApiError.notFound('Profil entreprise introuvable');

    const now = new Date();
    const currentEnd = profile.subscription_ends_at ? new Date(profile.subscription_ends_at) : null;
    const isRenewal =
      profile.subscription_status === 'active' && currentEnd && currentEnd > now;
    const startsAt = isRenewal ? currentEnd : now;
    const months = plan.billing_period === 'yearly' ? 12 : 1;
    const endsAt = addMonths(startsAt, months);

    // Une seule ligne d'abonnement active à la fois ; l'historique est conservé.
    await client.query(
      `UPDATE enterprise_subscriptions
          SET status = 'expired', updated_at = now()
        WHERE profile_id = $1 AND status = 'active'`,
      [payment.profile_id],
    );

    const subscriptionResult = await client.query(
      `INSERT INTO enterprise_subscriptions
         (profile_id, plan_id, status, started_at, ends_at, payment_reference)
       VALUES ($1, $2, 'active', $3, $4, $5)
       RETURNING *`,
      [
        payment.profile_id,
        payment.plan_id,
        startsAt,
        endsAt,
        transactionId || payment.transaction_reference || payment.provider_reference,
      ],
    );

    const updatedPayment = await client.query(
      `UPDATE subscription_payments
          SET status = 'paid',
              paid_at = now(),
              transaction_reference = COALESCE($2, transaction_reference),
              provider_status = COALESCE($3, provider_status),
              raw_payload = $4::jsonb,
              updated_at = now()
        WHERE id = $1
        RETURNING *`,
      [
        payment.id,
        transactionId,
        providerStatus,
        JSON.stringify(rawPayload || {}),
      ],
    );

    void sendPaymentAlert({
      account: profile.name || '—',
      amount: payment.amount_xof,
      currency: payment.currency,
      reference: payment.transaction_reference || payment.provider_reference || '—',
      status: 'paid',
      ip: '—',
      location: '—',
      device: 'App mobile / Web',
      date: new Date().toISOString(),
    }).catch(() => {});

    await client.query(
      `UPDATE enterprise_profiles
          SET subscription_status = 'active',
              subscription_started_at = COALESCE(subscription_started_at, $1),
              subscription_ends_at = $2,
              updated_at = now()
        WHERE id = $3`,
      [now, endsAt, payment.profile_id],
    );

    return {
      payment: updatedPayment.rows[0],
      subscription: subscriptionResult.rows[0],
      plan,
      profile,
      alreadyPaid: false,
    };
  });

  if (!result.alreadyPaid) {
    try {
      void sendTelegram(
        readAdminConfig(),
        `Paiement abonnement MyBudget validé : ${result.profile?.name || 'Entreprise'} — plan ${result.plan?.name || ''} (${Number(result.payment.amount_xof)} XOF).`,
      ).catch(() => {});
    } catch (_) {
      // Notification best-effort, jamais bloquante.
    }
  }

  return {
    payment: result.payment,
    subscription: result.subscription,
    alreadyPaid: result.alreadyPaid,
  };
}

/**
 * Interroge SasPay pour un paiement en attente et applique le résultat réel.
 * En cas d'indisponibilité fournisseur, le paiement reste en attente.
 */
async function syncPaymentRow(row) {
  if (!row || row.status !== 'pending') return row;
  let statusPayload;
  try {
    statusPayload = await saspay.getCheckoutStatus(row.provider_reference);
  } catch (error) {
    if (error.code === 'SASPAY_NOT_CONFIGURED') throw error;
    logger.warn('saspay_status_sync_failed', {
      paymentId: row.id,
      code: error.code || 'UNKNOWN',
    });
    return row;
  }

  const sessionStatus = String(statusPayload?.status || '').toUpperCase();
  const transactionStatus = String(statusPayload?.transaction_status || '').toUpperCase();
  const transactionId = statusPayload?.transaction_id || null;

  if (sessionStatus === 'PAID' || transactionStatus === 'SUCCESS') {
    const activated = await activatePayment(row, {
      transactionId,
      providerStatus: transactionStatus || sessionStatus || 'SUCCESS',
      rawPayload: statusPayload,
    });
    return activated.payment;
  }

  if (TERMINAL_PROVIDER_STATUSES.has(sessionStatus) || TERMINAL_PROVIDER_STATUSES.has(transactionStatus)) {
    const status = sessionStatus === 'EXPIRED' ? 'expired'
      : (sessionStatus === 'FAILED' || transactionStatus === 'FAILED') ? 'failed'
        : 'cancelled';
    return markTerminal(row, status, sessionStatus || transactionStatus, statusPayload);
  }

  return markProviderStatus(row, sessionStatus || 'PENDING', statusPayload);
}

/**
 * Crée un paiement en attente + une session de checkout SasPay.
 * @returns {Promise<{payment:object, plan:object, checkoutUrl:string}>}
 */
async function createSubscriptionCheckout(userId, planId, options = {}) {
  const plan = await subscriptionService.getPlan(planId);
  const profile = await requireProfileForUser(userId);
  const user = await userRepository.findById(userId);
  if (!user) throw ApiError.notFound('Utilisateur introuvable');

  const returnUrl = sanitizeReturnUrl(options.returnUrl);
  const currency = env.saspay.currency;
  const customerEmail = String(options.customerEmail || profile.email || user.email || '').trim();
  const customerName = String(options.customerName || profile.name || user.displayName || 'Client MyBudget');

  if (!customerEmail) {
    throw ApiError.validation('Une adresse e-mail est requise pour le paiement');
  }

  const paymentId = crypto.randomUUID();
  const description = `Abonnement ${plan.name} — ${profile.name || 'MyBudget'}`.slice(0, 255);

  // Plan gratuit : activation directe, aucun passage par la passerelle.
  if (plan.priceXof === 0) {
    const { rows } = await db.query(
      `INSERT INTO subscription_payments
         (id, user_id, profile_id, plan_id, provider, provider_reference, amount_xof, currency, status, description, customer_email, customer_name, metadata)
       VALUES ($1, $2, $3, $4, 'internal', $5, 0, $6, 'pending', $7, $8, $9, $10::jsonb)
       RETURNING *`,
      [
        paymentId, userId, profile.id, plan.id, `free_${paymentId}`, currency,
        description, customerEmail, customerName,
        JSON.stringify({ free: true }),
      ],
    );
    const activated = await activatePayment(rows[0], {
      providerStatus: 'FREE',
      rawPayload: { free: true },
    });
    return { payment: paymentDto(activated.payment), plan, checkoutUrl: null };
  }

  const session = await saspay.createCheckoutSession({
    amountXof: plan.priceXof,
    currency,
    description,
    customerEmail,
    customerName,
    returnUrl,
    metadata: {
      payment_id: paymentId,
      user_id: userId,
      profile_id: profile.id,
      plan_id: plan.id,
    },
  });

  const { rows } = await db.query(
    `INSERT INTO subscription_payments
       (id, user_id, profile_id, plan_id, provider, provider_reference, provider_status,
        amount_xof, currency, status, checkout_url, description, customer_email, customer_name, metadata)
     VALUES ($1, $2, $3, $4, 'saspay', $5, $6, $7, $8, 'pending', $9, $10, $11, $12, $13::jsonb)
     RETURNING *`,
    [
      paymentId, userId, profile.id, plan.id, session.id, session.status,
      plan.priceXof, currency, session.checkoutUrl, description,
      customerEmail, customerName,
      JSON.stringify({ providerSlug: session.slug }),
    ],
  );

  return {
    payment: paymentDto(rows[0]),
    plan,
    checkoutUrl: session.checkoutUrl,
  };
}

async function listPayments(userId, { limit = 20 } = {}) {
  const bounded = Math.min(Math.max(Number(limit) || 20, 1), 100);
  const { rows } = await db.query(
    `SELECT * FROM subscription_payments
      WHERE user_id = $1
      ORDER BY created_at DESC
      LIMIT $2`,
    [userId, bounded],
  );
  return rows.map(paymentDto);
}

/** Récupère et synchronise un paiement de l'utilisateur. */
async function getPaymentStatus(userId, paymentId) {
  const row = await findPaymentForUser(userId, paymentId);
  if (!row) throw ApiError.notFound('Paiement introuvable');
  if (row.status !== 'pending') return paymentDto(row);

  let synced = row;
  let syncError = null;
  try {
    synced = await syncPaymentRow(row);
  } catch (error) {
    if (error.code === 'SASPAY_NOT_CONFIGURED') throw error;
    syncError = error.code || 'SASPAY_UNAVAILABLE';
    logger.warn('saspay_payment_status_failed', { paymentId: row.id, code: syncError });
  }
  return { ...paymentDto(synced), syncError };
}

/**
 * Réconcilie les paiements en attente récents. Sert de filet de sécurité quand
 * un webhook n'arrive jamais et de déclencheur après réception d'un webhook.
 */
async function reconcilePendingPayments({ limit = 50 } = {}) {
  const bounded = Math.min(Math.max(Number(limit) || 50, 1), 200);
  const { rows } = await db.query(
    `SELECT * FROM subscription_payments
      WHERE status = 'pending'
        AND created_at > now() - interval '7 days'
      ORDER BY created_at DESC
      LIMIT $1`,
    [bounded],
  );

  const summary = { checked: rows.length, paid: 0, failed: 0, pending: 0, errors: 0 };
  for (const row of rows) {
    try {
      const updated = await syncPaymentRow(row);
      if (updated.status === 'paid') summary.paid += 1;
      else if (updated.status === 'pending') summary.pending += 1;
      else summary.failed += 1;
    } catch (error) {
      summary.errors += 1;
      logger.warn('saspay_reconcile_row_failed', {
        paymentId: row.id,
        code: error.code || 'UNKNOWN',
      });
    }
  }
  return summary;
}

function deriveEventKey(eventType, data, payload) {
  const reference = data?.id || data?.reference
    || crypto.createHash('sha256').update(JSON.stringify(payload || {})).digest('hex');
  return `${eventType}:${reference}`;
}

/**
 * Traite un webhook SasPay déjà authentifié par signature.
 * L'idempotence est garantie par la clé unique (provider, event_key).
 */
async function handleWebhook({ eventType, payload }) {
  const type = String(payload?.event || eventType || '').trim();
  if (!type) throw ApiError.validation('Type d’événement manquant');
  const data = payload?.data || {};
  const eventKey = deriveEventKey(type, data, payload);

  const inserted = await db.query(
    `INSERT INTO payment_events (provider, event_key, event_type, provider_reference, payload)
     VALUES ('saspay', $1, $2, $3, $4::jsonb)
     ON CONFLICT (provider, event_key) DO NOTHING
     RETURNING id`,
    [eventKey, type, data?.id || data?.reference || null, JSON.stringify(payload || {})],
  );

  if (inserted.rows.length === 0) {
    return { duplicate: true, eventType: type };
  }

  let outcome = 'ignored';
  let summary = null;

  try {
    if (type === 'webhook.test') {
      outcome = 'test';
    } else if (type === 'transaction.success') {
      // Vérifie la transaction auprès de SasPay, puis réconcilie les sessions
      // en attente : l'activation ne dépend jamais du seul contenu du webhook.
      if (data?.id) {
        try {
          const verified = await saspay.verifyPayment(data.id);
          const status = String(verified?.status || '').toUpperCase();
          if (status && !['SUCCESS', 'PENDING'].includes(status)) {
            logger.warn('saspay_webhook_verify_unexpected', {
              eventType: type,
              transactionId: data.id,
              status,
            });
          }
        } catch (error) {
          if (error.code === 'SASPAY_NOT_CONFIGURED') throw error;
          logger.warn('saspay_webhook_verify_failed', { transactionId: data.id });
        }
      }
      summary = await reconcilePendingPayments({ limit: 100 });
      outcome = 'processed';
    } else if (type === 'transaction.failed' || type === 'transaction.cancelled') {
      summary = await reconcilePendingPayments({ limit: 100 });
      outcome = 'processed';
    } else if (type === 'transaction.created') {
      outcome = 'acknowledged';
    }
  } catch (error) {
    await db.query(
      'UPDATE payment_events SET outcome = $2 WHERE provider = $1 AND event_key = $3',
      ['saspay', error.code === 'SASPAY_NOT_CONFIGURED' ? 'provider_not_configured' : 'error', eventKey],
    );
    throw error;
  }

  await db.query(
    'UPDATE payment_events SET outcome = $2 WHERE provider = $1 AND event_key = $3',
    ['saspay', outcome, eventKey],
  );

  return { duplicate: false, eventType: type, outcome, summary };
}

module.exports = {
  createSubscriptionCheckout,
  listPayments,
  getPaymentStatus,
  reconcilePendingPayments,
  handleWebhook,
  activatePayment,
  paymentDto,
  addMonths,
  sanitizeReturnUrl,
  // Exported for focused unit tests.
  deriveEventKey,
};
