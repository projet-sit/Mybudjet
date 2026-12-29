import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/features/auth/register_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/localized_app.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:3000/api/v1');
  });

  testWidgets('registration screen follows the selected English locale', (
    tester,
  ) async {
    await tester.pumpWidget(
      localizedApp(locale: testEnglish, home: const RegisterScreen()),
    );
    await tester.pump();

    expect(find.text('Create an account'), findsOneWidget);
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Email or phone'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);
    expect(find.text('MyBudget'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('refuse en ligne les mots de passe dépassant 72 octets', (
    tester,
  ) async {
    await tester.pumpWidget(localizedApp(home: const RegisterScreen()));
    await tester.pump();

    await tester.enterText(
      find.byKey(const ValueKey('auth_password_field')),
      'Aa1${'x' * 70}',
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Le mot de passe ne peut pas dépasser 72 octets'),
      findsOneWidget,
    );
  });

  testWidgets(
    'le formulaire reste parcourable sur petit écran et texte agrandi',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        localizedApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: const RegisterScreen(initialEmail: 'ulrich@example.com'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ulrich@example.com'), findsOneWidget);
      expect(find.textContaining('10 caractères minimum'), findsOneWidget);
      expect(find.textContaining('72 octets maximum'), findsOneWidget);
      expect(find.byTooltip('Afficher le mot de passe'), findsOneWidget);
      expect(
        find.byTooltip('Afficher la confirmation du mot de passe'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Créer mon compte'));
      await tester.pumpAndSettle();
      expect(find.text('Créer mon compte'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
