import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user.dart';

/// Stockage local sécurisé de la session (persistance entre les ouvertures d'app).
/// Les tokens ne sont accessibles que via ce module centralisé.
class TokenStorage {
  static const _sessionKey = 'mybudget.session';
  static const _secureSessionKey = 'mybudget.session.secure';
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  Future<AuthSession?> loadSession() async {
    var raw = await _secureStorage.read(key: _secureSessionKey);
    if (raw == null) {
      // Migrate sessions written by older versions out of plain preferences.
      final prefs = await SharedPreferences.getInstance();
      raw = prefs.getString(_sessionKey);
      if (raw != null) {
        await _secureStorage.write(key: _secureSessionKey, value: raw);
        await prefs.remove(_sessionKey);
      }
    }
    if (raw == null) return null;
    try {
      return AuthSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      await _secureStorage.delete(key: _secureSessionKey);
      return null;
    }
  }

  Future<void> saveSession(AuthSession session) async {
    await _secureStorage.write(
      key: _secureSessionKey,
      value: jsonEncode(session.toJson()),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }

  Future<void> clearSession() async {
    await _secureStorage.delete(key: _secureSessionKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }
}
