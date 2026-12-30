import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dashboard.dart';
import '../models/transaction.dart';
import '../services/cache_service.dart';
import '../services/data_repository.dart';
import '../services/outbox.dart';
import '../core/search/transaction_search.dart';
import '../providers/sync_provider.dart';
import 'wallet_provider.dart';

/// État de la liste paginée + filtres (Phase 7).
class TransactionsState {
  const TransactionsState({
    this.items = const [],
    this.total = 0,
    this.totalExpenses = 0,
    this.totalIncomes = 0,
    this.page = 1,
    this.pages = 1,
    this.typeFilter = 'all',
    this.categoryFilter,
    this.search,
    this.isLoadingMore = false,
  });

  final List<Transaction> items;
  final int total;
  final int totalExpenses;
  final int totalIncomes;
  final int page;
  final int pages;
  final String typeFilter; // all | expense | income | savings
  final String? categoryFilter;
  final String? search;
  final bool isLoadingMore;

  bool get hasMore => page < pages;

  /// Nombre d'opérations réellement affichable après overlay (information pour l'UI).

  TransactionsState copyWith({
    List<Transaction>? items,
    int? total,
    int? totalExpenses,
    int? totalIncomes,
    int? page,
    int? pages,
    String? typeFilter,
    String? categoryFilter,
    bool clearCategory = false,
    String? search,
    bool clearSearch = false,
    bool? isLoadingMore,
  }) {
    return TransactionsState(
      items: items ?? this.items,
      total: total ?? this.total,
      totalExpenses: totalExpenses ?? this.totalExpenses,
      totalIncomes: totalIncomes ?? this.totalIncomes,
      page: page ?? this.page,
      pages: pages ?? this.pages,
      typeFilter: typeFilter ?? this.typeFilter,
      categoryFilter: clearCategory ? null : (categoryFilter ?? this.categoryFilter),
      search: clearSearch ? null : (search ?? this.search),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    );
  }
}

class TransactionsController extends AsyncNotifier<TransactionsState> {
  Map<String, String> _query(String walletId, TransactionsState s, {required bool firstPage}) {
    final q = <String, String>{'page': firstPage ? '1' : '${s.page}', 'limit': '30', 'sortBy': 'date', 'sortDir': 'desc'};
    if (s.typeFilter != 'all') q['type'] = s.typeFilter;
    if (s.categoryFilter != null) q['category'] = s.categoryFilter!;
    if (s.search != null && s.search!.trim().isNotEmpty) q['search'] = s.search!.trim();
    return q;
  }

  @override
  Future<TransactionsState> build() async {
    final wallet = await ref.watch(walletControllerProvider.future);
    if (wallet == null) {
      return const TransactionsState();
    }
    // Rejoue en arrière-plan sans bloquer l'affichage initial.
    unawaited(_flushOutboxQuietly());
    // Cache affiché immédiatement si disponible, puis revalidation en arrière-plan.
    final cached = await CacheService.instance.loadTransactions(wallet.id);
    if (cached.isNotEmpty) {
      final merged = await Outbox.instance.applyOverlay(cached);
      unawaited(_refreshTransactionsInBackground(wallet.id));
      return TransactionsState(
        items: merged,
        total: merged.length,
        totalExpenses: 0,
        totalIncomes: 0,
        page: 1,
        pages: 1,
        typeFilter: 'all',
      );
    }
    final online = await _isOnline();
    if (!online) {
      return _fromCacheAndOverlay(wallet.id);
    }
    try {
      final page = await TransactionRepository.instance.list(
        wallet.id,
        query: _query(wallet.id, const TransactionsState(), firstPage: true),
      );
      unawaited(_refreshFullCache(wallet.id));
      final merged = await Outbox.instance.applyOverlay(page.transactions);
      return TransactionsState(
        items: merged,
        total: merged.length,
        totalExpenses: page.totalExpenses,
        totalIncomes: page.totalIncomes,
        page: page.page,
        pages: page.pages,
        typeFilter: 'all',
      );
    } catch (e) {
      try {
        return await _fromCacheAndOverlay(wallet.id);
      } catch (_) {
        rethrow;
      }
    }
  }

