import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/core/utils/password_policy.dart';
import 'package:mybudget/l10n/ui_copy.dart';

import 'helpers/localized_app.dart';

/// Mots identiques en français et en anglais.
const _sameInBothLanguages = {
  'Actions',
  'Budget',
  'Budgets',
  'Date',
  'English',
  'Export',
  'Finances',
  'Notifications',
  'Options',
  'Stats',
  'Type',
};

/// Lit [uiCopy] dans une vraie app localisée, comme les écrans.
Future<String> _translate(
  WidgetTester tester, {
  required String text,
  required Locale locale,
  String? english,
}) async {
  late String result;
  await tester.pumpWidget(
    localizedApp(
      locale: locale,
      home: Builder(
        builder: (context) {
          result = uiCopy(context, text, english: english);
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return result;
}

void main() {
  group('uiCopy', () {
    testWidgets('garde le texte français par défaut', (tester) async {
      expect(
        await _translate(tester, text: 'Reste', locale: testFrench),
        'Reste',
      );
    });

    testWidgets('traduit les clés connues en anglais', (tester) async {
      expect(
        await _translate(tester, text: 'Reste', locale: testEnglish),
        'Remaining',
      );
      expect(
        await _translate(tester, text: 'Aucune opération pour le moment',
            locale: testEnglish),
        'No transactions yet',
      );
    });

    testWidgets('privilégie la traduction fournie (valeurs interpolées)',
        (tester) async {
      expect(
        await _translate(
          tester,
          text: '5 opérations en attente de synchronisation',
          english: '5 transactions waiting to sync',
          locale: testEnglish,
        ),
        '5 transactions waiting to sync',
      );
      expect(
        await _translate(
          tester,
          text: 'Reste',
          english: 'Available',
          locale: testEnglish,
        ),
        'Available',
      );
    });

    testWidgets('laisse un texte inconnu inchangé', (tester) async {
      expect(
        await _translate(tester, text: 'Texte inconnu', locale: testEnglish),
        'Texte inconnu',
      );
    });
  });

  group('dictionnaire des textes hérités', () {
    test('aucune valeur vide', () {
      for (final entry in uiCopyEntriesForTesting.entries) {
        expect(entry.value.trim(), isNotEmpty, reason: entry.key);
      }
    });

    test('aucune traduction n’est restée en français', () {
      final frenchAccents = RegExp('[éèàçùôîêûœ]');
      final leftovers = uiCopyEntriesForTesting.entries
          .where((entry) => frenchAccents.hasMatch(entry.value))
          .map((entry) => '${entry.key} → ${entry.value}')
          .toList();
      expect(leftovers, isEmpty);
    });

    test('les valeurs diffèrent de la clé, sauf mots identiques', () {
      final untranslated = uiCopyEntriesForTesting.entries
          .where((entry) => entry.key == entry.value)
          .map((entry) => entry.key)
          .where((key) => !_sameInBothLanguages.contains(key))
          .toList();
      expect(untranslated, isEmpty);
    });

    test('les messages de mot de passe sont couverts', () {
      final entries = uiCopyEntriesForTesting;
      for (final password in ['court', 'Aa1${'x' * 70}']) {
        final message = passwordValidationError(password);
        expect(message, isNotNull);
        expect(
          entries.containsKey(message),
          isTrue,
          reason: 'Message non traduit : $message',
        );
      }
      // Une erreur affichée par les écrans d’authentification.
      expect(entries.containsKey('Le serveur rencontre un problème — réessaie dans un instant'), isTrue);
      expect(entries.containsKey('Synchronisation indisponible — réessayez'), isTrue);
      expect(entries.containsKey('Synchronisation indisponible et aucune donnée enregistrée'), isTrue);
    });
  });
}
