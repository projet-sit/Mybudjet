const { randomUUID } = require('node:crypto');
const db = require('../config/db');
const ApiError = require('../utils/ApiError');

const TYPES = new Set(['quote', 'invoice']);
const TEMPLATES = new Set(['classic', 'modern', 'minimal']);
const CURRENCIES = new Set(['XOF', 'XAF']);

function text(value, max, field, required = false) {
  const result = String(value ?? '').trim();
  if (required && !result) throw ApiError.validation(`${field} est requis`);
  if (result.length > max) throw ApiError.validation(`${field} est trop long`);
  return result;
}

function integer(value, field, min = 0, max = 1_000_000_000_000) {
  const number = Number(value);
  if (!Number.isSafeInteger(number) || number < min || number > max) {
    throw ApiError.validation(`${field} doit être un entier valide`);
  }
  return number;
}

function relativeLuminance(hex) {
  const channels = [1, 3, 5].map((index) => parseInt(hex.slice(index, index + 2), 16) / 255);
  const linear = channels.map((channel) =>
    channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4,
  );
  return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
}

function hasReadableAccent(hex) {
  const luminance = relativeLuminance(hex);
  return 1.05 / (luminance + 0.05) >= 4.5;
}

function date(value, field, required = false) {
  if (!value && !required) return null;
  const result = String(value ?? '');
  const parsed = new Date(`${result}T00:00:00Z`);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(result) || Number.isNaN(parsed.valueOf()) || parsed.toISOString().slice(0, 10) !== result) {
    throw ApiError.validation(`${field} doit être une date valide au format AAAA-MM-JJ`);
  }
  return result;
}

function contrastAgainstWhite(hex) {
  const rgb = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);
  const linear = rgb.map((channel) => channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4);
  const luminance = 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
  return 1.05 / (luminance + 0.05);
}