  Future<void> _refreshTransactionsInBackground(String walletId) async {
    try {
      final page = await TransactionRepository.instance.list(
        walletId,
        query: _query(walletId, const TransactionsState(), firstPage: true),
      );
      unawaited(_refreshFullCache(walletId));
      // Ne pas écraser si l'utilisateur a changé de filtre pendant la requête.
      if (state.value?.typeFilter != 'all' ||
          (state.value?.search?.trim().isNotEmpty ?? false)) {
        return;
      }
      final merged = await Outbox.instance.applyOverlay(page.transactions);
      state = AsyncData(TransactionsState(
        items: merged,
        total: merged.length,
        totalExpenses: page.totalExpenses,
        totalIncomes: page.totalIncomes,
        page: page.page,
        pages: page.pages,
        typeFilter: 'all',
      ));
    } catch (_) {
      // Cache déjà affiché : on ignore les pannes réseau transitoires.
    }
  }

  Future<TransactionsState> _fromCacheAndOverlay(String walletId) async {
    final cached = await CacheService.instance.loadTransactions(walletId);
    final merged = await Outbox.instance.applyOverlay(cached);
    if (merged.isEmpty && cached.isEmpty) {
      throw StateError('Synchronisation indisponible et aucune donnée enregistrée');
    }
    return TransactionsState(
      items: merged,
      total: merged.length,
      totalExpenses: 0,
      totalIncomes: 0,
      page: 1,
      pages: 1,
      typeFilter: 'all',
    );
  }

