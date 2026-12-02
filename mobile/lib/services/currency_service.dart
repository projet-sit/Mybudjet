import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Conversion monétaire multi-devise avec stockage de référence en XOF.
///
/// Principe (important) :
/// - chaque montant est stocké en base (backend + caches) en XOF, entier,
///   sans jamais être réécrit lors d'un changement de devise ;
/// - la conversion n'existe qu'à l'affichage et à la saisie :
///   affiché = montantXOF × taux, saisi → montantXOF = saisi / taux ;
/// - taux XOF/XAF : parité 1:1 ; EUR : parité fixe officielle,
///   1 EUR = 655,957 XOF (en dur) ;
/// - taux des autres devises : récupérés via open.er-api.com/v6/latest/XOF
///   (gratuit, sans clé), mis en cache avec la date de mise à jour ;
///   hors ligne ou en échec → dernier taux connu, sinon taux de secours en dur.
class CurrencyService {
  CurrencyService._internal();

  static final CurrencyService instance = CurrencyService._internal();

  /// 1 EUR = 655,957 XOF (parité fixe officielle, jamais d'API).
  static const double eurPerXof = 1 / 655.957;

  /// Taux de secours USD (≈ 1 USD = 570 XOF) — utilisé tant qu'aucun taux
  /// réel n'a été récupéré.
  static const double usdFallbackPerXof = 0.00175;
  static const Map<String, double> _fallbackRates = {
    'XOF': 1,
    'XAF': 1,
    'EUR': 1 / 655.957,
    'USD': usdFallbackPerXof,
    'GBP': 1 / 790,
    'NGN': 2.6,
    'GHS': 0.024,
    'MAD': 0.016,
    'CAD': 0.0024,
  };

  static const _codeKey = 'currency_code';
  static const _usdRateKey = 'usd_rate_per_xof';
  static const _usdUpdatedAtKey = 'usd_rate_updated_at';
  static const _ratesKey = 'currency_rates_per_xof';

  String _current = 'XOF';
  final Map<String, double> _rates = Map.of(_fallbackRates);
  DateTime? _ratesUpdatedAt;
  bool _ratesFromCache = false;
  bool _initialized = false;

  /// Charge la devise active et le cache des taux (à appeler au démarrage).
  Future<void> init() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_codeKey);
    _current = _fallbackRates.containsKey(code) ? code! : 'XOF';
    final rawRates = prefs.getString(_ratesKey);
    if (rawRates != null) {
      try {
        final decoded = jsonDecode(rawRates) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          if (entry.key == 'XOF' || entry.key == 'XAF' || entry.key == 'EUR') {
            continue;
          }
          final rate = (entry.value as num).toDouble();
          if (_fallbackRates.containsKey(entry.key) && rate > 0) {
            _rates[entry.key] = rate;
          }
        }
        if (decoded.keys.any((code) => code != 'EUR')) {
          _ratesFromCache = true;
        }
      } catch (_) {
        // Invalid rate cache is ignored; reliable fallback rates remain available.
      }
    }
    // Keep backwards compatibility with installations which cached only USD.
    final cachedRate = prefs.getDouble(_usdRateKey);
    if (cachedRate != null && cachedRate > 0) {
      _rates['USD'] = cachedRate;
      _ratesFromCache = true;
    }
    final rawDate = prefs.getString(_usdUpdatedAtKey);
    _ratesUpdatedAt = rawDate != null ? DateTime.tryParse(rawDate) : null;
    _initialized = true;
  }

  /// Devise active (« XOF » | « EUR » | « USD »).
  String get current => _current;

  /// Date de dernière mise à jour des taux variables (null si jamais récupérés).
  DateTime? get ratesUpdatedAt => _ratesUpdatedAt;

  /// Vrai si les taux variables proviennent du cache local (ou des taux de secours
  /// si rien n'a jamais été récupéré).
  bool get ratesAreFallback => !_ratesFromCache;

  /// Unités de [code] pour 1 XOF.
  static double perXofFor(String code) => instance._rates[code] ?? 1.0;

  /// XOF → valeur dans la devise [code] (non arrondie).
  static double convertFromXof(int xof, [String code = 'XOF']) =>
      xof * perXofFor(code);

  /// Saisie (valeur dans [code]) → entier XOF à stocker (arrondi).
  static int convertToXof(num entered, [String code = 'XOF']) {
    final per = perXofFor(code);
    if (code == 'XOF') return entered.round();
    return (entered / per).round();
  }

  /// Taux de conversion d'une devise (base XOF) vers une autre.
  /// Utile pour les affichages "1 EUR = 655,957 XOF".
  static double xofPerUnit(String code) {
    final per = perXofFor(code);
    return per > 0 ? 1 / per : 1.0;
  }

  /// Persiste la devise active (la mémoire est mise à jour immédiatement).
  Future<void> setCurrent(String code) async {
    if (!_fallbackRates.containsKey(code)) return;
    _current = code;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_codeKey, code);
  }

  /// Récupère les taux variables depuis l'API publique ; XOF, XAF et EUR
  /// restent à leurs parités fixes. En cas d'échec, le cache ou les taux de
  /// secours restent utilisés. Ne lève jamais d'exception.
  /// Renvoie true si des taux réels viennent d'être enregistrés.
  Future<bool> refreshRates() async {
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      final response = await dio.get<Map<String, dynamic>>(
        'https://open.er-api.com/v6/latest/XOF',
      );
      final rates = response.data?['rates'];
      if (rates is! Map) return false;
      final updated = <String, double>{};
      for (final code in _fallbackRates.keys) {
        if (code == 'XOF' || code == 'XAF' || code == 'EUR') continue;
        final rate = (rates[code] as num?)?.toDouble();
        if (rate != null && rate > 0) updated[code] = rate;
      }
      if (updated.length < 4) return false;
      _rates.addAll(updated);
      _ratesUpdatedAt = DateTime.now();
      _ratesFromCache = true;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_usdRateKey, _rates['USD']!);
      await prefs.setString(_ratesKey, jsonEncode(_rates));
      await prefs.setString(
        _usdUpdatedAtKey,
        _ratesUpdatedAt!.toIso8601String(),
      );
      return true;
    } catch (_) {
      // Hors ligne, API indisponible, réponse invalide : on garde le cache / secours.
      return false;
    }
  }
}
