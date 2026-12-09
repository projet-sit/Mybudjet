// Tests e2e : financier entreprise (comptes + transactions pro), soldes
// atomiques, isolation stricte avec l'espace personnel et entre comptes.
// Lancement : npm run test:e2e

const { test, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const { startApp } = require('./setup.e2e');

let app = null;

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
    // Réponses sans corps.
  }
  return { status: response.status, json };
};

const register = async (label) => {
  const email = `fin_${label}_${Date.now()}_${Math.floor(Math.random() * 1e6)}@mybudget.app`;
  const res = await api('/auth/register', {
    method: 'POST',
    body: { displayName: `Test ${label}`, email, password: 'StrongPass123' },
  });
  assert.equal(res.status, 201, 'register doit aboutir');
  return res.json.data.tokens.accessToken;
};

/** Crée le profil d'entreprise (active l'essai 14 jours). */
const createProfile = async (token, name = 'SARL Test') => {
  const res = await api('/enterprise/profile', { method: 'PUT', token, body: { name } });
  assert.equal(res.status, 200, 'le profil doit être enregistré');
  return res.json.data.profile;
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

test('accès refusé sans jeton, et 409 tant que le profil entreprise est absent', async () => {
  app = await startApp();

  const anonymous = await api('/enterprise/accounts');
  assert.equal(anonymous.status, 401);

  const token = await register('noprofile');
  const res = await api('/enterprise/accounts', { token });
  assert.equal(res.status, 409);
  assert.equal(res.json.error.code, 'ENTERPRISE_PROFILE_REQUIRED');

  const summary = await api('/enterprise/finance/summary', { token });
  assert.equal(summary.status, 409);
});

test('comptes : compte par défaut au premier accès, création, renommage, suppression', async () => {
  app = await startApp();
  const token = await register('accounts');
  await createProfile(token);

  // Premier accès : un compte par défaut, et un seul (idempotent).
  const first = await api('/enterprise/accounts', { token });
  assert.equal(first.status, 200);
  assert.equal(first.json.data.accounts.length, 1);
  assert.equal(first.json.data.accounts[0].name, 'Caisse principale');
  assert.equal(first.json.data.accounts[0].balance, 0);

  const again = await api('/enterprise/accounts', { token });
  assert.equal(again.json.data.accounts.length, 1, 'pas de doublon au rechargement');

  // Création d'un compte avec solde initial.
  const created = await api('/enterprise/accounts', {
    method: 'POST',
    token,
    body: { name: 'Banque UBA', initialAmount: 250000 },
  });
  assert.equal(created.status, 201);
  assert.equal(created.json.data.account.balance, 250000);

  // Validations.
  const emptyName = await api('/enterprise/accounts', { method: 'POST', token, body: { name: '  ' } });
  assert.equal(emptyName.status, 400);
  const negative = await api('/enterprise/accounts', {
    method: 'POST',
    token,
    body: { name: 'Banque', initialAmount: -10 },
  });
  assert.equal(negative.status, 400);
  const float = await api('/enterprise/accounts', {
    method: 'POST',
    token,
    body: { name: 'Banque', initialAmount: 12.5 },
  });
  assert.equal(float.status, 400, 'les montants doivent être des entiers');

  // Renommage.
  const bankId = created.json.data.account.id;
  const renamed = await api(`/enterprise/accounts/${bankId}`, {
    method: 'PATCH',
    token,
    body: { name: 'Banque UBA Cotonou' },
  });
  assert.equal(renamed.status, 200);
  assert.equal(renamed.json.data.account.name, 'Banque UBA Cotonou');

  // Suppression d'un compte vide.
  const removed = await api(`/enterprise/accounts/${bankId}`, { method: 'DELETE', token });
  assert.equal(removed.status, 200);

  const missing = await api(`/enterprise/accounts/${bankId}`, { method: 'PATCH', token, body: { name: 'X' } });
  assert.equal(missing.status, 404);
});

test('transactions : soldes mis à jour atomiquement, plafond à zéro, validations', async () => {
  app = await startApp();
  const token = await register('balances');
  await createProfile(token);
  const accounts = await api('/enterprise/accounts', { token });
  const accountId = accounts.json.data.accounts[0].id;

  const income = await api('/enterprise/transactions', {
    method: 'POST',
    token,
    body: { accountId, type: 'income', amount: 50000, label: 'Vente boutique', occurredOn: '2026-12-01' },
  });
  assert.equal(income.status, 201);
  assert.equal(income.json.data.transaction.amountXof, 50000);

  const expense = await api('/enterprise/transactions', {
    method: 'POST',
    token,
    body: { accountId, type: 'expense', amount: 20000, label: 'Achat stock', category: 'Achats' },
  });
  assert.equal(expense.status, 201);

  let list = await api('/enterprise/transactions', { token });
  assert.equal(list.json.data.transactions.length, 2);
  assert.deepEqual(list.json.data.summary, { count: 2, incomeXof: 50000, expenseXof: 20000 });

  // Solde : 50 000 − 20 000 = 30 000.
  let current = await api('/enterprise/accounts', { token });
  assert.equal(current.json.data.accounts[0].balance, 30000);

  // Dépense supérieure au solde : refusée, solde inchangé.
  const tooMuch = await api('/enterprise/transactions', {
    method: 'POST',
    token,
    body: { accountId, type: 'expense', amount: 999999, label: 'Trop cher' },
  });
  assert.equal(tooMuch.status, 409);
  assert.equal(tooMuch.json.error.code, 'INSUFFICIENT_BALANCE');
  current = await api('/enterprise/accounts', { token });
  assert.equal(current.json.data.accounts[0].balance, 30000, 'solde inchangé après refus');

  // Validations.
  const badType = await api('/enterprise/transactions', {
    method: 'POST',
    token,
    body: { accountId, type: 'autre', amount: 100, label: 'X' },
  });
  assert.equal(badType.status, 400);
  const zero = await api('/enterprise/transactions', {
    method: 'POST',
    token,
    body: { accountId, type: 'income', amount: 0, label: 'X' },
  });
  assert.equal(zero.status, 400);
  const noLabel = await api('/enterprise/transactions', {
    method: 'POST',
    token,
    body: { accountId, type: 'income', amount: 100, label: '' },
  });
  assert.equal(noLabel.status, 400);
  const unknownAccount = await api('/enterprise/transactions', {
    method: 'POST',
    token,
    body: { accountId: '00000000-0000-4000-8000-000000000000', type: 'income', amount: 100, label: 'X' },
  });
  assert.equal(unknownAccount.status, 404);
  const badDate = await api('/enterprise/transactions', {
    method: 'POST',
    token,
    body: { accountId, type: 'income', amount: 100, label: 'X', occurredOn: '01/12/2026' },
  });
  assert.equal(badDate.status, 400);

  // Filtres + résumé.
  const filtered = await api('/enterprise/transactions?type=expense', { token });
  assert.equal(filtered.json.data.transactions.length, 1);
  const ranged = await api('/enterprise/transactions?from=2026-12-02', { token });
  assert.equal(ranged.json.data.transactions.length, 1, 'la dépense datée d’aujourd’hui seule');

  const summary = await api('/enterprise/finance/summary', { token });
  assert.equal(summary.status, 200);
  assert.deepEqual(summary.json.data, {
    accountsCount: 1,
    balanceXof: 30000,
    incomeXof: 50000,
    expenseXof: 20000,
    netXof: 30000,
    transactionsCount: 2,
  });

  // Lien vers un document inexistant : 404.
  const badDoc = await api('/enterprise/transactions', {
    method: 'POST',
    token,
    body: { accountId, type: 'income', amount: 100, label: 'X', documentId: '00000000-0000-4000-8000-000000000001' },
  });
  assert.equal(badDoc.status, 404);
});

test('mise à jour et suppression de transaction inversent correctement le solde', async () => {
  app = await startApp();
  const token = await register('revert');
  await createProfile(token);
  const accounts = await api('/enterprise/accounts', { token });
  const accountId = accounts.json.data.accounts[0].id;

  const income = await api('/enterprise/transactions', {
    method: 'POST',
    token,
    body: { accountId, type: 'income', amount: 50000, label: 'Prestation' },
  });
  const expense = await api('/enterprise/transactions', {
    method: 'POST',
    token,
    body: { accountId, type: 'expense', amount: 20000, label: 'Carburant' },
  });
  const incomeId = income.json.data.transaction.id;
  const expenseId = expense.json.data.transaction.id;

  // Modification : dépense 20 000 → 10 000 (solde 30 000 → 40 000).
  const patched = await api(`/enterprise/transactions/${expenseId}`, {
    method: 'PATCH',
    token,
    body: { amount: 10000 },
  });
  assert.equal(patched.status, 200);
  assert.equal(patched.json.data.transaction.amountXof, 10000);
  let current = await api('/enterprise/accounts', { token });
  assert.equal(current.json.data.accounts[0].balance, 40000);

  // Passage revenu → dépense : annuler l'ancien effet (−50 000) ferait
  // passer le solde sous zéro → refusé, solde et transaction inchangés.
  const flipped = await api(`/enterprise/transactions/${incomeId}`, {
    method: 'PATCH',
    token,
    body: { type: 'expense' },
  });
  assert.equal(flipped.status, 409);
  assert.equal(flipped.json.error.code, 'INSUFFICIENT_BALANCE');
  current = await api('/enterprise/accounts', { token });
  assert.equal(current.json.data.accounts[0].balance, 40000, 'solde inchangé après refus');
  const stillIncome = await api('/enterprise/transactions', { token });
  assert.equal(
    stillIncome.json.data.transactions.find((t) => t.id === incomeId).type,
    'income',
    'la transaction reste un revenu après refus',
  );

  // Suppression de la dépense : +10 000 re-crédités (solde 40 000 → 50 000).
  const removedExpense = await api(`/enterprise/transactions/${expenseId}`, { method: 'DELETE', token });
  assert.equal(removedExpense.status, 200);
  current = await api('/enterprise/accounts', { token });
  assert.equal(current.json.data.accounts[0].balance, 50000);

  // Suppression du compte contenant encore des transactions : refusée.
  const notEmpty = await api(`/enterprise/accounts/${accountId}`, { method: 'DELETE', token });
  assert.equal(notEmpty.status, 409);
  assert.equal(notEmpty.json.error.code, 'ACCOUNT_NOT_EMPTY');

  // Transaction inexistante : 404.
  const missing = await api('/enterprise/transactions/00000000-0000-4000-8000-000000000099', {
    method: 'DELETE',
    token,
  });
  assert.equal(missing.status, 404);
});

test('isolation stricte : un compte ne voit jamais les données d’un autre', async () => {
  app = await startApp();
  const tokenA = await register('isoA');
  const tokenB = await register('isoB');
  await createProfile(tokenA, 'Entreprise A');
  await createProfile(tokenB, 'Entreprise B');

  const accountsA = await api('/enterprise/accounts', { token: tokenA });
  const accountA = accountsA.json.data.accounts[0];
  const txA = await api('/enterprise/transactions', {
    method: 'POST',
    token: tokenA,
    body: { accountId: accountA.id, type: 'income', amount: 75000, label: 'Secret A' },
  });
  assert.equal(txA.status, 201);

  // B a son propre compte par défaut — jamais celui de A.
  const accountsB = await api('/enterprise/accounts', { token: tokenB });
  assert.equal(accountsB.json.data.accounts.length, 1);
  assert.notEqual(accountsB.json.data.accounts[0].id, accountA.id);

  // B ne voit ni les transactions ni le résumé de A.
  const listB = await api('/enterprise/transactions', { token: tokenB });
  assert.equal(listB.json.data.transactions.length, 0);
  const summaryB = await api('/enterprise/finance/summary', { token: tokenB });
  assert.equal(summaryB.json.data.incomeXof, 0);

  // B ne peut ni modifier ni supprimer les ressources de A (404, pas 403 :
  // l'existence même des ressources d'autrui n'est pas révélée).
  const stealAccount = await api(`/enterprise/accounts/${accountA.id}`, {
    method: 'PATCH',
    token: tokenB,
    body: { name: 'Pillé' },
  });
  assert.equal(stealAccount.status, 404);
  const stealTx = await api(`/enterprise/transactions/${txA.json.data.transaction.id}`, {
    method: 'DELETE',
    token: tokenB,
  });
  assert.equal(stealTx.status, 404);

  // A voit toujours ses données intactes.
  const listA = await api('/enterprise/transactions', { token: tokenA });
  assert.equal(listA.json.data.transactions.length, 1);
  assert.equal(listA.json.data.transactions[0].label, 'Secret A');
});
