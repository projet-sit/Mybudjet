import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/user.dart';

/// Stockage local sécurisé de la session (persistance entre les ouvertures d'app).
/// Les tokens ne sont accessibles que via ce module centralisé.
class TokenStorage {
  static const _sessionKey = 'mybudget.session';

  /// Lecture synchrone à partir d'une instance SharedPreferences déjà chargée.
  AuthSession? loadSessionFromPrefs(SharedPreferences prefs) {
    final raw = prefs.getString(_sessionKey);
    if (raw == null) return null;
    try {
      return AuthSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      prefs.remove(_sessionKey);
      return null;
    }
  }

  Future<AuthSession?> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    return loadSessionFromPrefs(prefs);
  }

  Future<void> saveSession(AuthSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }
}
