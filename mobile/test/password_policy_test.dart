import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/core/utils/password_policy.dart';

void main() {
  test('accepts a password that matches the account policy', () {
    expect(passwordValidationError('StrongPass123'), isNull);
  });

  test('requires ten characters, mixed case and a digit', () {
    for (final password in [
      'Abc123',
      'lowercase123',
      'UPPERCASE123',
      'NoDigitsHere',
    ]) {
      expect(passwordValidationError(password), isNotNull);
    }
  });

  test('limits the password to 72 UTF-8 bytes', () {
    expect(
      passwordValidationError('Aa1${List.filled(69, 'x').join()}'),
      isNull,
    );
    expect(
      passwordValidationError('Aa1${List.filled(35, 'é').join()}'),
      isNotNull,
    );
  });
}
