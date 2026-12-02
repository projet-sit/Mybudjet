import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/core/utils/category_names.dart';
import 'package:mybudget/l10n/app_localizations.dart';
import 'package:mybudget/l10n/privacy_policy_content.dart';

void main() {
  test(
    'default categories are translated for display, without changing stored names',
    () {
      final english = lookupAppLocalizations(const Locale('en'));
      expect(localizeCategoryName('Alimentation', english), 'Food');
      expect(localizeCategoryName('Salaire', english), 'Salary');
      expect(
        localizeCategoryName('Catégorie perso', english),
        'Catégorie perso',
      );

      final french = lookupAppLocalizations(const Locale('fr'));
      expect(localizeCategoryName('Alimentation', french), 'Alimentation');
    },
  );

  test('privacy policy is available in French and English', () {
    final french = PrivacyPolicyCopy.forLocale(
      lookupAppLocalizations(const Locale('fr')),
    );
    final english = PrivacyPolicyCopy.forLocale(
      lookupAppLocalizations(const Locale('en')),
    );
    expect(french.sections.length, english.sections.length);
    expect(french.title, contains('confidentialité'));
    expect(english.title, contains('Privacy policy'));
    expect(english.sections.first.paragraphs.first, startsWith('This policy'));
  });
}
