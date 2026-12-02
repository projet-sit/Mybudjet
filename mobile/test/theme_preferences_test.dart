import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mybudget/core/theme/app_theme.dart';
import 'package:mybudget/providers/app_prefs_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dark surfaces use true black and near-black layers', () {
    expect(AppTheme.dark.scaffoldBackgroundColor, const Color(0xFF000000));
    expect(AppTheme.dark.colorScheme.surface, const Color(0xFF0A0A0A));
  });

  test('theme mode and locale preferences persist', () async {
    SharedPreferences.setMockInitialValues({'theme_dark': true});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      await container.read(themeControllerProvider.future),
      ThemeMode.dark,
    );
    await container
        .read(themeControllerProvider.notifier)
        .setMode(ThemeMode.system);
    expect(
      (await container.read(localeControllerProvider.future)).languageCode,
      'fr',
    );
    await container.read(localeControllerProvider.notifier).setLanguage('en');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_mode'), 'system');
    expect(prefs.getString('app_locale'), 'en');
  });
}