  Future<bool> _isOnline() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      // En cas de doute, on tente le réseau : un timeout backend n'est pas « hors ligne ».
      return true;
    }
  }

  Future<void> _flushOutboxQuietly() async {
    try {
      final result = await Outbox.instance.flush();
      if (result.replayed > 0 || result.hasFailures) {
        await ref.read(syncInfoProvider.notifier).refresh();
      }
      if (result.hasFailures) {
        ref.read(syncNoticeProvider.notifier).setFailed(
              result.failures.length,
              result.failures.first.message,
            );
      } else {
        ref.read(syncNoticeProvider.notifier).clear();
      }
    } catch (_) {
      // Laisse la place à un autre passage (réseau, prochain resume…).
    }
  }

  Future<void> _refreshFullCache(String walletId) async {
    try {
      // fetchAll sauvegarde déjà le cache complet (fusionné avec l'overlay).
      await TransactionRepository.instance.fetchAll(walletId);
      await Outbox.instance.clearOverlayIfAllSynced();
    } catch (_) {
      // Cache complet non rafraîchi : on garde le dernier connu.
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => build());
  }

  Future<void> setTypeFilter(String type) async {
    final wallet = ref.watch(walletControllerProvider).value;
    final previous = state.value;
    if (wallet == null || previous == null) return;
    try {
      state = const AsyncLoading();
      final base = previous.copyWith(typeFilter: type);
      final q = _query(wallet.id, base, firstPage: true);
      final page = await TransactionRepository.instance.list(wallet.id, query: q);
      final merged = await Outbox.instance.applyOverlay(page.transactions);
      state = AsyncData(base.copyWith(
        items: merged,
        total: merged.length,
        totalExpenses: page.totalExpenses,
        totalIncomes: page.totalIncomes,
        page: page.page,
        pages: page.pages,
        typeFilter: type,
      ));
    } catch (e, st) {
      // Repli local : filtre côté client sur le cache complet.
      final fallback = await _localFiltered(wallet.id, previous, typeFilter: type);
      if (fallback != null) {
        state = AsyncData(fallback);
      } else {
        state = AsyncError(e, st);
      }
    }
  }

  Future<TransactionsState?> _localFiltered(
    String walletId,
    TransactionsState previous, {
    String? typeFilter,
  }) async {
    final cached = await CacheService.instance.loadTransactions(walletId);
    var merged = await Outbox.instance.applyOverlay(cached);
    final filter = typeFilter ?? previous.typeFilter;
    if (filter == 'expense') merged = merged.where((t) => t.isExpense).toList();
    if (filter == 'income') merged = merged.where((t) => t.isIncome).toList();
    if (filter == 'savings') merged = merged.where((t) => t.isSavings).toList();
    return previous.copyWith(
      items: merged,
      total: merged.length,
      page: 1,
      pages: 1,
      typeFilter: filter,
    );
  }

  Future<void> setSearch(String? search) async {
    final wallet = ref.watch(walletControllerProvider).value;
    final previous = state.value;
    if (wallet == null || previous == null) return;
    final q = (search ?? '').trim();
    state = const AsyncLoading();
    final base = previous.copyWith(clearSearch: true, search: search);
    final cached = await CacheService.instance.loadTransactions(wallet.id);
    final mergedAll = await Outbox.instance.applyOverlay(cached);
    // Recherche dans tout l'historique local (instantanée, fonctionne hors-ligne).
    final filtered = q.isEmpty
        ? mergedAll
        : searchTransactions(mergedAll, q, typeFilter: base.typeFilter, walletName: wallet.name);
    state = AsyncData(base.copyWith(
      items: filtered,
      total: filtered.length,
      page: 1,
      pages: 1,
    ));
  }

  Future<void> loadMore() async {
    final wallet = ref.watch(walletControllerProvider).value;
    final s = state.value;
    if (wallet == null || s == null || !s.hasMore || s.isLoadingMore) return;
    state = AsyncData(s.copyWith(isLoadingMore: true));
    try {
      final q = _query(wallet.id, s, firstPage: false);
      q['page'] = '${s.page + 1}';
      final page = await TransactionRepository.instance.list(wallet.id, query: q);
      final merged = await Outbox.instance.applyOverlay(page.transactions);
      // Les opérations pending n'apparaissent qu'en première page : on déduplique.
      final existingIds = s.items.map((t) => t.id).toSet();
      final fresh = merged.where((t) => !existingIds.contains(t.id)).toList();
      state = AsyncData(s.copyWith(
        items: [...s.items, ...fresh],
        page: page.page,
        isLoadingMore: false,
      ));
    } catch (_) {
      state = AsyncData(s.copyWith(isLoadingMore: false));
    }
  }

  /// Après création/modification/suppression : rejoue la file si nécessaire
  /// puis rafraîchit en parallèle liste + solde + dashboard + budgets + stats.
  Future<void> refreshAll() async {
    if (await Outbox.instance.count() > 0) {
      final flushResult = await Outbox.instance.flush();
      if (flushResult.hasFailures) {
        ref.read(syncNoticeProvider.notifier).setFailed(
              flushResult.failures.length,
              flushResult.failures.first.message,
            );
      } else if (flushResult.replayed > 0) {
        ref.read(syncNoticeProvider.notifier).clear();
      }
    }
    ref.invalidate(dashboardControllerProvider);
    ref.invalidate(walletControllerProvider);
    ref.invalidate(budgetsControllerProvider);
    ref.invalidate(statsControllerProvider);
    await Future.wait([
      ref
          .read(dashboardControllerProvider.future)
          .timeout(const Duration(seconds: 15))
          .catchError((_) => null),
      ref
          .read(walletControllerProvider.future)
          .timeout(const Duration(seconds: 15))
          .catchError((_) => null),
      refresh().catchError((_) {}),
      ref.read(syncInfoProvider.notifier).refresh().catchError((_) {}),
    ]);
  }

  static String messageFrom(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map<String, dynamic> && data['error'] is Map<String, dynamic>) {
        final err = data['error'] as Map<String, dynamic>;
        if (err['message'] is String) return err['message'] as String;
      }
      return 'Synchronisation indisponible — réessayez';
    }
    return 'Une erreur est survenue';
  }
}

final transactionsProvider =
    AsyncNotifierProvider<TransactionsController, TransactionsState>(TransactionsController.new);

