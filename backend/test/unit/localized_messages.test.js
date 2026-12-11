const test = require('node:test');
const assert = require('node:assert/strict');
const {
  resolveLanguage,
  translateMessage,
} = require('../../src/utils/localizedMessages');
const { errorHandler, notFoundHandler } = require('../../src/middlewares/errorHandler');

const reqWith = (acceptLanguage) => ({
  headers: acceptLanguage === undefined ? {} : { 'accept-language': acceptLanguage },
  method: 'GET',
  originalUrl: '/api/v1/inconnu',
  requestId: 'test-request',
});

const capture = () => {
  const res = {
    statusCode: null,
    body: null,
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(payload) {
      this.body = payload;
      return this;
    },
  };
  return res;
};

test('resolveLanguage defaults to French', () => {
  assert.equal(resolveLanguage(reqWith(undefined)), 'fr');
  assert.equal(resolveLanguage({ headers: {} }), 'fr');
  assert.equal(resolveLanguage(null), 'fr');
  assert.equal(resolveLanguage(reqWith('de-DE,de;q=0.9')), 'fr');
  assert.equal(resolveLanguage(reqWith('fr-FR,fr;q=0.9,en;q=0.8')), 'fr');
});

test('resolveLanguage picks English only when it comes first', () => {
  assert.equal(resolveLanguage(reqWith('en')), 'en');
  assert.equal(resolveLanguage(reqWith('en-US,en;q=0.9')), 'en');
  assert.equal(resolveLanguage(reqWith('en,fr;q=0.9')), 'en');
  // Le français reste prioritaire : pas de bascule silencieuse.
  assert.equal(resolveLanguage(reqWith('fr,en;q=0.9')), 'fr');
});

test('translates known messages into English only when requested', () => {
  const message = 'Numéro de téléphone requis';
  assert.equal(translateMessage(message, 'en'), 'Phone number required');
  assert.equal(translateMessage(message, 'fr'), message);
  assert.equal(translateMessage(message, 'de'), message);
  // Message absent du répertoire : on ne casse jamais la réponse.
  assert.equal(translateMessage('Message inconnu du serveur', 'en'), 'Message inconnu du serveur');
  assert.equal(translateMessage('', 'en'), '');
});

test('keeps the typographic apostrophes of the source messages', () => {
  const message = 'Cette action est réservée au propriétaire de l’entreprise';
  assert.equal(
    translateMessage(message, 'en'),
    'This action is reserved for the business owner',
  );
});

test('translates interpolated messages while keeping their values', () => {
  assert.equal(
    translateMessage('Le montant doit être un entier valide', 'en'),
    'The amount must be a valid integer',
  );
  assert.equal(
    translateMessage('Le montant doit être un entier valide', 'fr'),
    'Le montant doit être un entier valide',
  );
  assert.equal(
    translateMessage('price doit être un entier valide', 'en'),
    'price must be a valid integer',
  );
  assert.equal(
    translateMessage('La date de début doit être une date valide au format AAAA-MM-JJ', 'en'),
    'The start date must be a valid date in YYYY-MM-DD format',
  );
  assert.equal(
    translateMessage('email est requis (maximum 255 caractères)', 'en'),
    'email is required (maximum 255 characters)',
  );
  assert.equal(
    translateMessage('Il ne reste que 1500 FCFA à ajouter sur cet objectif', 'en'),
    'Only 1500 FCFA left to add to this goal',
  );
  assert.equal(
    translateMessage('Quantité invalide à la ligne 3', 'en'),
    'Invalid quantity on line 3',
  );
  assert.equal(
    translateMessage('Route introuvable : POST /api/v1/inconnu', 'en'),
    'Route not found: POST /api/v1/inconnu',
  );
  assert.equal(
    translateMessage(
      'Attention : vous avez consommé 90% de votre budget Alimentation.',
      'en',
    ),
    'Warning: you have spent 90% of your budget Alimentation.',
  );
});

test('notFoundHandler localizes the route message', () => {
  const res = capture();
  notFoundHandler(reqWith('en-US'), res);

  assert.equal(res.statusCode, 404);
  assert.equal(res.body.success, false);
  assert.equal(res.body.error.code, 'NOT_FOUND');
  assert.equal(
    res.body.error.message,
    'Route not found: GET /api/v1/inconnu',
  );
});

test('errorHandler localizes validation and internal messages', () => {
  const validation = capture();
  errorHandler(
    { statusCode: 400, code: 'VALIDATION_ERROR', message: 'Numéro de téléphone requis' },
    reqWith('en'),
    validation,
    () => {},
  );
  assert.equal(validation.statusCode, 400);
  assert.equal(validation.body.error.message, 'Phone number required');

  const internal = capture();
  errorHandler(
    { statusCode: 500, message: 'Erreur interne du serveur' },
    reqWith('en'),
    internal,
    () => {},
  );
  assert.equal(internal.statusCode, 500);
  assert.equal(internal.body.error.message, 'Internal server error');

  // Sans en-tête, le message d'origine est conservé.
  const french = capture();
  errorHandler(
    { statusCode: 400, code: 'VALIDATION_ERROR', message: 'Numéro de téléphone requis' },
    reqWith(undefined),
    french,
    () => {},
  );
  assert.equal(french.body.error.message, 'Numéro de téléphone requis');
});
