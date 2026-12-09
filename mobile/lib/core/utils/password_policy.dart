import 'dart:convert';

/// Shared rules for every mobile flow that creates a new password.
/// Login remains compatible with existing credentials.
String? passwordValidationError(String password) {
  if (utf8.encode(password).length > 72) {
    return 'Le mot de passe ne peut pas dépasser 72 octets';
  }
  if (password.runes.length < 10 ||
      !RegExp(r'[a-z]').hasMatch(password) ||
      !RegExp(r'[A-Z]').hasMatch(password) ||
      !RegExp(r'\d').hasMatch(password)) {
    return '10 caractères minimum, avec une majuscule, une minuscule et un chiffre';
  }
  return null;
}