/// Phase 6 — tableau de bord isolé par mois (YYYY-MM).
/// Affichage immédiat (cache ou calcul local à 0 si mois vierge),
/// puis rafraîchissement rapide en arrière-plan sans jamais bloquer sur un spinner.
class DashboardController extends AsyncNotifier<DashboardData?> {
  String _cacheKey(String walletId, String month) => '${walletId}_$month';

  List<DailyPoint> _emptySeriesForMonth(String month) {
    final parts = month.split('-');
    if (parts.length != 2) return const [];
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = int.tryParse(parts[1]) ?? DateTime.now().month;
    final days = DateTime(year, m + 1, 0).day;
    return [
      for (var d = 1; d <= days; d++)
        DailyPoint(
          date: '$month-${d.toString().padLeft(2, '0')}',
          expenses: 0,
          incomes: 0,
        ),
    ];
  }

  Future<DashboardData> _localMonthDashboard(
    String walletId,
    String walletName,
    String currency,
    int walletInitialAmount,
    int walletBalance,
    String month,
  ) async {
    final isCurrentMonth = month == currentMonthKey();
    final cachedTxs = await CacheService.instance.loadTransactions(walletId);
    final merged = await Outbox.instance.applyOverlay(cachedTxs);
    final monthTxs = merged.where((t) => t.date.startsWith(month)).toList();

    var expenses = 0;
    var incomes = 0;
    final byDay = <String, ({int expenses, int incomes})>{};
    for (final tx in monthTxs) {
      final prev = byDay[tx.date] ?? (expenses: 0, incomes: 0);
      if (tx.isExpense) {
        expenses += tx.amount;
        byDay[tx.date] = (expenses: prev.expenses + tx.amount, incomes: prev.incomes);
      } else if (tx.isIncome) {
        incomes += tx.amount;
        byDay[tx.date] = (expenses: prev.expenses, incomes: prev.incomes + tx.amount);
      }
    }

    final initialAmount = isCurrentMonth ? walletInitialAmount : 0;
    final budget = initialAmount + incomes;
    final percentUsed = budget > 0 ? ((expenses / budget) * 100).round() : 0;
    final series = _emptySeriesForMonth(month)
        .map((p) {
          final v = byDay[p.date];
          return v == null ? p : DailyPoint(date: p.date, expenses: v.expenses, incomes: v.incomes);
        })
        .toList();

    return DashboardData(
      walletId: walletId,
      walletName: walletName,
      currency: currency,
      initialAmount: initialAmount,
      balance: isCurrentMonth ? walletBalance : (incomes - expenses),
      totalExpenses: expenses,
      totalIncomes: incomes,
      transactionsCount: monthTxs.length,
      percentUsed: percentUsed,
      weeklySeries: series,
      latestTransactions: monthTxs.take(5).toList(),
      month: month,
    );
  }

  @override
  Future<DashboardData?> build() async {
    final wallet = await ref.watch(walletControllerProvider.future);
    final month = ref.watch(selectedBudgetMonthProvider);
    if (wallet == null) return null;
    unawaited(Outbox.instance.flush());
    final key = _cacheKey(wallet.id, month);
    final cachedRaw = await CacheService.instance.loadDashboard(key);
    final cacheMatchesMonth =
        cachedRaw != null && ((cachedRaw['month'] as String?) == month);

    if (cacheMatchesMonth) {
      final fromCache = _fromCache(wallet.id, cachedRaw);
      final latest = await Outbox.instance.applyOverlay(fromCache.latestTransactions);
      final monthLatest = latest.where((t) => t.date.startsWith(month)).toList();
      final immediate = fromCache.withLatest(monthLatest);
      unawaited(_refreshFromNetwork(wallet.id, month, key, fallback: immediate));
      return immediate;
    }

    // Aucun cache pour ce mois : affichage immédiat (0 si mois vierge) + sync rapide.
    final local = await _localMonthDashboard(
      wallet.id,
      wallet.name,
      wallet.currency,
      wallet.initialAmount,
      wallet.balance,
      month,
    );
    unawaited(_refreshFromNetwork(wallet.id, month, key, fallback: local));
    return local;
  }

