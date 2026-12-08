/* ------------------------------------------------------------------
   MyBudget — démo cliquable v2 · données & état
   Maquette fidèle : espace personnel, espace entreprise, essai 14 jours,
   offres réelles, SasPay (MTN / Moov / Celtiis), vérification serveur,
   résiliation sans perte de données.

   Démonstration uniquement : aucun paiement réel n'est effectué.
------------------------------------------------------------------- */

const $ = (sel, root = document) => root.querySelector(sel);
const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));

/* ---------------------------------------------------------- icônes */

const I = {
  home: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 10.5 12 3l9 7.5"/><path d="M5 9.8V21h14V9.8"/></svg>',
  ops: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M4 7h13l-3-3"/><path d="M20 17H7l3 3"/></svg>',
  pie: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M21 12a9 9 0 1 1-9-9"/><path d="M12 3v9h9"/></svg>',
  user: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="8" r="4"/><path d="M4 21c0-4 3.6-7 8-7s8 3 8 7"/></svg>',
  plus: '<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg>',
  bell: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M18 9a6 6 0 1 0-12 0c0 7-3 8-3 8h18s-3-1-3-8"/><path d="M10.3 21a2 2 0 0 0 3.4 0"/></svg>',
  chart: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/></svg>',
  building: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><rect x="4" y="3" width="12" height="18" rx="1.5"/><path d="M16 8h4v13h-4M7.5 7h2M7.5 11h2M7.5 15h2"/></svg>',
  lock: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><rect x="4" y="10" width="16" height="11" rx="3"/><path d="M8 10V7a4 4 0 0 1 8 0v3"/></svg>',
  card: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><rect x="2.5" y="5" width="19" height="14" rx="3"/><path d="M2.5 10h19"/></svg>',
  doc: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M6 3h8l5 5v13H6z"/><path d="M14 3v5h5M9 13h6M9 17h6"/></svg>',
  team: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="9" cy="8" r="3.2"/><path d="M3 20c0-3.3 2.7-6 6-6s6 2.7 6 6"/><circle cx="17" cy="9" r="2.4"/><path d="M16 14.5c2.8.3 5 2.7 5 5.5"/></svg>',
  crown: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M3 7l4.5 4L12 5l4.5 6L21 7l-2 12H5z"/></svg>',
  wallet: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><rect x="3" y="6" width="18" height="13" rx="3"/><path d="M3 9h18"/><circle cx="17" cy="14" r="1.2" fill="currentColor" stroke="none"/></svg>',
  back: '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 5l-7 7 7 7"/></svg>',
  search: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/></svg>',
  settings: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.9l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.9-.3 1.7 1.7 0 0 0-1 1.6V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.6 1.7 1.7 0 0 0-1.9.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.9 1.7 1.7 0 0 0-1.6-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.6-1.1 1.7 1.7 0 0 0-.3-1.9l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.9.3H9a1.7 1.7 0 0 0 1-1.6V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.6 1.7 1.7 0 0 0 1.9-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.9V9a1.7 1.7 0 0 0 1.6 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/></svg>',
  logout: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M9 21H4V3h5"/><path d="M16 17l5-5-5-5M21 12H9"/></svg>',
  swap: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M4 8h13l-3-3"/><path d="M20 16H7l3 3"/></svg>',
  download: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 3v11M8 10l4 4 4-4"/><path d="M4 21h16"/></svg>',
  share: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="M8.6 10.5l6.8-4M8.6 13.5l6.8 4"/></svg>',
  refresh: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M20 12a8 8 0 1 1-2.3-5.7"/><path d="M20 4v5h-5"/></svg>',
};

/* ---------------------------------------------------------- format */

const MONTHS = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin',
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
const MONTHS_SHORT = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin',
  'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

const TODAY = new Date(2026, 11, 7, 12, 0, 0);
const ISO_TODAY = '2026-12-07';

const money = (n) =>
  `${Math.round(n).toLocaleString('fr-FR').replace(/\u202f|\u00a0/g, ' ')} FCFA`;

const num = (n) =>
  Math.round(n).toLocaleString('fr-FR').replace(/\u202f|\u00a0/g, ' ');

const pad = (n) => String(n).padStart(2, '0');

const parseIso = (iso) => new Date(`${iso}T12:00:00`);

function frDate(iso) {
  const d = parseIso(iso);
  return `${d.getDate()} ${MONTHS[d.getMonth()]} ${d.getFullYear()}`;
}

function frShort(iso) {
  const d = parseIso(iso);
  return `${d.getDate()} ${MONTHS_SHORT[d.getMonth()]} ${d.getFullYear()}`;
}

