import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_provider.dart';

String _preferenceKey(String base, String? userId) =>
    userId == null ? base : '${base}_$userId';

/// Thème clair/sombre persistant (Profil → Mode sombre).
class ThemeController extends AsyncNotifier<ThemeMode> {
  static const _key = 'theme_mode';

  @override
  FutureOr<ThemeMode> build() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = ref.watch(authControllerProvider).value?.user.id;
    final saved = userId == null
        ? prefs.getString(_key)
        : prefs.getString(_preferenceKey(_key, userId));
    if (saved != null) {
      return switch (saved) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };
    }
    if (userId != null &&
        (prefs.containsKey(_key) || prefs.containsKey('theme_dark'))) {
      // Migrate the former device-wide value once, to the first account that
      // opens settings. Removing the legacy keys prevents another account on
      // the same device from inheriting that preference.
      final migrated =
          prefs.getString(_key) ??
          (prefs.getBool('theme_dark') == true ? 'dark' : 'light');
      await prefs.setString(_preferenceKey(_key, userId), migrated);
      await prefs.remove(_key);
      await prefs.remove('theme_dark');
      return switch (migrated) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };
    }
    // Migration from the former light/dark-only preference while signed out.
    return userId == null && prefs.getBool('theme_dark') == true
        ? ThemeMode.dark
        : ThemeMode.light;
  }

  Future<void> setDark(bool dark) async {
    await setMode(dark ? ThemeMode.dark : ThemeMode.light);
  }

  Future<void> setMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    final userId = ref.read(authControllerProvider).value?.user.id;
    final value = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      _ => 'light',
    };
    await prefs.setString(_preferenceKey(_key, userId), value);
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
    final userId = ref.watch(authControllerProvider).value?.user.id;
    final accountKey = userId == null ? null : _preferenceKey(_key, userId);
    var saved = userId == null
        ? prefs.getString(_key)
        : prefs.getString(accountKey!);
    if (saved == null && userId != null && prefs.containsKey(_key)) {
      saved = prefs.getString(_key);
      if (saved != null) await prefs.setString(accountKey!, saved);
      await prefs.remove(_key);
    }
    return Locale(saved == 'en' ? 'en' : 'fr');
  }

  Future<void> setLanguage(String languageCode) async {
    final language = languageCode == 'en' ? 'en' : 'fr';
    final prefs = await SharedPreferences.getInstance();
    final userId = ref.read(authControllerProvider).value?.user.id;
    await prefs.setString(_preferenceKey(_key, userId), language);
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
    final userId = ref.watch(authControllerProvider).value?.user.id;
    final accountKey = userId == null ? null : _preferenceKey(_key, userId);
    final saved = userId == null
        ? prefs.getBool(_key)
        : prefs.getBool(accountKey!);
    if (saved != null) return saved;
    if (userId != null && prefs.containsKey(_key)) {
      final migrated = prefs.getBool(_key) ?? true;
      await prefs.setBool(accountKey!, migrated);
      await prefs.remove(_key);
      return migrated;
    }
    return true;
  }

  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    final userId = ref.read(authControllerProvider).value?.user.id;
    await prefs.setBool(_preferenceKey(_key, userId), enabled);
    state = AsyncData(enabled);
  }
}

final alertsEnabledProvider = AsyncNotifierProvider<AlertsController, bool>(
  AlertsController.new,
);
