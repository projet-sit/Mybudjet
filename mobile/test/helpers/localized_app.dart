import 'package:flutter/material.dart';
import 'package:mybudget/l10n/app_localizations.dart';

/// Locale par défaut de l'application (cf. `main.dart`).
const testFrench = Locale('fr');

/// Locale secondaire exposée par l'application.
const testEnglish = Locale('en');

/// Locales supportées par l'application.
const testSupportedLocales = <Locale>[testFrench, testEnglish];

/// Monte un écran comme le fait l'application : mêmes locales supportées et
/// mêmes délégués de localisation. Sans cela, `MaterialApp` retombe sur
/// `en_US` et les textes français des tests ne sont plus trouvés — alors que
/// l'application, elle, démarre en français.
Widget localizedApp({
  required Widget home,
  Locale locale = testFrench,
  ThemeData? theme,
  ThemeData? darkTheme,
  ThemeMode themeMode = ThemeMode.light,
}) {
  return MaterialApp(
    locale: locale,
    supportedLocales: testSupportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    theme: theme,
    darkTheme: darkTheme,
    themeMode: themeMode,
    home: home,
  );
}

/// Équivalent de [localizedApp] pour un `MaterialApp.router`.
Widget localizedRouterApp({
  required RouterConfig<Object> routerConfig,
  Locale locale = testFrench,
  ThemeData? theme,
  ThemeData? darkTheme,
  ThemeMode themeMode = ThemeMode.light,
}) {
  return MaterialApp.router(
    routerConfig: routerConfig,
    locale: locale,
    supportedLocales: testSupportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    theme: theme,
    darkTheme: darkTheme,
    themeMode: themeMode,
  );
}
