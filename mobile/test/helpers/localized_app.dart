import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// Locale par défaut de l'application (cf. `main.dart`).
const testFrench = Locale('fr');

/// Locale secondaire utilisée par le dictionnaire `uiCopy` (anglais).
const testEnglish = Locale('en');

/// Locales supportées dans les tests.
const testSupportedLocales = <Locale>[testFrench, testEnglish];

const _delegates = <LocalizationsDelegate<dynamic>>[
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

/// Monte un écran comme le fait l'application : mêmes délégués de localisation.
/// Sans cela, `MaterialApp` retombe sur `en_US` et les textes français des
/// tests ne sont plus trouvés — alors que l'application, elle, démarre en
/// français.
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
    localizationsDelegates: _delegates,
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
    localizationsDelegates: _delegates,
    theme: theme,
    darkTheme: darkTheme,
    themeMode: themeMode,
  );
}
