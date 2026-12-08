import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/features/auth/register_screen.dart';

void main() {
  testWidgets(
    'le formulaire reste parcourable sur petit écran et texte agrandi',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: const RegisterScreen(initialEmail: 'ulrich@example.com'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ulrich@example.com'), findsOneWidget);
      expect(
        find.text(
          '10 caractères minimum, une majuscule, une minuscule et un chiffre.',
        ),
        findsOneWidget,
      );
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
