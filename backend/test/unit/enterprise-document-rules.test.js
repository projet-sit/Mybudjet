const test = require('node:test');
const assert = require('node:assert/strict');
const { normalizeDocument } = require('../../src/services/enterpriseDocumentService');
const ApiError = require('../../src/utils/ApiError');

const profile = {
  template: 'modern',
  accent_color: '#176B5B',
  document_language: 'fr',
  currency: 'XOF',
  accepted_payments: [],
};

function documentWith(lines, overrides = {}) {
  return normalizeDocument({
    documentType: 'invoice',
    issueDate: '2026-12-01',
    dueDate: '2026-12-31',
    client: { name: 'Client de test' },
    lines,
    taxBps: 1800,
    ...overrides,
  }, profile);
}

test('calcule les quantités fractionnaires, remises et TVA en XOF entier', () => {
  const doc = documentWith([{
    description: 'Réparation caféière — pièce n°1',
    quantity: '1,5',
    unitPrice: 1001,
    discountType: 'percent',
    discount: 1000,
  }]);
  assert.equal(doc.lines[0].subtotalXof, 1502);
  assert.equal(doc.lines[0].discountXof, 150);
  assert.deepEqual({
    subtotal: doc.subtotalXof,
    discount: doc.discountsXof,
    tax: doc.taxXof,
    total: doc.totalXof,
  }, { subtotal: 1502, discount: 150, tax: 243, total: 1595 });
});

test('accepte 50 lignes et des désignations longues avec accents', () => {
  const description = 'Équipement de démonstration très détaillé '.repeat(6).slice(0, 300);
  const doc = documentWith(Array.from({ length: 50 }, (_, index) => ({
    description: `${index + 1} — ${description}`,
    quantity: '2',
    unitPrice: 1_250_000,
  })));
  assert.equal(doc.lines.length, 50);
  assert.equal(doc.subtotalXof, 125_000_000);
  assert.equal(doc.totalXof, 147_500_000);
});

test('refuse les quantités et montants dépassant la précision entière sûre', () => {
  assert.throws(
    () => documentWith([{ description: 'Montant extrême', quantity: '1000000', unitPrice: 1_000_000_000_000 }]),
    (error) => error instanceof ApiError && /Montant trop élevé/.test(error.message),
  );
  assert.throws(
    () => documentWith([{ description: 'Remise excessive', quantity: 1, unitPrice: 100, discount: 101 }]),
    (error) => error instanceof ApiError,
  );
});