function addMonthsIso(iso, months) {
  const d = parseIso(iso);
  const day = d.getDate();
  d.setDate(1);
  d.setMonth(d.getMonth() + months);
  const last = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
  d.setDate(Math.min(day, last));
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

function daysLeft(iso) {
  return Math.max(0, Math.ceil((parseIso(iso) - TODAY) / 86400000));
}

/* ---------------------------------------------------------- offres */

/* Trois offres mensuelles / annuelles, avec la même structure que la table
   subscription_plans de l'application (nom, description, prix XOF, période,
   fonctionnalités). En production, ces offres sont créées dans l'admin. */
const PLANS = [
  {
    id: 'essentiel',
    name: 'Essentiel',
    monthly: 5000,
    yearly: 48000,
    description: 'Pour démarrer seul, sans superflu.',
    features: [
      '1 utilisateur',
      'Devis et factures illimités',
      'PDF et partage',
      'Trésorerie simple',
      'Support par e-mail',
    ],
  },
  {
    id: 'pro',
    name: 'Pro',
    monthly: 15000,
    yearly: 144000,
    description: 'Le quotidien d’une entreprise qui facture.',
    recommended: true,
    features: [
      '5 utilisateurs et rôles',
      'Trésorerie, créances et dettes',
      'Relances et suivi des paiements',
      'Exports comptables',
      'Support prioritaire',
    ],
  },
  {
    id: 'business',
    name: 'Business',
    monthly: 35000,
    yearly: 336000,
    description: 'Pour les équipes et les volumes.',
    features: [
      'Utilisateurs illimités',
      'Rapports avancés',
      'Multi-comptes et consolidation',
      'Accès comptable dédié',
      'Support prioritaire',
    ],
  },
];

const METHODS = [
  { id: 'mtn', name: 'MTN Mobile Money', hint: 'MoMo · Bénin', cls: 'mtn', short: 'MTN' },
  { id: 'moov', name: 'Moov Money', hint: 'Moov Africa · Bénin', cls: 'moov', short: 'Moov' },
  { id: 'celtiis', name: 'Celtiis Cash', hint: 'Celtiis · Bénin', cls: 'celtiis', short: 'Celtiis' },
];

/* ---------------------------------------------------------- état */

const KEY = 'mybudget-demo-v2';

const DEFAULT = {
  auth: false,
  space: 'personal',
  pendingSpace: 'personal',
  personal: {
    name: 'Ulrich IDOHOU',
    email: 'ulrich@example.com',
    balance: 125400,
    income: 285000,
    expense: 159600,
    budget: 300000,
    filter: 'all',
    statsPeriod: '6m',
    categories: [
      { name: 'Alimentation', limit: 80000, spent: 42500 },
      { name: 'Logement', limit: 72500, spent: 75000 },
      { name: 'Transport', limit: 40000, spent: 12000 },
      { name: 'Loisirs', limit: 30000, spent: 11600 },
      { name: 'Maison', limit: 25000, spent: 18500 },
    ],
    txns: [
      { id: 1, type: 'in', name: 'Salaire décembre', cat: 'Salaire', date: '01 déc.', month: 'Déc.', amount: 250000, wallet: 'Mobile Money' },
      { id: 2, type: 'out', name: 'Loyer', cat: 'Logement', date: '03 déc.', month: 'Déc.', amount: 75000, wallet: 'Mobile Money' },
      { id: 3, type: 'out', name: 'Courses', cat: 'Alimentation', date: '05 déc.', month: 'Déc.', amount: 42500, wallet: 'Espèces' },
      { id: 4, type: 'out', name: 'Transport', cat: 'Transport', date: '06 déc.', month: 'Déc.', amount: 12000, wallet: 'Espèces' },
      { id: 5, type: 'in', name: 'Freelance', cat: 'Business', date: '18 nov.', month: 'Nov.', amount: 35000, wallet: 'Mobile Money' },
      { id: 6, type: 'out', name: 'Électricité', cat: 'Maison', date: '12 nov.', month: 'Nov.', amount: 18500, wallet: 'Mobile Money' },
      { id: 7, type: 'out', name: 'Restaurant', cat: 'Loisirs', date: '09 nov.', month: 'Nov.', amount: 11600, wallet: 'Espèces' },
    ],
    goals: [
      { id: 'g1', name: 'Voyage à Cotonou', target: 300000, saved: 120000 },
      { id: 'g2', name: 'Fonds d’urgence', target: 500000, saved: 250000 },
      { id: 'g3', name: 'Nouveau PC', target: 400000, saved: 80000 },
    ],
  },
  enterprise: {
    name: 'Ets. Horizon SARL',
    activity: 'Commerce général',
    city: 'Cotonou, Bénin',
    email: 'contact@horizon.bj',
    phone: '+229 97 00 00 00',
    trialStart: '2026-12-02',
    trialEnds: '2026-12-16',
    finance: {
      ca: 4850000,
      expenses: 2320000,
      treasury: 1780000,
      receivables: 915000,
      payables: 310000,
    },
    accounts: [
      { id: 'a1', name: 'BNI Pro', type: 'Banque', balance: 1250000 },
      { id: 'a2', name: 'Mobile Money', type: 'MTN', balance: 530000 },
    ],
    txns: [
      { id: 11, type: 'in', name: 'Vente comptoir', date: '06 déc.', account: 'BNI Pro', amount: 250000 },
      { id: 12, type: 'out', name: 'Achat marchandises', date: '05 déc.', account: 'Mobile Money', amount: 180000 },
      { id: 13, type: 'in', name: 'Règlement client', date: '04 déc.', account: 'BNI Pro', amount: 450000 },
      { id: 14, type: 'out', name: 'Carburant', date: '03 déc.', account: 'Mobile Money', amount: 35000 },
    ],
    documents: [
      { id: 'FACT-0044', kind: 'facture', client: 'Dépôt Étoile', amount: 640000, status: 'late', issued: '2026-11-30', due: '2026-12-12' },
      { id: 'FACT-0043', kind: 'facture', client: 'Awa Dossou', amount: 275000, status: 'pending', issued: '2026-12-02', due: '2026-12-12' },
      { id: 'FACT-0042', kind: 'facture', client: 'Marché Dantokpa', amount: 450000, status: 'paid', issued: '2026-12-01', due: '2026-12-10' },
      { id: 'DEV-0019', kind: 'devis', client: 'Station Calavi', amount: 180000, status: 'draft', issued: '2026-12-06', due: '2026-12-20' },
    ],
    collaborators: [
      { id: 'c1', name: 'Ulrich IDOHOU', email: 'ulrich@horizon.bj', role: 'Propriétaire', tone: 'blue' },
      { id: 'c2', name: 'Alice Kouassi', email: 'alice@horizon.bj', role: 'Comptable', tone: 'green' },
      { id: 'c3', name: 'Jean Lamaquette', email: 'jean@horizon.bj', role: 'Commercial', tone: 'amber' },
    ],
    invitations: [
      { email: 'marie@horizon.bj', role: 'Comptable', expires: '2026-12-12' },
    ],
    subscription: {
      status: 'trial', // trial | active | canceled | expired
      planId: null,
      endsAt: null,
      canceledAt: null,
    },
    planPeriod: 'monthly',
    payments: [],
  },
  checkout: null,
  settings: { notifs: true, biometric: false, dark: false },
  seq: 100,
};

function deepMerge(base, extra) {
  if (extra === undefined) return base;
  if (extra === null || typeof extra !== 'object') return extra;
  if (Array.isArray(extra)) return extra.slice();
  const out = { ...(base && typeof base === 'object' ? base : {}) };
  Object.keys(extra).forEach((k) => {
    out[k] = deepMerge(base ? base[k] : undefined, extra[k]);
  });
  return out;
}

function loadState() {
  try {
    const raw = localStorage.getItem(KEY);
    if (!raw) return structuredClone(DEFAULT);
    return deepMerge(structuredClone(DEFAULT), JSON.parse(raw));
  } catch (_) {
    return structuredClone(DEFAULT);
  }
}

let S = loadState();
let route = 'welcome';
let stack = [];
let sheetOpen = false;
let pendingTimer = null;
let sheetPick = 'out';

function save() {
  try {
    localStorage.setItem(KEY, JSON.stringify(S));
  } catch (_) {
    /* stockage indisponible : la démo reste utilisable en mémoire */
  }
}

/* ---------------------------------------------------------- abonnement */

function planById(id) {
  return PLANS.find((p) => p.id === id) || null;
}

function planAmount(plan, period) {
  return period === 'yearly' ? plan.yearly : plan.monthly;
}

function trialDaysLeft() {
  return daysLeft(S.enterprise.trialEnds);
}

/** Même logique que subscriptionService.getStatus : l'accès reste ouvert
 *  jusqu'à la fin de la période payée, même après résiliation. */
function subState() {
  const sub = S.enterprise.subscription;
  const ends = sub.endsAt;
  if (sub.status === 'active' && (!ends || ends > ISO_TODAY)) return 'subscribed';
  if (sub.status === 'canceled' && ends && ends > ISO_TODAY) return 'subscribed';
  if (sub.status === 'trial' && S.enterprise.trialEnds > ISO_TODAY) return 'trial';
  return 'expired';
}

function isCanceled() {
  return S.enterprise.subscription.status === 'canceled' && subState() === 'subscribed';
}

function currentPlan() {
  return planById(S.enterprise.subscription.planId);
}

function enterpriseAllowed() {
  return subState() !== 'expired';
}

function fmtPaymentStatus(status) {
  return {
    paid: 'Payé',
    pending: 'En attente',
    failed: 'Échoué',
    cancelled: 'Annulé',
    expired: 'Expiré',
  }[status] || status;
}

function docStatusLabel(status, kind) {
  if (status === 'paid') return { label: 'Payée', cls: '' };
  if (status === 'late') return { label: 'En retard', cls: 'red' };
  if (status === 'pending') return { label: 'En attente', cls: 'amber' };
  if (status === 'draft') return { label: kind === 'devis' ? 'Devis' : 'Brouillon', cls: 'blue' };
  return { label: status, cls: '' };
}
