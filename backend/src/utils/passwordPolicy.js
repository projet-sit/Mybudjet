const ApiError = require('./ApiError');

const MIN_PASSWORD_CHARACTERS = 10;
// bcrypt processes only the first 72 UTF-8 bytes; reject longer input rather
// than silently treating different passwords as equivalent.
const MAX_PASSWORD_BYTES = 72;
const MESSAGE =
  'Le mot de passe doit contenir au moins 10 caractères, une majuscule, une minuscule et un chiffre (72 octets maximum)';

function validatePassword(password, field = 'password') {
  if (
    typeof password !== 'string' ||
    Array.from(password).length < MIN_PASSWORD_CHARACTERS ||
    Buffer.byteLength(password, 'utf8') > MAX_PASSWORD_BYTES ||
    !/[a-z]/.test(password) ||
    !/[A-Z]/.test(password) ||
    !/\d/.test(password)
  ) {
    throw ApiError.validation(MESSAGE, { field });
  }
  return password;
}

module.exports = { validatePassword, MIN_PASSWORD_CHARACTERS, MAX_PASSWORD_BYTES };
