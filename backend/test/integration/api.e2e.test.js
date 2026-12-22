// Tests d'intégration de bout en bout du backend MYBUDGET.
// Base PostgreSQL en mémoire (pg-mem) + vrai serveur Express + vraies migrations,
// une base VIERGE par test (isolation complète).
// Lancement : npm run test:e2e

const { test, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const jwt = require('jsonwebtoken');
const WebSocket = require('ws');
const { once } = require('node:events');
const { startApp } = require('./setup.e2e');

let app = null;
const TODAY = new Date(Date.now() + 60 * 60 * 1000).toISOString().slice(0, 10);

const api = async (path, { method = 'GET', token, body } = {}) => {
  const response = await fetch(`${app.baseUrl}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  let json = null;
  try {
    json = await response.json();
  } catch (_) {
    // Réponses 204 : pas de corps.
  }
  return { status: response.status, json };
};

const setupWallet = async () => {
  const email = `e2e_${Date.now()}_${Math.floor(Math.random() * 1e6)}@mybudget.app`;
  const register = await api('/auth/register', {
    method: 'POST',
    body: { displayName: 'E2E Testeur', email, password: 'StrongPass123' },
  });
  assert.equal(register.status, 201, 'register doit aboutir');
  const token = register.json.data.tokens.accessToken;
  const create = await api('/wallets', {
    method: 'POST',
    token,
    body: { name: 'Budget E2E', initialAmount: 100000, startDate: '2026-11-01' },
  });
  assert.equal(create.status, 201);
  return { token, walletId: create.json.data.wallet.id };
};

afterEach(async () => {
  if (app && app.server) {
    await new Promise((resolve) => app.server.close(resolve));
    if (app.pool && typeof app.pool.end === 'function') {
      await app.pool.end();
    }
  }
  app = null;
});

test('santé publique + healthcheck', async () => {
  app = await startApp();
  const res = await api('/health');
  assert.equal(res.status, 200);
  assert.equal(res.json.data.service, 'MYBUDGET API');
});

test('legacy registration rejects passwords below the shared account policy', async () => {
  app = await startApp();
  const response = await api('/auth/register', {
    method: 'POST',
    body: {
      displayName: 'Mot de passe faible',
      email: `weak_${Date.now()}@mybudget.app`,
      password: 'secret123',
    },
  });
  assert.equal(response.status, 400);
  assert.equal(response.json.error.code, 'VALIDATION_ERROR');
  assert.equal(response.json.error.details.field, 'password');
});

test('migration admin: accepte les anciens JWT à la version initiale, révoque les sessions et bloque les comptes suspendus', async () => {
  app = await startApp();
  const { token } = await setupWallet();
  const userId = jwt.decode(token).sub;
  const jwtSecret = require('../../src/config/env').jwt.secret;
  const legacyToken = jwt.sign({ sub: userId }, jwtSecret, { expiresIn: '1h' });

  assert.equal((await api('/auth/me', { token: legacyToken })).status, 200);

  await app.pool.query('UPDATE users SET session_version = session_version + 1 WHERE id = $1', [userId]);
  assert.equal((await api('/auth/me', { token: token })).status, 401, 'l’ancienne session doit être révoquée');
  assert.equal((await api('/auth/me', { token: legacyToken })).status, 401, 'un ancien JWT sans version vaut 0');

  const currentToken = jwt.sign({ sub: userId, sv: 1 }, jwtSecret, { expiresIn: '1h' });
  assert.equal((await api('/auth/me', { token: currentToken })).status, 200);
  await app.pool.query("UPDATE users SET admin_status = 'suspendu' WHERE id = $1", [userId]);
  assert.equal((await api('/auth/me', { token: currentToken })).status, 401, 'un compte suspendu ne doit plus utiliser son JWT');
});

test('admin platform: listes paginées sans données privées, export CSV et actions auditées avec permissions', async () => {
  process.env.ADMIN_JWT_SECRET = 'e2e_admin_jwt_secret_only_for_tests_32_chars';
  process.env.ADMIN_REFRESH_SECRET = 'e2e_admin_refresh_secret_only_for_tests_32_chars';
  process.env.ADMIN_TOTP_ENCRYPTION_KEY = '11'.repeat(32);
  process.env.ADMIN_ALLOWED_ORIGIN = 'http://localhost:4173';
  process.env.TELEGRAM_BOT_TOKEN = 'test-token-not-used';
  process.env.TELEGRAM_ADMIN_CHAT_ID = 'test-chat-not-used';
  app = await startApp();
  const { token } = await setupWallet();
  const userId = jwt.decode(token).sub;
  await app.pool.query("INSERT INTO enterprise_profiles(user_id,name,sector,country_code) VALUES($1,'Atelier E2E','Artisanat','BJ')", [userId]);

  const createAdminToken = async (role) => {
    const adminId = require('crypto').randomUUID();
    const sessionId = require('crypto').randomUUID();
    const email = `${role}_${adminId.slice(0, 8)}@example.test`;
    await app.pool.query('INSERT INTO admins(id,email,password_hash,role,totp_enabled,totp_secret_encrypted) VALUES($1,$2,\'unused\',$3,TRUE,\'encrypted-test\')', [adminId, email, role]);
    await app.pool.query('INSERT INTO admin_sessions(id,admin_id,refresh_token_hash,csrf_token_hash,expires_at,last_activity_at,last_totp_verified_at) VALUES($1,$2,$3,$4,now()+interval \'1 hour\',now(),now())', [sessionId, adminId, `refresh-${sessionId}`, `csrf-${sessionId}`]);
    return jwt.sign({ sid: sessionId, totpAt: Math.floor(Date.now() / 1000) }, process.env.ADMIN_JWT_SECRET, { algorithm: 'HS256', audience: 'admin', issuer: 'mybudget-admin', subject: adminId, expiresIn: '10m' });
  };
  const requestAdmin = async (path, adminToken, options = {}) => {
    const base = app.baseUrl.replace(/\/api\/v1$/, '');
    const response = await fetch(`${base}/admin/api/v1${path}`, { ...options, headers: { Authorization: `Bearer ${adminToken}`, 'Content-Type': 'application/json', ...(options.headers || {}) } });
    const body = response.headers.get('content-type')?.includes('text/csv') ? await response.text() : await response.json();
    return { status: response.status, body };
  };

  const supportToken = await createAdminToken('support');
  const summary = await requestAdmin('/dashboard/summary', supportToken);
  assert.equal(summary.status, 200);
  assert.equal(summary.body.users, 1);
  const users = await requestAdmin('/users?page=1&pageSize=1&sortBy=name&sortOrder=asc', supportToken);
  assert.equal(users.status, 200);
  assert.equal(users.body.rows.length, 1);
  assert.equal(users.body.rows[0].id, userId);
  assert.equal('password_hash' in users.body.rows[0], false);
  assert.equal('transaction' in users.body.rows[0], false);
  assert.equal((await requestAdmin('/users?pageSize=101', supportToken)).status, 400);
  assert.equal((await requestAdmin('/users?sortBy=unknown', supportToken)).status, 400);
  const userCsv = await requestAdmin('/users/export.csv', supportToken);
  assert.equal(userCsv.status, 200);
  assert.match(userCsv.body, /"name","email","phone"/);
  const companies = await requestAdmin('/companies?pageSize=100', supportToken);
  assert.equal(companies.status, 200);
  assert.equal(companies.body.rows[0].name, 'Atelier E2E');
  assert.equal('invoiceCount' in companies.body.rows[0], false);
  const companyId = companies.body.rows[0].id;

  const financeToken = await createAdminToken('finance');
  assert.equal((await requestAdmin('/users', financeToken)).status, 403);

  const forceLogout = await requestAdmin(`/users/${userId}/revoke-sessions`, supportToken, { method: 'POST', body: '{}' });
  assert.equal(forceLogout.status, 200);
  assert.equal((await api('/auth/me', { token })).status, 401);
  const suspend = await requestAdmin(`/users/${userId}/status`, supportToken, { method: 'PATCH', body: JSON.stringify({ status: 'suspendu' }) });
  assert.equal(suspend.status, 200);
  assert.equal(suspend.body.user.status, 'suspended');
  const suspendCompany = await requestAdmin(`/companies/${companyId}/status`, supportToken, { method: 'PATCH', body: JSON.stringify({ status: 'suspendu' }) });
  assert.equal(suspendCompany.status, 200);
  assert.equal(suspendCompany.body.company.status, 'suspended');
  const audit = await app.pool.query("SELECT action FROM admin_audit_log WHERE action='users.suspended'");
  assert.equal(audit.rows.length, 1);
});

test('inscription → portefeuille → dépenses → budget → épargne → reset → annulation', async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet();
  // Les statistiques demandées plus bas portent sur le mois courant. Garder la
  // date de l’opération dans ce mois rend le scénario indépendant du calendrier.
  const today = new Date().toISOString().slice(0, 10);

  // 1. Dépense classique
  const expense = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'expense', amount: 7000, category: 'Alimentation', description: 'Courses', date: today, time: '10:00' },
  });
  assert.equal(expense.status, 201);
  assert.equal(expense.json.data.newBalance, 93000);

  // 2. Budget catégorie : spent reflète la dépense
  const budget = await api(`/wallets/${walletId}/budgets`, {
    method: 'POST',
    token,
    body: { category: 'Alimentation', limitAmount: 30000 },
  });
  assert.equal(budget.status, 201);
  const budgets = await api(`/wallets/${walletId}/budgets?progress=1`, { token });
  const ali = budgets.json.data.budgets.find((b) => b.category === 'Alimentation');
  assert.equal(ali.spent, 7000);

  // 3. Versement à l'épargne : Reste diminue, l'épargne augmente (atomique)
  const deposit = await api(`/wallets/${walletId}/savings/deposit`, {
    method: 'POST',
    token,
    body: { amount: 20000 },
  });
  assert.equal(deposit.status, 200);
  assert.equal(deposit.json.data.wallet.balance, 93000, 'le solde total ne bouge pas');
  assert.equal(deposit.json.data.wallet.savingsAmount, 20000);

  // 4. Reste disponible = balance - savings
  const remain = deposit.json.data.wallet.balance - deposit.json.data.wallet.savingsAmount;
  assert.equal(remain, 73000);

  // 5. Versement > Reste → refus 409 BALANCE_INSUFFICIENT
  const tooMuch = await api(`/wallets/${walletId}/savings/deposit`, {
    method: 'POST',
    token,
    body: { amount: 73001 },
  });
  assert.equal(tooMuch.status, 409);
  assert.equal(tooMuch.json.error.code, 'BALANCE_INSUFFICIENT');

  // 6. L'épargne ne compte PAS comme dépense dans les stats ni le budget
  const stats = await api(`/wallets/${walletId}/stats?period=month`, { token });
  assert.equal(stats.json.data.totals.periodExpenses, 7000);
  const budgetsAfter = await api(`/wallets/${walletId}/budgets?progress=1`, { token });
  const aliAfter = budgetsAfter.json.data.budgets.find((b) => b.category === 'Alimentation');
  assert.equal(aliAfter.spent, 7000, 'une transaction d’épargne ne doit pas alimenter le budget');

  // 7. L'épargne figure dans la liste des opérations (type + catégorie « Épargne »)
  const savingsTxs = await api(`/wallets/${walletId}/transactions?type=savings&all=1`, { token });
  assert.equal(savingsTxs.json.data.total, 1);
  assert.equal(savingsTxs.json.data.transactions[0].type, 'savings_deposit');
  assert.equal(savingsTxs.json.data.transactions[0].category, 'Épargne');

  // 8. Retrait d'épargne : l'argent revient dans le Reste
  const withdraw = await api(`/wallets/${walletId}/savings/withdraw`, {
    method: 'POST',
    token,
    body: { amount: 5000 },
  });
  assert.equal(withdraw.status, 200);
  assert.equal(withdraw.json.data.wallet.savingsAmount, 15000);
  assert.equal(withdraw.json.data.wallet.balance, 93000);

  // 9. Retrait > épargne → refus 409 SAVINGS_INSUFFICIENT
  const tooMuchOut = await api(`/wallets/${walletId}/savings/withdraw`, {
    method: 'POST',
    token,
    body: { amount: 15001 },
  });
  assert.equal(tooMuchOut.status, 409);
  assert.equal(tooMuchOut.json.error.code, 'SAVINGS_INSUFFICIENT');

  // 10. Tout récupérer : toute l'épargne rentre, atomique
  const withdrawAll = await api(`/wallets/${walletId}/savings/withdraw-all`, {
    method: 'POST',
    token,
  });
  assert.equal(withdrawAll.status, 200);
  assert.equal(withdrawAll.json.data.wallet.savingsAmount, 0);
  assert.equal(withdrawAll.json.data.wallet.balance, 93000);

  // 11. Remise à zéro avec épargne conservée (par défaut)
  const depositAgain = await api(`/wallets/${walletId}/savings/deposit`, {
    method: 'POST',
    token,
    body: { amount: 10000 },
  });
  assert.equal(depositAgain.json.data.wallet.savingsAmount, 10000);

  const reset = await api(`/wallets/${walletId}/reset`, {
    method: 'POST',
    token,
    body: { includeSavings: false },
  });
  assert.equal(reset.status, 200);
  assert.equal(reset.json.data.wallet.balance, 10000, 'Reste = 0, épargne conservée');
  assert.equal(reset.json.data.wallet.savingsAmount, 10000);
  assert.equal(reset.json.data.wallet.initialAmount, 10000);

  // 12. L'historique est conservé (périodes visibles) + transactions archivées
  const periods = await api(`/wallets/${walletId}/periods`, { token });
  assert.equal(periods.status, 200);
  const archived = periods.json.data.periods.filter((p) => p.status === 'archived');
  assert.ok(archived.length >= 1, 'au moins une période archivée');
  const archivedTotals = archived[0].totals;
  assert.equal(archivedTotals.saved >= 10000, true, JSON.stringify({ archived: archived[0], periods: periods.json.data.periods }));

  // 3 user ops pré-reset (1 dépense + 2 épargne) + retrait + withdraw-all = 5
  const listAll = await api(`/wallets/${walletId}/transactions?all=1&limit=100`, { token });
  assert.equal(listAll.json.data.total, 5, 'les opérations archivées sont conservées');

  // 13. Undo 10 s : retour exact à l'état d'avant remise à zéro
  // (le backend attend l'identifiant de la NOUVELLE période active).
  const undo = await api(`/wallets/${walletId}/period/${reset.json.data.period.id}/undo`, {
    method: 'POST',
    token,
  });
  // Après annulation : l'état complet est restauré — épargne incluse (10000, pas 0).
  assert.equal(undo.status, 200);
  assert.equal(undo.json.data.wallet.balance, 93000);
  assert.equal(undo.json.data.wallet.initialAmount, 100000);
  assert.equal(undo.json.data.wallet.savingsAmount, 10000);

  // 14. Remise à zéro AVEC épargne remise à zéro
  const resetAll = await api(`/wallets/${walletId}/reset`, {
    method: 'POST',
    token,
    body: { includeSavings: true },
  });
  assert.equal(resetAll.status, 200);
  assert.equal(resetAll.json.data.wallet.balance, 0);
  assert.equal(resetAll.json.data.wallet.savingsAmount, 0);
  assert.equal(resetAll.json.data.wallet.initialAmount, 0);

  // 15. Les périodes restent accessibles après reset
  const periodsAfter = await api(`/wallets/${walletId}/periods`, { token });
  assert.equal(periodsAfter.status, 200);
  assert.ok(periodsAfter.json.data.periods.length >= 2);
});

test('validation des entrées : montants, types, catégories', async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet();

  const negative = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'expense', amount: -100, category: 'Alimentation', date: '2026-11-15', time: '10:00' },
  });
  assert.equal(negative.status, 400);

  const badType = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'savings_deposit', amount: 100, category: 'Épargne', date: '2026-11-15', time: '10:00' },
  });
  assert.equal(badType.status, 400, 'les opérations d’épargne passent par /savings/*');

  const badCategory = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'expense', amount: 100, category: 'Niche_invalide', date: '2026-11-15', time: '10:00' },
  });
  assert.equal(badCategory.status, 400);
});

test('les limites de budget supérieures aux entiers sûrs sont rejetées', async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet();

  const result = await api(`/wallets/${walletId}/budgets`, {
    method: 'POST',
    token,
    body: {
      category: 'Alimentation',
      limitAmount: Number.MAX_SAFE_INTEGER + 1,
    },
  });

  assert.equal(result.status, 400);
});

test('transactions antidatées et budgets restent isolés par mois civil', async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet();
  const today = new Date(`${TODAY}T00:00:00.000Z`);
  const currentStart = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), 1));
  const previousEnd = new Date(currentStart.getTime() - 86400000);
  const previousStart = new Date(Date.UTC(previousEnd.getUTCFullYear(), previousEnd.getUTCMonth(), 1));
  const iso = (date) => date.toISOString().slice(0, 10);
  const previousRange = { startDate: iso(previousStart), endDate: iso(previousEnd) };
  const currentRange = { startDate: iso(currentStart), endDate: iso(new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth() + 1, 0))) };

  const oldExpense = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST', token,
    body: { type: 'expense', amount: 3000, category: 'Alimentation', date: previousRange.endDate, time: '10:00' },
  });
  const currentExpense = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST', token,
    body: { type: 'expense', amount: 7000, category: 'Logement', date: TODAY, time: '11:00' },
  });
  assert.equal(oldExpense.status, 201, JSON.stringify(oldExpense.json));
  assert.equal(currentExpense.status, 201, JSON.stringify(currentExpense.json));
  assert.notEqual(oldExpense.json.data.transaction.periodId, currentExpense.json.data.transaction.periodId);

  for (const range of [previousRange, currentRange]) {
    const created = await api(`/wallets/${walletId}/budgets`, {
      method: 'POST', token,
      body: { category: range === previousRange ? 'Alimentation' : 'Logement', limitAmount: 10000, periodType: 'monthly', ...range },
    });
    assert.equal(created.status, 201, JSON.stringify(created.json));
  }

  const recurring = await api(`/wallets/${walletId}/budgets`, {
    method: 'POST', token,
    body: {
      category: 'Transport',
      limitAmount: 12000,
      periodType: 'monthly',
      isRecurring: true,
      ...previousRange,
    },
  });
  assert.equal(recurring.status, 201, JSON.stringify(recurring.json));
  assert.equal(recurring.json.data.budget.isRecurring, true);

  const previous = await api(
    `/wallets/${walletId}/budgets/summary?periodType=monthly&dateFrom=${previousRange.startDate}&dateTo=${previousRange.endDate}`,
    { token },
  );
  const current = await api(
    `/wallets/${walletId}/budgets/summary?periodType=monthly&dateFrom=${currentRange.startDate}&dateTo=${currentRange.endDate}`,
    { token },
  );
  assert.equal(previous.json.data.budgetSpent, 3000);
  assert.equal(current.json.data.budgetSpent, 7000);
  const carriedBudget = current.json.data.budgets.find((budget) => budget.category === 'Transport');
  assert.ok(carriedBudget, 'un budget récurrent est créé automatiquement dans le mois suivant');
  assert.equal(carriedBudget.limitAmount, 12000);
  assert.equal(carriedBudget.spent, 0, 'les opérations du mois précédent ne sont pas reportées');

  const selectedStats = await api(
    `/wallets/${walletId}/stats?periodType=monthly&dateFrom=${currentRange.startDate}&dateTo=${currentRange.endDate}`,
    { token },
  );
  assert.equal(selectedStats.json.data.totals.periodExpenses, 7000);
  assert.equal(selectedStats.json.data.byCategory.reduce((sum, item) => sum + item.total, 0), 7000);

  const selectedDashboard = await api(
    `/wallets/${walletId}/dashboard?periodType=monthly&dateFrom=${currentRange.startDate}&dateTo=${currentRange.endDate}`,
    { token },
  );
  assert.equal(selectedDashboard.json.data.totals.expenses, 7000);
  assert.ok(selectedDashboard.json.data.latestTransactions.every((tx) => tx.date >= currentRange.startDate && tx.date <= currentRange.endDate));

  const emptyMonth = { startDate: '2025-02-01', endDate: '2025-02-28' };
  const emptyStats = await api(
    `/wallets/${walletId}/stats?periodType=monthly&dateFrom=${emptyMonth.startDate}&dateTo=${emptyMonth.endDate}`,
    { token },
  );
  assert.equal(emptyStats.json.data.totals.periodExpenses, 0);
  assert.equal(emptyStats.json.data.totals.periodIncomes, 0);
  assert.deepEqual(emptyStats.json.data.byCategory, []);
  assert.ok(emptyStats.json.data.dailySeries.every((point) => point.expenses === 0));

  const emptyTransactions = await api(
    `/wallets/${walletId}/transactions?all=1&dateFrom=${emptyMonth.startDate}&dateTo=${emptyMonth.endDate}`,
    { token },
  );
  assert.equal(emptyTransactions.json.data.total, 0);
});

test('les statistiques hebdomadaires utilisent la semaine civile du lundi au dimanche', async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet();
  const today = new Date(`${TODAY}T00:00:00.000Z`);
  const monday = new Date(today);
  monday.setUTCDate(monday.getUTCDate() - ((monday.getUTCDay() + 6) % 7));
  const sunday = new Date(monday);
  sunday.setUTCDate(sunday.getUTCDate() + 6);
  const previousSunday = new Date(monday);
  previousSunday.setUTCDate(previousSunday.getUTCDate() - 1);
  const iso = (date) => date.toISOString().slice(0, 10);

  for (const [date, amount] of [[iso(previousSunday), 500], [iso(monday), 100], [iso(sunday), 200]]) {
    const created = await api(`/wallets/${walletId}/transactions`, {
      method: 'POST', token,
      body: { type: 'expense', amount, category: 'Alimentation', date, time: '10:00' },
    });
    assert.equal(created.status, 201, JSON.stringify(created.json));
  }

  const stats = await api(`/wallets/${walletId}/stats?period=week`, { token });
  assert.equal(stats.json.data.dateFrom, iso(monday));
  assert.equal(stats.json.data.dateTo, iso(sunday));
  assert.equal(stats.json.data.totals.periodExpenses, 300);
  assert.equal(stats.json.data.totals.averageDaily, 43);
});

test('rapport de plantage client (crash report) est accepté', async () => {
  app = await startApp();
  const res = await fetch(`${app.baseUrl}/client-errors`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ message: 'setState() called after dispose', stack: 'stack', screen: 'HomeScreen', platform: 'android', appVersion: '1.0.0' }),
  });
  assert.equal(res.status, 204);
});

test('restauration d’une période archivée avec des opérations en cours → refus 409', async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet();

  await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'expense', amount: 500, category: 'Alimentation', date: TODAY, time: '10:00' },
  });

  const reset = await api(`/wallets/${walletId}/reset`, {
    method: 'POST',
    token,
    body: { includeSavings: false },
  });
  assert.equal(reset.status, 200);

  // On crée un revenu sur la NOUVELLE période (solde = 0 après reset, revenu possible) :
  // la restauration doit être refusée car des opérations existent sur la période courante.
  await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'income', amount: 200, category: 'Salaire', date: TODAY, time: '11:00' },
  });

  const periods = await api(`/wallets/${walletId}/periods`, { token });
  const archived = periods.json.data.periods.find((p) => p.status === 'archived');
  const restore = await api(`/wallets/${walletId}/periods/${archived.id}/restore`, {
    method: 'POST',
    token,
  });
  assert.equal(restore.status, 409);
  assert.equal(restore.json.error.code, 'RESTORE_BLOCKED');
});

test('restauration d’une période archivée sur période courante vide → succès', async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet();

  await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'expense', amount: 1500, category: 'Logement', date: TODAY, time: '10:00' },
  });

  const reset = await api(`/wallets/${walletId}/reset`, {
    method: 'POST',
    token,
    body: { includeSavings: false },
  });
  assert.equal(reset.status, 200);

  const periods = await api(`/wallets/${walletId}/periods`, { token });
  const archived = periods.json.data.periods.find((p) => p.status === 'archived');
  const restore = await api(`/wallets/${walletId}/periods/${archived.id}/restore`, {
    method: 'POST',
    token,
  });
  assert.equal(restore.status, 200, JSON.stringify(restore.json));
  assert.equal(restore.json.data.wallet.balance, 98500);
  assert.equal(restore.json.data.wallet.initialAmount, 100000);

  // Les opérations de l'archive redeviennent visibles dans la liste active.
  const list = await api(`/wallets/${walletId}/transactions`, { token });
  assert.equal(list.json.data.total, 1);
  assert.equal(list.json.data.transactions[0].amount, 1500);
});

test("dépense supérieure au reste du budget -> 409 BUDGET_EXCEEDED", async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet(); // initial 100 000

  const income = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'income', amount: 50000, category: 'Salaire', date: TODAY, time: '09:00' },
  });
  assert.equal(income.status, 201);

  // Base = 100 000 + 50 000 = 150 000 ; on dépense 120 000 -> reste 30 000.
  const big = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'expense', amount: 120000, category: 'Alimentation', date: TODAY, time: '10:00' },
  });
  assert.equal(big.status, 201, JSON.stringify(big.json));

  const blocked = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'expense', amount: 30001, category: 'Alimentation', date: TODAY, time: '11:00' },
  });
  assert.equal(blocked.status, 409);
  assert.equal(blocked.json.error.code, 'BUDGET_EXCEEDED');

  // Reste exact (30000) : autorisé.
  const exact = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'expense', amount: 30000, category: 'Alimentation', date: TODAY, time: '12:00' },
  });
  assert.equal(exact.status, 201, JSON.stringify(exact.json));

  // Reste à 0 : toute dépense est refusée.
  const blockedAtZero = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'expense', amount: 1, category: 'Alimentation', date: TODAY, time: '13:00' },
  });
  assert.equal(blockedAtZero.status, 409);
  assert.equal(blockedAtZero.json.error.code, 'BUDGET_EXCEEDED');
});

test("modification : l'ancien montant est inclus dans le reste du budget", async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet(); // initial 100 000

  const created = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'expense', amount: 40000, category: 'Loisirs', date: TODAY, time: '10:00' },
  });
  assert.equal(created.status, 201);
  const txId = created.json.data.transaction.id;

  // Modifier vers un montant au-delà du reste (100 000) : refusé (409 BUDGET_EXCEEDED).
  const tooBig = await api(`/wallets/${walletId}/transactions/${txId}`, {
    method: 'PATCH',
    token,
    body: { type: 'expense', amount: 100001, category: 'Loisirs', date: TODAY, time: '10:00' },
  });
  assert.equal(tooBig.status, 409);
  assert.equal(tooBig.json.error.code, 'BUDGET_EXCEEDED');

  // Modification jusqu'au reste exact (100 000) : acceptée.
  const exact = await api(`/wallets/${walletId}/transactions/${txId}`, {
    method: 'PATCH',
    token,
    body: { type: 'expense', amount: 100000, category: 'Loisirs', date: TODAY, time: '10:00' },
  });
  assert.equal(exact.status, 200, JSON.stringify(exact.json));
  assert.equal(exact.json.data.transaction.amount, 100000);
});

test("revenus : non limités par le budget du mois", async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet(); // initial 100 000

  const income = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'income', amount: 5000000, category: 'Business', date: TODAY, time: '10:00' },
  });
  assert.equal(income.status, 201, JSON.stringify(income.json));
});

test('une catégorie homonyme avec un autre ID ne déclenche pas les alertes de budget', async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet();
  const today = new Date().toISOString().slice(0, 10);
  const [year, month] = today.split('-').map(Number);
  const startDate = `${year}-${String(month).padStart(2, '0')}-01`;
  const endDate = new Date(Date.UTC(year, month, 0)).toISOString().slice(0, 10);

  const budget = await api(`/wallets/${walletId}/budgets`, {
    method: 'POST',
    token,
    body: { category: 'Alimentation', limitAmount: 10000, periodType: 'monthly', startDate, endDate },
  });
  assert.equal(budget.status, 201);

  // Legacy installations can contain two category rows with the same label.
  // Spending on the other category must not advance this budget's thresholds.
  const otherCategoryId = require('crypto').randomUUID();
  await app.pool.query(
    `INSERT INTO categories (id, user_id, type, name, normalized_name, is_default, icon_key)
     VALUES ($1, NULL, 'expense', 'Alimentation', 'alimentation', true, 'food')`,
    [otherCategoryId],
  );
  const wrongCategoryExpense = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST', token,
    body: { type: 'expense', amount: 5000, categoryId: otherCategoryId, date: today, time: '09:00' },
  });
  assert.equal(wrongCategoryExpense.status, 201, JSON.stringify(wrongCategoryExpense.json));
  assert.equal((await api('/notifications', { token })).json.data.unreadCount, 0);
});

test('les franchissements de budget créent des notifications persistantes dédupliquées et privées', async () => {
  app = await startApp();
  const { token, walletId } = await setupWallet();
  const other = await setupWallet();
  const today = new Date().toISOString().slice(0, 10);
  const [year, month] = today.split('-').map(Number);
  const startDate = `${year}-${String(month).padStart(2, '0')}-01`;
  const endDate = new Date(Date.UTC(year, month, 0)).toISOString().slice(0, 10);
  const budget = await api(`/wallets/${walletId}/budgets`, {
    method: 'POST', token,
    body: { category: 'Alimentation', limitAmount: 10000, periodType: 'monthly', startDate, endDate },
  });
  assert.equal(budget.status, 201);

  const hub = require('../../src/services/notificationHub').initialize(app.server);
  const socket = new WebSocket(
    `${app.baseUrl.replace(/^http/, 'ws')}/notifications/ws`,
    { headers: { Authorization: `Bearer ${token}` } },
  );
  await Promise.race([
    once(socket, 'open'),
    new Promise((_, reject) => setTimeout(() => reject(new Error('WebSocket open timeout')), 2000)),
  ]);
  const messageEvent = Promise.race([
    once(socket, 'message'),
    new Promise((_, reject) => setTimeout(() => reject(new Error('WebSocket notification timeout')), 2000)),
  ]);
  const firstExpense = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST',
    token,
    body: { type: 'expense', amount: 5000, category: 'Alimentation', date: today, time: '10:00' },
  });
  assert.equal(firstExpense.status, 201, JSON.stringify(firstExpense.json));
  const [event] = await messageEvent;
  assert.equal(JSON.parse(event.toString()).notifications[0].threshold, 50);
  const repeatedCrossing = await api(`/wallets/${walletId}/transactions`, {
    method: 'POST', token,
    body: { type: 'expense', amount: 100, category: 'Alimentation', date: today, time: '10:01' },
  });
  assert.equal(repeatedCrossing.status, 201, JSON.stringify(repeatedCrossing.json));
  const socketClosed = once(socket, 'close');
  socket.close();
  await socketClosed;
  await new Promise((resolve) => hub.close(resolve));

  for (const amount of [2500, 1500, 1000, 100]) {
    const expense = await api(`/wallets/${walletId}/transactions`, {
      method: 'POST',
      token,
      body: { type: 'expense', amount, category: 'Alimentation', date: today, time: '10:00' },
    });
    assert.equal(expense.status, 201, JSON.stringify(expense.json));
  }

  const inbox = await api('/notifications', { token });
  assert.equal(inbox.status, 200);
  assert.equal(inbox.json.data.unreadCount, 5);
  assert.deepEqual(
    inbox.json.data.notifications.map((item) => item.threshold).sort((a, b) => a - b),
    [50, 75, 90, 100, 101],
  );
  assert.deepEqual(
    Object.fromEntries(inbox.json.data.notifications.map((item) => [item.threshold, item.severity])),
    { 50: 'info', 75: 'warning', 90: 'important', 100: 'reached', 101: 'exceeded' },
  );
  assert.equal((await api('/notifications', { token: other.token })).json.data.unreadCount, 0);

  const first = inbox.json.data.notifications[0];
  assert.equal((await api(`/notifications/${first.id}/read`, { method: 'PATCH', token: other.token })).status, 404);
  assert.equal((await api(`/notifications/${first.id}`, { method: 'DELETE', token: other.token })).status, 404);
  assert.equal((await api(`/notifications/${first.id}/read`, { method: 'PATCH', token })).status, 200);
  const refreshed = await api('/notifications', { token });
  assert.equal(refreshed.json.data.unreadCount, 4);
  assert.equal((await api(`/notifications/${first.id}`, { method: 'DELETE', token })).status, 200);
});