  Future<void> _refreshFromNetwork(
    String walletId,
    String month,
    String key, {
    required DashboardData fallback,
  }) async {
    try {
      final data = await DataRepository.instance.dashboard(
        walletId,
        month: month,
        fastFail: true,
      );
      final isolatedLatest =
          data.latestTransactions.where((t) => t.date.startsWith(month)).toList();
      final isolated = data.withLatest(isolatedLatest);
      await CacheService.instance.saveDashboard(key, isolated);
      if (ref.read(selectedBudgetMonthProvider) == month) {
        state = AsyncData(isolated);
      }
    } catch (_) {
      if (ref.read(selectedBudgetMonthProvider) == month) {
        state = AsyncData(fallback);
      }
    }
  }

  DashboardData _fromCache(String walletId, Map<String, dynamic> cached) {
    final weekly = (cached['weeklySeries'] as List?)
            ?.map((p) => DailyPoint.fromJson(Map<String, dynamic>.from(p as Map)))
            .toList() ??
        const [];
    final latestRaw = cached['latestTransactions'] as List?;
    final latest = [
      if (latestRaw != null)
        for (final t in latestRaw)
          Transaction.fromJson(Map<String, dynamic>.from(t as Map)),
    ];
    return DashboardData(
      walletId: (cached['walletId'] as String?) ?? walletId,
      walletName: (cached['walletName'] as String?) ?? '',
      currency: (cached['currency'] as String?) ?? 'XOF',
      initialAmount: (cached['initialAmount'] as num?)?.toInt() ?? 0,
      balance: (cached['balance'] as num?)?.toInt() ?? 0,
      totalExpenses: (cached['totalExpenses'] as num?)?.toInt() ?? 0,
      totalIncomes: (cached['totalIncomes'] as num?)?.toInt() ?? 0,
      transactionsCount: (cached['transactionsCount'] as num?)?.toInt() ?? 0,
      percentUsed: (cached['percentUsed'] as num?)?.toInt() ?? 0,
      weeklySeries: weekly,
      latestTransactions: latest,
      month: (cached['month'] as String?) ?? '',
    );
  }

  Future<void> refresh() async {
    final wallet = ref.read(walletControllerProvider).value;
    final month = ref.read(selectedBudgetMonthProvider);
    state = await AsyncValue.guard(() async {
      if (wallet == null) {
        return build();
      }
      final key = _cacheKey(wallet.id, month);
      try {
        final data = await DataRepository.instance.dashboard(wallet.id, month: month);
        final isolatedLatest = data.latestTransactions
            .where((t) => t.date.startsWith(month))
            .toList();
        final isolated = data.withLatest(isolatedLatest);
        await CacheService.instance.saveDashboard(key, isolated);
        return isolated;
      } catch (_) {
        final raw = await CacheService.instance.loadDashboard(key);
        if (raw != null && (raw['month'] as String?) == month) {
          return _fromCache(wallet.id, raw);
        }
        rethrow;
      }
    });
  }
}

final dashboardControllerProvider =
    AsyncNotifierProvider<DashboardController, DashboardData?>(DashboardController.new);

/// Phase 8 — statistiques isolées par mois (YYYY-MM).
/// Rendu immédiat depuis les données locales (0 si mois vierge) + sync en arrière-plan.
class StatsController extends AsyncNotifier<StatsData?> {
  String period = 'month';

