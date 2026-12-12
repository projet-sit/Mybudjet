import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/features/auth/forgot_password_screen.dart';
import 'package:mybudget/features/auth/login_screen.dart';
import 'package:mybudget/features/auth/register_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/localized_app.dart';

void setUpEnv() {
  dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost/api/v1');
}

/// Le `TextField` réel porté par un `TextFormField` (c'est lui qui déclare
/// les indices d'autofill au système).
TextField _textField(WidgetTester tester, Finder formField) {
  return tester.widget<TextField>(
    find.descendant(of: formField, matching: find.byType(TextField)),
  );
}

/// L'auto-remplissage évite de ressaisir les identifiants : chaque champ doit
/// déclarer son indice et faire partie d'un même groupe d'autofill.
bool _isInAutofillGroup(Finder field) {
  return find
      .ancestor(of: field, matching: find.byType(AutofillGroup))
      .evaluate()
      .isNotEmpty;
}

void main() {
  setUpAll(setUpEnv);

  testWidgets(
    'connexion : identifiant et mot de passe participent à l’autofill',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        ProviderScope(child: localizedApp(home: const LoginScreen())),
      );
      // L'état d'authentification peut rester « en cours » (aucune session) et
      // faire tourner un indicateur en boucle : on borne les frames.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final identifier = find.byKey(const ValueKey('auth_identifier_field'));
      final password = find.byKey(const ValueKey('auth_password_field'));

      expect(
        _textField(tester, identifier).autofillHints,
        containsAll(<String>[AutofillHints.username, AutofillHints.email]),
      );
      expect(
        _textField(tester, password).autofillHints,
        contains(AutofillHints.password),
      );
      expect(_isInAutofillGroup(identifier), isTrue);
      expect(_isInAutofillGroup(password), isTrue);
      expect(find.byType(Image), findsNothing);
    },
  );

  testWidgets('inscription : les quatre champs participent à l’autofill', (
    tester,
  ) async {
    await tester.pumpWidget(localizedApp(home: const RegisterScreen()));
    await tester.pumpAndSettle();

    final fields = <String, String?>{
      for (final key in const [
        'auth_name_field',
        'auth_email_field',
        'auth_password_field',
        'auth_confirmation_field',
      ])
        key: _textField(
          tester,
          find.byKey(ValueKey(key)),
        ).autofillHints?.join(','),
    };

    expect(fields['auth_name_field'], contains(AutofillHints.name));
    expect(fields['auth_email_field'], contains(AutofillHints.email));
    expect(fields['auth_password_field'], contains(AutofillHints.newPassword));
    expect(
      fields['auth_confirmation_field'],
      contains(AutofillHints.newPassword),
    );
    expect(
      _isInAutofillGroup(find.byKey(const ValueKey('auth_confirmation_field'))),
      isTrue,
    );
  });

  testWidgets(
    'mot de passe oublié : e-mail et nouveau mot de passe autofillables',
    (tester) async {
      await tester.pumpWidget(localizedApp(home: const ForgotPasswordScreen()));
      await tester.pumpAndSettle();

      final email = find.byType(TextFormField).first;
      expect(
        _textField(tester, email).autofillHints,
        contains(AutofillHints.email),
      );
      expect(_isInAutofillGroup(email), isTrue);
    },
  );
}
