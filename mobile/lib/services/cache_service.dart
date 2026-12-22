import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/dashboard.dart';
import '../models/transaction.dart';
import '../models/wallet.dart';
import 'api_client.dart';

/// Cache local (SharedPreferences) : dernières données RÉELLES reçues du backend.
/// Aucune donnée fictive — uniquement la dernière réponse valide.
class CacheService {
  CacheService._internal();

  static final CacheService instance = CacheService._internal();

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<void> saveDashboard(
    String walletId,
    DashboardData dashboard, {
    String periodKey = '',
  }) async {
    final prefs = await _prefs;
    await prefs.setString(
      'cache_dashboard_$walletId$periodKey',
      jsonEncode({
        'walletId': dashboard.walletId,
        'walletName': dashboard.walletName,
        'currency': dashboard.currency,
        'balance': dashboard.balance,
        'initialAmount': dashboard.initialAmount,
        'totalExpenses': dashboard.totalExpenses,
        'totalIncomes': dashboard.totalIncomes,
        'transactionsCount': dashboard.transactionsCount,
        'percentUsed': dashboard.percentUsed,
        'weeklySeries': [
          for (final p in dashboard.weeklySeries)
            {'date': p.date, 'expenses': p.expenses},
        ],
        'latestTransactions': [
          for (final t in dashboard.latestTransactions) t.toJson(),
        ],
        'savedAt': DateTime.now().toIso8601String(),
      }),
    );
  }

  Future<Map<String, dynamic>?> loadDashboard(
    String walletId, {
    String periodKey = '',
  }) async {
    final prefs = await _prefs;
    final raw = prefs.getString('cache_dashboard_$walletId$periodKey');
    if (raw == null) return null;
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    // Compatibilité avec les anciens caches (champs récents absents).
    decoded['weeklySeries'] ??= const [];
    decoded['latestTransactions'] ??= const [];
    decoded['transactionsCount'] ??= 0;
    return decoded;
  }

  /// Sauvegarde le portefeuille (dernière donnée réelle connue).
  Future<void> saveWallet(Wallet wallet) async {
    final prefs = await _prefs;
    await prefs.setString('cache_wallet', jsonEncode(wallet.toJson()));
  }

  /// Charge le portefeuille depuis le cache (null si absent/illisible).
  Future<Wallet?> loadWallet() async {
    try {
      final prefs = await _prefs;
      final raw = prefs.getString('cache_wallet');
      if (raw == null) return null;
      return Wallet.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Cache local des budgets (dernière réponse réelle du serveur).
  Future<void> saveBudgets(
    String walletId,
    List<Map<String, dynamic>> budgets, {
    String periodKey = '',
  }) async {
    final prefs = await _prefs;
    await prefs.setString(
      'cache_budgets_$walletId$periodKey',
      jsonEncode(budgets),
    );
  }

  Future<List<Budget>> loadBudgets(
    String walletId, {
    String periodKey = '',
  }) async {
    final prefs = await _prefs;
    final raw = prefs.getString('cache_budgets_$walletId$periodKey');
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Budget.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  String _periodSummaryCacheKey(
    String walletId, {
    required String periodType,
    required String dateFrom,
    required String dateTo,
  }) => 'cache_period_summary_${walletId}_${periodType}_${dateFrom}_$dateTo';

  Future<void> savePeriodSummary(
    String walletId, {
    required String periodType,
    required String dateFrom,
    required String dateTo,
    required Map<String, dynamic> summary,
  }) async {
    final prefs = await _prefs;
    await prefs.setString(
      _periodSummaryCacheKey(
        walletId,
        periodType: periodType,
        dateFrom: dateFrom,
        dateTo: dateTo,
      ),
      jsonEncode(summary),
    );
  }

  Future<Map<String, dynamic>?> loadPeriodSummary(
    String walletId, {
    required String periodType,
    required String dateFrom,
    required String dateTo,
  }) async {
    final prefs = await _prefs;
    final raw = prefs.getString(
      _periodSummaryCacheKey(
        walletId,
        periodType: periodType,
        dateFrom: dateFrom,
        dateTo: dateTo,
      ),
    );
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  /// Cache local complet des opérations (dernière liste connue du serveur).
  /// Sert à la recherche hors-ligne et au démarrage instantané.
  Future<void> saveTransactions(
    String walletId,
    List<Map<String, dynamic>> txs,
  ) async {
    final prefs = await _prefs;
    await prefs.setString('cache_txs_$walletId', jsonEncode(txs));
  }

  Future<List<Transaction>> loadTransactions(String walletId) async {
    final prefs = await _prefs;
    final raw = prefs.getString('cache_txs_$walletId');
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Transaction.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  String _statsCacheKey(
    String walletId, {
    required String periodType,
    required String dateFrom,
    required String dateTo,
  }) => 'cache_stats_${walletId}_${periodType}_${dateFrom}_$dateTo';

  Future<void> saveStats(
    String walletId, {
    required String periodType,
    required String dateFrom,
    required String dateTo,
    required Map<String, dynamic> stats,
  }) async {
    final prefs = await _prefs;
    await prefs.setString(
      _statsCacheKey(
        walletId,
        periodType: periodType,
        dateFrom: dateFrom,
        dateTo: dateTo,
      ),
      jsonEncode(stats),
    );
  }

  Future<Map<String, dynamic>?> loadStats(
    String walletId, {
    required String periodType,
    required String dateFrom,
    required String dateTo,
  }) async {
    final prefs = await _prefs;
    final raw = prefs.getString(
      _statsCacheKey(
        walletId,
        periodType: periodType,
        dateFrom: dateFrom,
        dateTo: dateTo,
      ),
    );
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearWallet() async {
    final prefs = await _prefs;
    await prefs.remove('cache_wallet');
    final keys = prefs
        .getKeys()
        .where(
          (k) =>
              k.startsWith('cache_dashboard_') ||
              k.startsWith('cache_txs_') ||
              k.startsWith('cache_budgets_') ||
              k.startsWith('cache_period_summary_') ||
              k.startsWith('cache_stats_'),
        )
        .toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
  }

  /// Réinitialisation complète : supprime TOUTES les données locales en cache
  /// (portefeuille, dashboard, opérations, budgets, catégories, prefs de session).
  /// Les préférences de l'appareil (thème, langue, alertes, onboarding) sont conservées.
  Future<void> clearAllCaches() async {
    final prefs = await _prefs;
    const keep = {
      'theme_dark',
      'theme_mode',
      'language',
      'onboarding_seen',
      'onboarding_version',
      'selected_period_v1',
      'mybudget.session',
    };
    const accountPreferencePrefixes = [
      'theme_mode_',
      'app_locale_',
      'budget_alerts_',
    ];
    final keys = prefs
        .getKeys()
        .where(
          (key) =>
              !keep.contains(key) &&
              !accountPreferencePrefixes.any(key.startsWith),
        )
        .toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
  }

  /// Phase 10 — export CSV : téléchargé puis partagé via la feuille de partage.
  Future<String> exportCsv(String walletId) async {
    final response = await ApiClient.instance.dio.get<String>(
      '/wallets/$walletId/export',
      options: Options(responseType: ResponseType.plain),
    );
    final content = response.data ?? '';
    final dir = await getApplicationDocumentsDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final path = '${dir.path}/mybudget-$walletId-$stamp.csv';
    await File(path).writeAsString(content);
    return path;
  }

  Future<void> shareFile(String path) async {
    await Share.shareXFiles([XFile(path)]);
  }
}