  String _isoDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<StatsData> _localStats(String walletId, String targetPeriod, String month) async {
    final parts = month.split('-');
    final year = parts.length == 2 ? (int.tryParse(parts[0]) ?? DateTime.now().year) : DateTime.now().year;
    final m = parts.length == 2 ? (int.tryParse(parts[1]) ?? DateTime.now().month) : DateTime.now().month;

    DateTime start;
    DateTime end;
    if (targetPeriod == 'week') {
      final now = DateTime.now();
      end = DateTime(now.year, now.month, now.day);
      start = end.subtract(const Duration(days: 6));
    } else if (targetPeriod == 'year') {
      start = DateTime(year, 1, 1);
      end = DateTime(year, 12, 31);
    } else {
      start = DateTime(year, m, 1);
      end = DateTime(year, m + 1, 0);
    }

    final dateFrom = _isoDate(start);
    final dateTo = _isoDate(end);

    final cachedTxs = await CacheService.instance.loadTransactions(walletId);
    final merged = await Outbox.instance.applyOverlay(cachedTxs);
    final inRange = merged
        .where((t) => t.date.compareTo(dateFrom) >= 0 && t.date.compareTo(dateTo) <= 0)
        .toList();

    var expenses = 0;
    var incomes = 0;
    final byDay = <String, ({int expenses, int incomes})>{};
    final byCat = <String, ({int total, int count})>{};
    for (final tx in inRange) {
      final prevDay = byDay[tx.date] ?? (expenses: 0, incomes: 0);
      if (tx.isExpense) {
        expenses += tx.amount;
        byDay[tx.date] = (expenses: prevDay.expenses + tx.amount, incomes: prevDay.incomes);
        final prevCat = byCat[tx.category] ?? (total: 0, count: 0);
        byCat[tx.category] = (total: prevCat.total + tx.amount, count: prevCat.count + 1);
      } else if (tx.isIncome) {
        incomes += tx.amount;
        byDay[tx.date] = (expenses: prevDay.expenses, incomes: prevDay.incomes + tx.amount);
      }
    }

    final daily = <DailyPoint>[];
    for (var d = start; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
      final key = _isoDate(d);
      final v = byDay[key];
      daily.add(DailyPoint(date: key, expenses: v?.expenses ?? 0, incomes: v?.incomes ?? 0));
    }

    final dayCount = daily.isEmpty ? 1 : daily.length;
    final categories = byCat.entries
        .map(
          (e) => CategoryShare(
            category: e.key,
            total: e.value.total,
            count: e.value.count,
            percent: expenses > 0 ? ((e.value.total / expenses) * 100).round() : 0,
          ),
        )
        .toList()
      ..sort((a, b) => b.total.compareTo(a.total));

    return StatsData(
      period: targetPeriod,
      dateFrom: dateFrom,
      dateTo: dateTo,
      periodExpenses: expenses,
      periodIncomes: incomes,
      previousPeriodExpenses: 0,
      averageDaily: (expenses / dayCount).round(),
      dailySeries: daily,
      byCategory: categories,
      month: month,
    );
  }

  @override
  Future<StatsData?> build() async {
    final wallet = await ref.watch(walletControllerProvider.future);
    final month = ref.watch(selectedBudgetMonthProvider);
    if (wallet == null) return null;
    final activePeriod = period;
    final local = await _localStats(wallet.id, activePeriod, month);
    unawaited(_refreshStatsInBackground(wallet.id, activePeriod, month));
    return local;
  }

  Future<void> _refreshStatsInBackground(
    String walletId,
    String targetPeriod,
    String month,
  ) async {
    try {
      final remote = await DataRepository.instance.stats(
        walletId,
        period: targetPeriod,
        month: month,
        fastFail: true,
      );
      if (ref.read(selectedBudgetMonthProvider) == month && period == targetPeriod) {
        state = AsyncData(remote);
      }
    } catch (_) {
      // Garde les données locales (0 si mois vierge) sans jamais spinner.
    }
  }

  Future<void> setPeriod(String p) async {
    period = p;
    final wallet = ref.read(walletControllerProvider).value;
    final month = ref.read(selectedBudgetMonthProvider);
    if (wallet == null) return;
    final local = await _localStats(wallet.id, p, month);
    state = AsyncData(local);
    await _refreshStatsInBackground(wallet.id, p, month);
  }
}

final statsControllerProvider =
    AsyncNotifierProvider<StatsController, StatsData?>(StatsController.new);

/// Retourne le mois courant au format `YYYY-MM`.
String currentMonthKey([DateTime? now]) {
  final d = now ?? DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}';
}

