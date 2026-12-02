import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thème clair/sombre persistant (Profil → Mode sombre).
class ThemeController extends AsyncNotifier<ThemeMode> {
  static const _key = 'theme_mode';

  @override
  FutureOr<ThemeMode> build() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (saved != null) {
      return switch (saved) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };
    }
    // Migration from the former light/dark-only preference.
    return prefs.getBool('theme_dark') == true
        ? ThemeMode.dark
        : ThemeMode.light;
  }

  Future<void> setDark(bool dark) async {
    await setMode(dark ? ThemeMode.dark : ThemeMode.light);
  }

  Future<void> setMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    final value = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      _ => 'light',
    };
    await prefs.setString(_key, value);
    state = AsyncData(mode);
  }
}

final themeControllerProvider =
    AsyncNotifierProvider<ThemeController, ThemeMode>(ThemeController.new);

/// Langue de l'application (français par défaut, anglais disponible).
class LocaleController extends AsyncNotifier<Locale> {
  static const _key = 'app_locale';

  @override
  FutureOr<Locale> build() async {
    final prefs = await SharedPreferences.getInstance();
    return Locale(prefs.getString(_key) == 'en' ? 'en' : 'fr');
  }

  Future<void> setLanguage(String languageCode) async {
    final language = languageCode == 'en' ? 'en' : 'fr';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, language);
    state = AsyncData(Locale(language));
  }
}

final localeControllerProvider =
    AsyncNotifierProvider<LocaleController, Locale>(LocaleController.new);

/// Alertes de budget activées/désactivées (Profil).
class AlertsController extends AsyncNotifier<bool> {
  static const _key = 'budget_alerts';

  @override
  FutureOr<bool> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? true;
  }

  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, enabled);
    state = AsyncData(enabled);
  }
}

final alertsEnabledProvider = AsyncNotifierProvider<AlertsController, bool>(
  AlertsController.new,
);
