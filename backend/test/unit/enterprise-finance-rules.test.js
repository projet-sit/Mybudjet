const test = require('node:test');
const assert = require('node:assert/strict');
const {
  normalizeAccountInput,
  normalizeTransactionInput,
  normalizeTransactionPatch,
  normalizeAccountPatch,
} = require('../../src/services/enterpriseFinanceService');

const ACCOUNT = '11111111-1111-4111-8111-111111111111';
const DOCUMENT = '22222222-2222-4222-8222-222222222222';

function expectValidation(fn) {
  try {
    fn();
  } catch (error) {
    assert.equal(error.code, 'VALIDATION_ERROR', 'erreur de validation attendue');
    assert.equal(error.statusCode, 400);
    return error;
  }
  assert.fail('une validation doit échouer');
}

test('compte : nom requis, montant initial entier et positif', () => {
  assert.deepEqual(normalizeAccountInput({ name: '  Banque UBA  ', initialAmount: '250000' }), {
    name: 'Banque UBA',
    initialAmount: 250000,
  });
  // Montant absent → 0.
  assert.equal(normalizeAccountInput({ name: 'Caisse' }).initialAmount, 0);

  expectValidation(() => normalizeAccountInput({ name: '   ' }));
  expectValidation(() => normalizeAccountInput({ name: 'x'.repeat(101) }));
  expectValidation(() => normalizeAccountInput({ name: 'Banque', initialAmount: -1 }));
  expectValidation(() => normalizeAccountInput({ name: 'Banque', initialAmount: 12.5 }));
  expectValidation(() => normalizeAccountInput({ name: 'Banque', initialAmount: 'abc' }));
  expectValidation(() => normalizeAccountInput({ name: 'Banque', initialAmount: 1e15 }));
});

test('transaction : type encadré, montant entier > 0, dates et UUID valides', () => {
  const tx = normalizeTransactionInput({
    accountId: ACCOUNT,
    type: 'expense',
    amount: '1500',
    label: '  Achat stock  ',
    category: 'Achats',
    occurredOn: '2026-12-01',
    documentId: DOCUMENT,
  });
  assert.deepEqual(tx, {
    accountId: ACCOUNT,
    type: 'expense',
    amount: 1500,
    label: 'Achat stock',
    category: 'Achats',
    occurredOn: '2026-12-01',
    documentId: DOCUMENT,
  });

  // Défauts : catégorie vide, date null (→ CURRENT_DATE côté SQL), sans facture.
  const minimal = normalizeTransactionInput({ accountId: ACCOUNT, type: 'income', amount: 1, label: 'X' });
  assert.equal(minimal.category, '');
  assert.equal(minimal.occurredOn, null);
  assert.equal(minimal.documentId, null);

  expectValidation(() => normalizeTransactionInput({ accountId: 'pas-un-uuid', type: 'income', amount: 1, label: 'X' }));
  expectValidation(() => normalizeTransactionInput({ accountId: ACCOUNT, type: 'gain', amount: 1, label: 'X' }));
  expectValidation(() => normalizeTransactionInput({ accountId: ACCOUNT, type: 'income', amount: 0, label: 'X' }));
  expectValidation(() => normalizeTransactionInput({ accountId: ACCOUNT, type: 'income', amount: -5, label: 'X' }));
  expectValidation(() => normalizeTransactionInput({ accountId: ACCOUNT, type: 'income', amount: 1.5, label: 'X' }));
  expectValidation(() => normalizeTransactionInput({ accountId: ACCOUNT, type: 'income', amount: 1, label: '' }));
  expectValidation(() => normalizeTransactionInput({ accountId: ACCOUNT, type: 'income', amount: 1, label: 'x'.repeat(181) }));
  expectValidation(() => normalizeTransactionInput({ accountId: ACCOUNT, type: 'income', amount: 1, label: 'X', occurredOn: '2026-13-45' }));
  expectValidation(() => normalizeTransactionInput({ accountId: ACCOUNT, type: 'income', amount: 1, label: 'X', occurredOn: '01/12/2026' }));
  expectValidation(() => normalizeTransactionInput({ accountId: ACCOUNT, type: 'income', amount: 1, label: 'X', documentId: 'invalide' }));
});

test('patch de transaction : seuls les champs fournis sont validés', () => {
  assert.deepEqual(normalizeTransactionPatch({ amount: 2500 }), { amount: 2500 });
  assert.deepEqual(normalizeTransactionPatch({ label: 'Nouveau libellé' }), { label: 'Nouveau libellé' });
  assert.deepEqual(normalizeTransactionPatch({ documentId: null }), { documentId: null });
  assert.deepEqual(normalizeTransactionPatch({}), {}, 'patch vide = aucun changement');

  expectValidation(() => normalizeTransactionPatch({ amount: 0 }));
  expectValidation(() => normalizeTransactionPatch({ type: 'reverse' }));
  expectValidation(() => normalizeTransactionPatch({ occurredOn: 'hier' }));
  expectValidation(() => normalizeTransactionPatch({ accountId: 'xyz' }));
  expectValidation(() => normalizeTransactionPatch({ label: '' }));
});

test('patch de compte : renommage seul, nom requis si présent', () => {
  assert.deepEqual(normalizeAccountPatch({ name: ' Banque du Bénin ' }), { name: 'Banque du Bénin' });
  assert.deepEqual(normalizeAccountPatch({}), {});
  assert.deepEqual(normalizeAccountPatch({ initialAmount: 100 }), {}, 'le solde initial ne se modifie pas');
  expectValidation(() => normalizeAccountPatch({ name: '' }));
});