/// Mois actuellement affiché sur l'écran Budgets (`YYYY-MM`).
class SelectedBudgetMonthController extends Notifier<String> {
  @override
  String build() => currentMonthKey();

  void setMonth(String month) => state = month;

  void shift(int deltaMonths) {
    final parts = state.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final next = DateTime(year, month + deltaMonths, 1);
    state = currentMonthKey(next);
  }

  void resetToCurrent() => state = currentMonthKey();
}

final selectedBudgetMonthProvider =
    NotifierProvider<SelectedBudgetMonthController, String>(
  SelectedBudgetMonthController.new,
);

/// Phase 9 — budgets isolés par mois (cache local + file d'attente hors-ligne).
class BudgetsController extends AsyncNotifier<List<Budget>> {
  String _cacheKey(String walletId, String month) => '${walletId}_$month';

  List<Budget> _filterByMonth(List<Budget> items, String month) {
    return items
        .where((b) => b.month.isEmpty ? month == currentMonthKey() : b.month == month)
        .toList();
  }

  @override
  Future<List<Budget>> build() async {
    final wallet = await ref.watch(walletControllerProvider.future);
    final month = ref.watch(selectedBudgetMonthProvider);
    if (wallet == null) return const [];
    final key = _cacheKey(wallet.id, month);
    final cached = await CacheService.instance.loadBudgets(key);
    final baseList = cached.isNotEmpty
        ? cached
        : (month == currentMonthKey()
            ? await CacheService.instance.loadBudgets(wallet.id)
            : const <Budget>[]);
    final merged = await Outbox.instance.applyBudgetOverlay(baseList);
    // Retour immédiat (liste vide si mois jamais alloué) + sync rapide en arrière-plan.
    unawaited(_refreshBudgetsInBackground(wallet.id, month, key));
    return _filterByMonth(merged, month);
  }

  Future<void> _refreshBudgetsInBackground(String walletId, String month, String key) async {
    try {
      final budgets = await DataRepository.instance.budgets(
        walletId,
        month: month,
        fastFail: true,
      );
      await CacheService.instance.saveBudgets(
        key,
        budgets.map((b) => b.toJson()).toList(),
      );
      if (ref.read(selectedBudgetMonthProvider) != month) return;
      final overlaid = await Outbox.instance.applyBudgetOverlay(budgets);
      state = AsyncData(_filterByMonth(overlaid, month));
    } catch (_) {
      // Garde l'état local (liste vide si mois vierge) sans bloquer l'utilisateur.
    }
  }

  Future<void> refresh() async {
    await Outbox.instance.flush();
    final wallet = ref.read(walletControllerProvider).value;
    final month = ref.read(selectedBudgetMonthProvider);
    final hasCache = wallet != null &&
        (await CacheService.instance.loadBudgets(_cacheKey(wallet.id, month))).isNotEmpty;
    if (!hasCache) {
      state = const AsyncLoading();
    }
    state = await AsyncValue.guard(() => build());
  }

  Future<void> _saveCache(String walletId, String month, List<Budget> budgets) async {
    await CacheService.instance.saveBudgets(
      _cacheKey(walletId, month),
      budgets.map((b) => b.toJson()).toList(),
    );
  }