function normalizeProfile(input) {
  const template = input.template || 'modern';
  const currency = input.currency || 'XOF';
  const language = input.language || 'fr';
  const accent = input.accentColor || '#176B5B';
  const logoData = text(input.logoData, 180000, 'Logo');
  if (!TEMPLATES.has(template)) throw ApiError.validation('Modèle de document invalide');
  if (!CURRENCIES.has(currency)) throw ApiError.validation('Seules les devises XOF et XAF sont prises en charge');
  if (!['fr', 'en'].includes(language)) throw ApiError.validation('Langue invalide');
  if (!/^#[0-9a-fA-F]{6}$/.test(accent)) throw ApiError.validation('Couleur d’accent invalide');
  if (!hasReadableAccent(accent)) {
    throw ApiError.validation('La couleur d’accent doit garder un contraste lisible sur fond blanc');
  }
  if (contrastAgainstWhite(accent) < 4.5) throw ApiError.validation('La couleur d’accent doit rester lisible sur fond blanc (contraste minimum 4,5:1)');
  if (logoData && !/^data:image\/(?:png|jpeg);base64,[A-Za-z0-9+/]+={0,2}$/.test(logoData)) {
    throw ApiError.validation('Le logo doit être une image PNG ou JPEG valide');
  }
  const payments = Array.isArray(input.acceptedPayments) ? input.acceptedPayments : [];
  if (payments.length > 8) throw ApiError.validation('Trop de modes de paiement');
  return {
    name: text(input.name, 180, 'Nom de l’entreprise', true),
    address: text(input.address, 500, 'Adresse'),
    phone: text(input.phone, 40, 'Téléphone'),
    email: text(input.email, 254, 'E-mail'),
    taxId: text(input.taxId, 100, 'IFU'),
    registrationId: text(input.registrationId, 100, 'RCCM'),
    logoData,
    acceptedPayments: payments.map((p) => ({
      type: text(p?.type, 30, 'Mode de paiement', true),
      operator: text(p?.operator, 60, 'Opérateur'),
      reference: text(p?.reference, 80, 'Référence de paiement'),
    })),
    accentColor: accent,
    template,
    language,
    currency,
    sector: text(input.sector, 120, 'Secteur d’activité'),
    countryCode: text(input.countryCode, 8, 'Pays').toUpperCase(),
    companySize: text(input.companySize, 20, 'Taille de l’entreprise'),
  };
}

function normalizeClient(input) {
  return {
    name: text(input?.name, 180, 'Nom du client', true),
    address: text(input?.address, 500, 'Adresse du client'),
    phone: text(input?.phone, 40, 'Téléphone du client'),
    email: text(input?.email, 254, 'E-mail du client'),
    taxId: text(input?.taxId, 100, 'IFU du client'),
  };
}

function normalizeLines(input) {
  if (!Array.isArray(input) || input.length < 1 || input.length > 50) {
    throw ApiError.validation('Un document doit contenir de 1 à 50 lignes');
  }
  return input.map((line, index) => {
    const quantityText = String(line?.quantity ?? '1');
    if (!/^\d{1,8}(?:[.,]\d{1,3})?$/.test(quantityText)) {
      throw ApiError.validation(`Quantité invalide à la ligne ${index + 1}`);
    }
    const [whole, fraction = ''] = quantityText.replace(',', '.').split('.');
    const quantityMilli = Number(whole) * 1000 + Number(fraction.padEnd(3, '0'));
    if (!Number.isSafeInteger(quantityMilli) || quantityMilli < 1 || quantityMilli > 1_000_000_000) {
      throw ApiError.validation(`Quantité invalide à la ligne ${index + 1}`);
    }
    const unitPrice = integer(line?.unitPrice, `Prix unitaire ligne ${index + 1}`);
    const raw = Math.round((quantityMilli * unitPrice) / 1000);
    if (!Number.isSafeInteger(raw)) {
      throw ApiError.validation(`Montant trop élevé à la ligne ${index + 1}`);
    }
    const discountType = line?.discountType === 'percent' ? 'percent' : 'amount';
    const discountInput = integer(line?.discount ?? 0, `Remise ligne ${index + 1}`, 0, discountType === 'percent' ? 10000 : raw);
    const discount = discountType === 'percent' ? Math.round((raw * discountInput) / 10000) : discountInput;
    if (discount > raw) throw ApiError.validation(`La remise dépasse le montant de la ligne ${index + 1}`);
    return {
      id: line?.id ? text(line.id, 80, 'Identifiant de ligne') : randomUUID(),
      description: text(line?.description, 300, `Désignation ${index + 1}`, true),
      quantityMilli,
      unitPriceXof: unitPrice,
      discountType,
      discountInput,
      subtotalXof: raw,
      discountXof: discount,
      taxableXof: raw - discount,
    };
  });
}

function calculate(lines, taxBps) {
  const subtotal = lines.reduce((sum, line) => sum + line.subtotalXof, 0);
  const discounts = lines.reduce((sum, line) => sum + line.discountXof, 0);
  const taxable = subtotal - discounts;
  const tax = Math.round((taxable * taxBps) / 10000);
  const total = taxable + tax;
  if (![subtotal, discounts, tax, total].every(Number.isSafeInteger)) {
    throw ApiError.validation('Montant total trop élevé');
  }
  return { subtotalXof: subtotal, discountsXof: discounts, taxXof: tax, totalXof: total };
}

function normalizeDocument(input, profile) {
  const type = input.documentType;
  if (!TYPES.has(type)) throw ApiError.validation('Type de document invalide');
  const issueDate = date(input.issueDate, 'Date d’émission', true);
  const dueDate = type === 'invoice' ? date(input.dueDate, 'Date d’échéance', true) : null;
  const validUntil = type === 'quote' ? date(input.validUntil, 'Date de validité', true) : null;
  if (dueDate && dueDate < issueDate) throw ApiError.validation('La date d’échéance doit suivre la date d’émission');
  if (validUntil && validUntil < issueDate) throw ApiError.validation('La date de validité doit suivre la date d’émission');
  const taxBps = integer(input.taxBps ?? 0, 'Taux de TVA', 0, 10000);
  const lines = normalizeLines(input.lines);
  const totals = calculate(lines, taxBps);
  return {
    documentType: type,
    issueDate,
    dueDate,
    validUntil,
    client: normalizeClient(input.client),
    lines,
    settings: {
      notes: text(input.notes, 3000, 'Notes'),
      terms: text(input.terms, 3000, 'Conditions'),
      legalNotice: text(input.legalNotice, 1500, 'Mentions légales'),
      taxBps,
      template: profile.template,
      accentColor: profile.accent_color,
      language: profile.document_language,
      currency: profile.currency,
      acceptedPayments: profile.accepted_payments || [],
      showBranding: input.showBranding !== false,
      paymentTermsDays: integer(input.paymentTermsDays ?? 0, 'Délai de paiement', 0, 365),
    },
    ...totals,
  };
}

function trialDto(row) {
  if (!row.trial_ends_at) return null;
  const ends = new Date(row.trial_ends_at).getTime();
  const started = row.trial_started_at ? new Date(row.trial_started_at).getTime() : ends;
  const msLeft = Math.max(0, ends - Date.now());
  return {
    startedAt: new Date(started).toISOString(),
    endsAt: new Date(ends).toISOString(),
    daysLeft: Math.ceil(msLeft / (24 * 60 * 60 * 1000)),
    active: ends > Date.now(),
  };
}

function profileDto(row) {
  if (!row) return null;
  return {
    id: row.id, name: row.name, address: row.address, phone: row.phone,
    email: row.email, taxId: row.tax_id, registrationId: row.registration_id,
    logoData: row.logo_data,
    acceptedPayments: row.accepted_payments, accentColor: row.accent_color,
    template: row.template, language: row.document_language, currency: row.currency,
    sector: row.sector || null,
    countryCode: row.country_code || null,
    companySize: row.company_size || null,
    subscriptionStatus: row.subscription_status || null,
    trial: trialDto(row),
  };
}

function effectiveStatus(row) {
  if (row.status === 'sent' && row.document_type === 'invoice' && row.due_date < new Date().toISOString().slice(0, 10)) return 'overdue';
  return row.status;
}

function documentDto(row) {
  return {
    id: row.id, documentType: row.document_type, number: row.public_number,
    year: row.document_year, status: effectiveStatus(row), issueDate: row.issue_date,
    dueDate: row.due_date, validUntil: row.valid_until, client: row.client,
    lines: row.snapshot?.lines ?? row.lines,
    settings: row.snapshot?.settings ?? row.settings,
    totals: {
      subtotalXof: Number(row.subtotal_xof), discountsXof: Number(row.discounts_xof),
      taxXof: Number(row.tax_xof), totalXof: Number(row.total_xof),
      paidXof: Number(row.paid_xof), balanceDueXof: Number(row.total_xof) - Number(row.paid_xof),
    },
    snapshot: row.snapshot,
    sentAt: row.sent_at, paidAt: row.paid_at,
    createdAt: row.created_at, updatedAt: row.updated_at,
  };
}

async function getProfile(userId) {
  const { rows } = await db.query('SELECT * FROM enterprise_profiles WHERE id = $1 OR user_id = $1 ORDER BY (id = $1) DESC LIMIT 1', [userId]);
  return profileDto(rows[0]);
}

async function saveProfile(userId, input) {
  const p = normalizeProfile(input);
  return db.withTransaction(async (client) => {
    const { rows } = await client.query(
      `INSERT INTO enterprise_profiles
        (user_id, name, address, phone, email, tax_id, registration_id, logo_data, accepted_payments, accent_color, template, document_language, currency, sector, country_code, company_size, trial_started_at, trial_ends_at, subscription_status)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9::jsonb,$10,$11,$12,$13,$14,$15,$16,now(),now() + interval '14 days','trial')
       ON CONFLICT (user_id) DO UPDATE SET
        name=EXCLUDED.name,address=EXCLUDED.address,phone=EXCLUDED.phone,email=EXCLUDED.email,
        tax_id=EXCLUDED.tax_id,registration_id=EXCLUDED.registration_id,logo_data=EXCLUDED.logo_data,accepted_payments=EXCLUDED.accepted_payments,
        accent_color=EXCLUDED.accent_color,template=EXCLUDED.template,document_language=EXCLUDED.document_language,
        currency=EXCLUDED.currency,
        sector=COALESCE(EXCLUDED.sector, enterprise_profiles.sector),
        country_code=COALESCE(EXCLUDED.country_code, enterprise_profiles.country_code),
        company_size=COALESCE(EXCLUDED.company_size, enterprise_profiles.company_size),
        trial_started_at=COALESCE(enterprise_profiles.trial_started_at, EXCLUDED.trial_started_at),
        trial_ends_at=COALESCE(enterprise_profiles.trial_ends_at, EXCLUDED.trial_ends_at),
        subscription_status=COALESCE(enterprise_profiles.subscription_status, EXCLUDED.subscription_status),
        updated_at=now()
       RETURNING *`,
      [
        userId, p.name, p.address, p.phone, p.email, p.taxId, p.registrationId,
        p.logoData || null, JSON.stringify(p.acceptedPayments), p.accentColor,
        p.template, p.language, p.currency,
        p.sector || null, p.countryCode || null, p.companySize || null,
      ],
    );
    const saved = rows[0];
    await client.query(
      `INSERT INTO enterprise_members (profile_id, user_id, role)
       VALUES ($1, $2, 'owner')
       ON CONFLICT (profile_id, user_id) DO NOTHING`,
      [saved.id, userId],
    );
    return profileDto(saved);
  });
}

async function requireProfile(userId, client = db) {
  const { rows } = await client.query('SELECT * FROM enterprise_profiles WHERE id=$1 OR user_id=$1 ORDER BY (id=$1) DESC LIMIT 1', [userId]);
  if (!rows[0]) throw ApiError.conflict('ENTERPRISE_PROFILE_REQUIRED', 'Complète d’abord le profil de ton entreprise');
  return rows[0];
}

async function createDocument(userId, input) {
  return db.withTransaction(async (client) => {
    const profile = await requireProfile(userId, client);
    const doc = normalizeDocument(input, profile);
    const year = Number(doc.issueDate.slice(0, 4));
    const seq = await client.query(
      `INSERT INTO enterprise_document_sequences(profile_id,document_type,document_year,next_value)
       VALUES ($1,$2,$3,2)
       ON CONFLICT(profile_id,document_type,document_year)
       DO UPDATE SET next_value=enterprise_document_sequences.next_value+1
       RETURNING next_value-1 AS allocated`,
      [profile.id, doc.documentType, year]
    );
    const sequence = Number(seq.rows[0].allocated);
    const prefix = doc.documentType === 'invoice' ? 'FAC' : 'DEV';
    const number = `${prefix}-${year}-${String(sequence).padStart(4, '0')}`;
    const { rows } = await client.query(
      `INSERT INTO enterprise_documents
       (profile_id,document_type,document_year,sequence_number,public_number,issue_date,due_date,valid_until,client,lines,settings,subtotal_xof,discounts_xof,tax_xof,total_xof)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9::jsonb,$10::jsonb,$11::jsonb,$12,$13,$14,$15)
       RETURNING *`,
      [profile.id,doc.documentType,year,sequence,number,doc.issueDate,doc.dueDate,doc.validUntil,JSON.stringify(doc.client),JSON.stringify(doc.lines),JSON.stringify(doc.settings),doc.subtotalXof,doc.discountsXof,doc.taxXof,doc.totalXof]
    );
    return documentDto(rows[0]);
  });
}

async function listDocuments(userId, { limit = 50, offset = 0 } = {}) {
  const profile = await requireProfile(userId);
  const safeLimit = Math.min(Math.max(Number(limit) || 50, 1), 100);
  const safeOffset = Math.max(Number(offset) || 0, 0);
  const { rows } = await db.query(
    'SELECT * FROM enterprise_documents WHERE profile_id=$1 ORDER BY created_at DESC LIMIT $2 OFFSET $3',
    [profile.id,safeLimit,safeOffset]
  );
  return rows.map(documentDto);
}

async function ownedDocument(userId, id, client = db, lock = false) {
  const profile = await requireProfile(userId, client);
  const { rows } = await client.query(
    `SELECT * FROM enterprise_documents WHERE id=$1 AND profile_id=$2 ${lock ? 'FOR UPDATE' : ''}`,
    [id,profile.id]
  );
  if (!rows[0]) throw ApiError.notFound('Document introuvable');
  return { profile, row: rows[0] };
}

async function getDocument(userId, id) {
  const { row } = await ownedDocument(userId,id);
  return documentDto(row);
}

async function updateDraft(userId, id, input) {
  return db.withTransaction(async (client) => {
    const { profile, row } = await ownedDocument(userId,id,client,true);
    if (row.status !== 'draft') throw ApiError.conflict('DOCUMENT_LOCKED', 'Un document envoyé ne peut plus être modifié');
    const normalized = normalizeDocument({ ...input, documentType: row.document_type }, profile);
    const { rows } = await client.query(
      `UPDATE enterprise_documents SET issue_date=$2,due_date=$3,valid_until=$4,client=$5::jsonb,lines=$6::jsonb,settings=$7::jsonb,
       subtotal_xof=$8,discounts_xof=$9,tax_xof=$10,total_xof=$11,updated_at=now() WHERE id=$1 RETURNING *`,
      [id,normalized.issueDate,normalized.dueDate,normalized.validUntil,JSON.stringify(normalized.client),JSON.stringify(normalized.lines),JSON.stringify(normalized.settings),normalized.subtotalXof,normalized.discountsXof,normalized.taxXof,normalized.totalXof]
    );
    return documentDto(rows[0]);
  });
}

async function sendDocument(userId, id) {
  return db.withTransaction(async (client) => {
    const { profile, row } = await ownedDocument(userId,id,client,true);
    if (row.status !== 'draft') throw ApiError.conflict('DOCUMENT_ALREADY_SENT', 'Ce document a déjà été envoyé');
    const snapshot = {
      version: 1,
      publicNumber: row.public_number,
      documentType: row.document_type,
      issueDate: row.issue_date,
      dueDate: row.due_date,
      validUntil: row.valid_until,
      company: profileDto(profile),
      client: row.client,
      lines: row.lines,
      settings: row.settings,
      totals: { subtotalXof: Number(row.subtotal_xof), discountsXof: Number(row.discounts_xof), taxXof: Number(row.tax_xof), totalXof: Number(row.total_xof) },
    };
    const { rows } = await client.query(
      `UPDATE enterprise_documents SET status='sent',snapshot=$2::jsonb,sent_at=now(),updated_at=now()
       WHERE id=$1 RETURNING *`,
      [id,JSON.stringify(snapshot)]
    );
    return documentDto(rows[0]);
  });
}

async function addPayment(userId, id, amount) {
  const payment = integer(amount, 'Montant payé', 1);
  return db.withTransaction(async (client) => {
    const { row } = await ownedDocument(userId,id,client,true);
    if (row.document_type !== 'invoice' || !['sent','overdue'].includes(effectiveStatus(row))) {
      throw ApiError.conflict('PAYMENT_NOT_ALLOWED', 'Cette facture ne peut pas recevoir de paiement');
    }
    const nextPaid = Number(row.paid_xof) + payment;
    if (nextPaid > Number(row.total_xof)) throw ApiError.validation('Le paiement dépasse le reste à payer');
    const status = nextPaid === Number(row.total_xof) ? 'paid' : 'sent';
    const { rows } = await client.query(
      `UPDATE enterprise_documents SET paid_xof=$2,status=$3,paid_at=CASE WHEN $3='paid' THEN now() ELSE paid_at END,updated_at=now()
       WHERE id=$1 RETURNING *`,
      [id,nextPaid,status]
    );
    return documentDto(rows[0]);
  });
}

async function cancelDocument(userId, id) {
  return db.withTransaction(async (client) => {
    const { row } = await ownedDocument(userId,id,client,true);
    if (row.document_type !== 'invoice' || !['draft','sent','overdue'].includes(effectiveStatus(row))) {
      throw ApiError.conflict('CANCEL_NOT_ALLOWED', 'Cette facture ne peut pas être annulée');
    }
    const { rows } = await client.query("UPDATE enterprise_documents SET status='cancelled',updated_at=now() WHERE id=$1 RETURNING *", [id]);
    return documentDto(rows[0]);
  });
}

module.exports = {
  getProfile, saveProfile, createDocument, listDocuments, getDocument,
  updateDraft, sendDocument, addPayment, cancelDocument,
  // Exported for focused unit coverage of the server-side financial rules.
  normalizeLines, normalizeDocument, calculate,
};