  Future<void> create({required String category, required int limitAmount, String? month}) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    final String targetMonth = month ?? ref.read(selectedBudgetMonthProvider);
    try {
      await DataRepository.instance.createBudget(
        wallet.id,
        category: category,
        limitAmount: limitAmount,
        month: targetMonth,
      );
    } on DioException catch (e) {
      if (!_isNetworkish(e)) rethrow;
      final localId = Outbox.instance.newLocalId();
      final cached = await CacheService.instance.loadBudgets(_cacheKey(wallet.id, targetMonth));
      await _saveCache(wallet.id, targetMonth, [
        ...cached,
        Budget(
          id: localId,
          walletId: wallet.id,
          category: category,
          limitAmount: limitAmount,
          month: targetMonth,
        ),
      ]);
      await Outbox.instance.enqueue(OutboxOp(
        id: localId,
        kind: OutboxKind.budgetUpsert,
        walletId: wallet.id,
        payload: {
          'id': localId,
          'category': category,
          'limitAmount': limitAmount,
          'month': targetMonth,
        },
        createdAt: DateTime.now(),
      ));
      await ref.read(syncInfoProvider.notifier).refresh();
    }
    await refresh();
  }

  Future<void> updateLimit(String budgetId, int limitAmount) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    final month = ref.read(selectedBudgetMonthProvider);
    if (Outbox.instance.isLocalId(budgetId)) {
      final cached = await CacheService.instance.loadBudgets(_cacheKey(wallet.id, month));
      final patched = cached
          .map((b) => b.id == budgetId
              ? Budget(
                  id: b.id,
                  walletId: b.walletId,
                  category: b.category,
                  limitAmount: limitAmount,
                  month: b.month.isEmpty ? month : b.month,
                )
              : b)
          .toList();
      await _saveCache(wallet.id, month, patched);
      await Outbox.instance.updatePendingUpsertAmount(budgetId, limitAmount);
      return refresh();
    }
    try {
      await DataRepository.instance.updateBudget(wallet.id, budgetId, limitAmount: limitAmount);
    } on DioException catch (e) {
      if (!_isNetworkish(e)) rethrow;
      final cached = await CacheService.instance.loadBudgets(_cacheKey(wallet.id, month));
      final patched = cached
          .map((b) => b.id == budgetId
              ? Budget(
                  id: b.id,
                  walletId: b.walletId,
                  category: b.category,
                  limitAmount: limitAmount,
                  month: b.month.isEmpty ? month : b.month,
                  spent: b.spent,
                  percent: limitAmount > 0 ? ((b.spent / limitAmount) * 100).round() : 0,
                  alertLevel: b.alertLevel,
                )
              : b)
          .toList();
      await _saveCache(wallet.id, month, patched);
      await Outbox.instance.enqueue(OutboxOp(
        id: budgetId,
        kind: OutboxKind.budgetUpsert,
        walletId: wallet.id,
        payload: {'id': budgetId, 'limitAmount': limitAmount, 'month': month},
        createdAt: DateTime.now(),
      ));
      await ref.read(syncInfoProvider.notifier).refresh();
    }
    await refresh();
  }

  Future<void> remove(String budgetId) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    final month = ref.read(selectedBudgetMonthProvider);
    final cached = await CacheService.instance.loadBudgets(_cacheKey(wallet.id, month));
    if (Outbox.instance.isLocalId(budgetId)) {
      await Outbox.instance.removePendingOp(budgetId);
      await _saveCache(wallet.id, month, cached.where((b) => b.id != budgetId).toList());
      return refresh();
    }
    try {
      await DataRepository.instance.deleteBudget(wallet.id, budgetId);
    } on DioException catch (e) {
      if (!_isNetworkish(e)) rethrow;
      await _saveCache(wallet.id, month, cached.where((b) => b.id != budgetId).toList());
      await Outbox.instance.enqueue(OutboxOp(
        id: budgetId,
        kind: OutboxKind.budgetDelete,
        walletId: wallet.id,
        payload: {'id': budgetId},
        createdAt: DateTime.now(),
      ));
      await ref.read(syncInfoProvider.notifier).refresh();
    }
    await refresh();
  }

  bool _isNetworkish(DioException e) {
    final status = e.response?.statusCode;
    if (status == null) return true;
    return status >= 500;
  }

  /// Alerte budget déclenchée à 50 / 80 / 100 %.
  static String alertMessage(Budget b) {
    switch (b.alertLevel) {
      case 100:
        return 'Budget ${b.category} dépassé ! (${b.percent}%)';
      case 80:
        return 'Budget ${b.category} à 80%';
      case 50:
        return 'Budget ${b.category} à 50%';
      default:
        return '';
    }
  }
}

final budgetsControllerProvider =
    AsyncNotifierProvider<BudgetsController, List<Budget>>(BudgetsController.new);
