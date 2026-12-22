import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dashboard.dart';
import '../models/transaction.dart';
import '../models/wallet.dart';
import '../services/cache_service.dart';
import '../services/data_repository.dart';
import '../services/outbox.dart';
import '../core/search/transaction_search.dart';
import '../providers/sync_provider.dart';
import 'wallet_provider.dart';
import 'period_filter_provider.dart';

class TransactionMutationEvent {
  const TransactionMutationEvent({
    required this.walletId,
    required this.oldAvailable,
    required this.newAvailable,
    required this.sequence,
  });

  final String walletId;
  final int oldAvailable;
  final int newAvailable;
  final int sequence;
}

class TransactionMutationController
    extends Notifier<TransactionMutationEvent?> {
  int _sequence = 0;

  @override
  TransactionMutationEvent? build() => null;

  void emit({
    required String walletId,
    required int oldAvailable,
    required int newAvailable,
  }) {
    state = TransactionMutationEvent(
      walletId: walletId,
      oldAvailable: oldAvailable,
      newAvailable: newAvailable,
      sequence: ++_sequence,
    );
  }
}

final transactionMutationProvider =
    NotifierProvider<TransactionMutationController, TransactionMutationEvent?>(
      TransactionMutationController.new,
    );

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
      categoryFilter: clearCategory
          ? null
          : (categoryFilter ?? this.categoryFilter),
      search: clearSearch ? null : (search ?? this.search),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    );
  }
}

class TransactionsController extends AsyncNotifier<TransactionsState> {
  Map<String, String> _query(
    String walletId,
    TransactionsState s, {
    required bool firstPage,
    PeriodFilterState? selectedPeriod,
  }) {
    final PeriodFilterState period =
        selectedPeriod ?? ref.read(periodFilterProvider);
    final q = <String, String>{
      'page': firstPage ? '1' : '${s.page}',
      'limit': '30',
      'sortBy': 'date',
      'sortDir': 'desc',
      // L'historique traverse les périodes archivées; les dates restent
      // toujours bornées à la période choisie côté serveur.
      'all': '1',
      'dateFrom': period.startIso,
      'dateTo': period.endIso,
    };
    if (s.typeFilter != 'all') q['type'] = s.typeFilter;
    if (s.categoryFilter != null) q['category'] = s.categoryFilter!;
    if (s.search != null && s.search!.trim().isNotEmpty) {
      q['search'] = s.search!.trim();
    }
    return q;
  }

  @override
  Future<TransactionsState> build() async {
    final selectedPeriod = ref.watch(periodFilterProvider);
    final wallet = await ref.watch(walletControllerProvider.future);
    if (wallet == null) {
      return const TransactionsState();
    }
    // Rejoue d'abord ce qui était en attente (backend à nouveau disponible).
    unawaited(_flushOutboxQuietly());
    final online = await _isOnline();
    if (!online) {
      // Pas de réseau : repli direct sur le cache, sans spinner ni requête.
      return _fromCacheAndOverlay(wallet.id, selectedPeriod);
    }
    try {
      final page = await TransactionRepository.instance.list(
        wallet.id,
        query: _query(
          wallet.id,
          const TransactionsState(),
          firstPage: true,
          selectedPeriod: selectedPeriod,
        ),
      );
      unawaited(_refreshFullCache(wallet.id));
      final merged = (await Outbox.instance.applyOverlay(
        page.transactions,
      )).where((tx) => selectedPeriod.containsDate(tx.date)).toList();
      return TransactionsState(
        items: merged,
        total: page.total + (merged.length - page.transactions.length),
        totalExpenses: page.totalExpenses,
        totalIncomes: page.totalIncomes,
        page: page.page,
        pages: page.pages,
        typeFilter: 'all',
      );
    } catch (e) {
      // Backend injoignable : repli sur le cache local complet (jamais bloquant).
      try {
        return await _fromCacheAndOverlay(wallet.id, selectedPeriod);
      } catch (_) {
        rethrow;
      }
    }
  }

  Future<TransactionsState> _fromCacheAndOverlay(
    String walletId,
    PeriodFilterState period,
  ) async {
    final cached = await CacheService.instance.loadTransactions(walletId);
    final merged = (await Outbox.instance.applyOverlay(
      cached,
    )).where((tx) => period.containsDate(tx.date)).toList();
    if (merged.isEmpty && cached.isEmpty) {
      throw StateError(
        'Synchronisation indisponible et aucune donnée enregistrée',
      );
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
        ref
            .read(syncNoticeProvider.notifier)
            .setFailed(result.failures.length, result.failures.first.message);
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

  /// Crée une opération via l'Outbox et émet l'événement de succès UNIQUEMENT
  /// dans la branche de succès (local ou serveur).
  Future<bool> createTransaction(Transaction tx) async {
    final timer = Stopwatch()..start();
    final wallet = await ref.watch(walletControllerProvider.future);
    if (wallet == null) return false;
    final oldAvailable = wallet.available;
    final previousTransactions = state.value;
    final optimisticId = Outbox.instance.newLocalId();
    final optimistic = tx.copyWith(id: optimisticId);
    final balanceDelta = Outbox.balanceDeltaOf(tx);

    // Affichage immédiat en mémoire. Le cache persistant reste à l'Outbox pour
    // éviter de compter deux fois le solde si la requête bascule hors ligne.
    _patchTransactionList(optimistic);
    _setOptimisticBalance(wallet, wallet.balance + balanceDelta);
    try {
      final result = await Outbox.instance.createTransaction(
        wallet.id,
        optimistic,
      );
      _removeFromTransactionList(optimisticId);
      if (result.queued) {
        await _applyOutboxState(wallet.id);
      } else {
        final confirmed = result.transaction ?? tx;
        _patchTransactionList(confirmed);
        final balance = result.newBalance;
        if (balance != null) {
          _setConfirmedBalance(wallet, balance);
          ref
              .read(transactionMutationProvider.notifier)
              .emit(
                walletId: wallet.id,
                oldAvailable: oldAvailable,
                newAvailable: (balance - wallet.savingsAmount)
                    .clamp(0, balance)
                    .toInt(),
              );
        } else {
          _setConfirmedBalance(wallet, wallet.balance);
        }
      }
      _refreshAfterWrite();
      _logMutationTiming(
        'create',
        timer.elapsedMilliseconds,
        confirmed: !result.queued,
      );
      return !result.queued;
    } catch (_) {
      // Validation métier (dont budget restant) : rollback de l'aperçu local.
      if (previousTransactions != null) {
        state = AsyncData(previousTransactions);
      } else {
        _removeFromTransactionList(optimisticId);
      }
      ref.read(walletControllerProvider.notifier).setWallet(wallet);
      rethrow;
    }
  }

  /// Met à jour une opération via l'Outbox. Pas d'animation de succès.
  Future<bool> updateTransaction(String walletId, Transaction tx) async {
    final timer = Stopwatch()..start();
    final before = ref.read(walletControllerProvider).value;
    final previousTransactions = state.value;
    Transaction? oldTransaction;
    for (final item in previousTransactions?.items ?? const <Transaction>[]) {
      if (item.id == tx.id) {
        oldTransaction = item;
        break;
      }
    }
    _patchTransactionList(tx, replace: true);
    if (before != null && oldTransaction != null) {
      final balanceDelta =
          Outbox.balanceDeltaOf(tx) - Outbox.balanceDeltaOf(oldTransaction);
      final savingsDelta =
          Outbox.savingsDeltaOf(tx) - Outbox.savingsDeltaOf(oldTransaction);
      _setOptimisticBalance(
        before,
        before.balance + balanceDelta,
        savingsAmount: before.savingsAmount + savingsDelta,
      );
    }
    try {
      final result = await Outbox.instance.updateTransaction(walletId, tx);
      if (result.queued) {
        await _applyOutboxState(walletId);
      } else {
        _patchTransactionList(result.transaction ?? tx, replace: true);
        if (before != null && result.newBalance != null) {
          final balance = result.newBalance!;
          final savingsDelta = oldTransaction == null
              ? 0
              : Outbox.savingsDeltaOf(tx) -
                    Outbox.savingsDeltaOf(oldTransaction);
          _setConfirmedBalance(
            before,
            balance,
            savingsAmount: before.savingsAmount + savingsDelta,
          );
          ref
              .read(transactionMutationProvider.notifier)
              .emit(
                walletId: walletId,
                oldAvailable: before.available,
                newAvailable: (balance - before.savingsAmount)
                    .clamp(0, balance)
                    .toInt(),
              );
        }
      }
      _refreshAfterWrite();
      _logMutationTiming(
        'update',
        timer.elapsedMilliseconds,
        confirmed: !result.queued,
      );
      return !result.queued;
    } catch (_) {
      if (previousTransactions != null) state = AsyncData(previousTransactions);
      if (before != null) {
        ref.read(walletControllerProvider.notifier).setWallet(before);
      }
      rethrow;
    }
  }

  Future<bool> deleteTransaction(String walletId, Transaction tx) async {
    final timer = Stopwatch()..start();
    final before = ref.read(walletControllerProvider).value;
    final previousTransactions = state.value;
    _removeFromTransactionList(tx.id);
    if (before != null) {
      _setOptimisticBalance(before, before.balance - Outbox.balanceDeltaOf(tx));
    }
    try {
      final result = await Outbox.instance.deleteTransaction(walletId, tx);
      if (result.queued) {
        await _applyOutboxState(walletId);
      } else {
        _removeFromTransactionList(tx.id);
        if (before != null && result.newBalance != null) {
          final balance = result.newBalance!;
          _setConfirmedBalance(before, balance);
          ref
              .read(transactionMutationProvider.notifier)
              .emit(
                walletId: walletId,
                oldAvailable: before.available,
                newAvailable: (balance - before.savingsAmount)
                    .clamp(0, balance)
                    .toInt(),
              );
        }
      }
      _refreshAfterWrite();
      _logMutationTiming(
        'delete',
        timer.elapsedMilliseconds,
        confirmed: !result.queued,
      );
      return !result.queued;
    } catch (_) {
      if (previousTransactions != null) state = AsyncData(previousTransactions);
      if (before != null) {
        ref.read(walletControllerProvider.notifier).setWallet(before);
      }
      rethrow;
    }
  }

  void _patchTransactionList(Transaction tx, {bool replace = false}) {
    final current = state.value;
    if (current == null) return;
    final items = [...current.items];
    final index = items.indexWhere((item) => item.id == tx.id);
    final previous = index >= 0 ? items[index] : null;
    var inserted = false;
    if (index >= 0) {
      if (_matchesCurrentFilter(current, tx)) {
        items[index] = tx;
      } else {
        items.removeAt(index);
      }
    } else if (!replace && _matchesCurrentFilter(current, tx)) {
      items.insert(0, tx);
      inserted = true;
    }
    items.sort((a, b) {
      final dateOrder = b.date.compareTo(a.date);
      return dateOrder != 0 ? dateOrder : b.time.compareTo(a.time);
    });
    final oldExpenses = previous?.isExpense == true ? previous!.amount : 0;
    final oldIncomes = previous?.isIncome == true ? previous!.amount : 0;
    final newExpenses = tx.isExpense && _matchesCurrentFilter(current, tx)
        ? tx.amount
        : 0;
    final newIncomes = tx.isIncome && _matchesCurrentFilter(current, tx)
        ? tx.amount
        : 0;
    final removedFromPeriod =
        previous != null && !_matchesCurrentFilter(current, tx);
    state = AsyncData(
      current.copyWith(
        items: items.take(30).toList(),
        total: current.total + (inserted ? 1 : 0) - (removedFromPeriod ? 1 : 0),
        totalExpenses: current.totalExpenses - oldExpenses + newExpenses,
        totalIncomes: current.totalIncomes - oldIncomes + newIncomes,
      ),
    );
  }

  bool _matchesCurrentFilter(TransactionsState current, Transaction tx) {
    if (!ref.read(periodFilterProvider).containsDate(tx.date)) return false;
    if (current.typeFilter == 'expense' && !tx.isExpense) return false;
    if (current.typeFilter == 'income' && !tx.isIncome) return false;
    if (current.typeFilter == 'savings' && !tx.isSavings) return false;
    if (current.categoryFilter != null &&
        current.categoryFilter != tx.category) {
      return false;
    }
    final search = current.search?.trim().toLowerCase();
    if (search != null &&
        search.isNotEmpty &&
        !'${tx.category} ${tx.description ?? ''}'.toLowerCase().contains(
          search,
        )) {
      return false;
    }
    return true;
  }

  void _removeFromTransactionList(String id) {
    final current = state.value;
    if (current == null) return;
    Transaction? removed;
    for (final tx in current.items) {
      if (tx.id == id) {
        removed = tx;
        break;
      }
    }
    if (removed == null) return;
    final items = current.items.where((tx) => tx.id != id).toList();
    state = AsyncData(
      current.copyWith(
        items: items,
        total: (current.total - 1).clamp(0, current.total),
        totalExpenses:
            current.totalExpenses - (removed.isExpense ? removed.amount : 0),
        totalIncomes:
            current.totalIncomes - (removed.isIncome ? removed.amount : 0),
      ),
    );
  }

  void _setConfirmedBalance(Wallet wallet, int balance, {int? savingsAmount}) {
    if (ref.read(walletControllerProvider).value?.id != wallet.id) return;
    ref
        .read(walletControllerProvider.notifier)
        .setWallet(
          Wallet(
            id: wallet.id,
            userId: wallet.userId,
            name: wallet.name,
            initialAmount: wallet.initialAmount,
            startDate: wallet.startDate,
            currency: wallet.currency,
            balance: balance,
            savingsAmount: (savingsAmount ?? wallet.savingsAmount).clamp(
              0,
              balance,
            ),
          ),
        );
  }

  void _setOptimisticBalance(Wallet wallet, int balance, {int? savingsAmount}) {
    if (ref.read(walletControllerProvider).value?.id != wallet.id) return;
    ref
        .read(walletControllerProvider.notifier)
        .setOptimisticWallet(
          Wallet(
            id: wallet.id,
            userId: wallet.userId,
            name: wallet.name,
            initialAmount: wallet.initialAmount,
            startDate: wallet.startDate,
            currency: wallet.currency,
            balance: balance,
            savingsAmount: (savingsAmount ?? wallet.savingsAmount).clamp(
              0,
              balance,
            ),
          ),
        );
  }

  Future<void> _applyOutboxState(String walletId) async {
    try {
      final cached = await CacheService.instance.loadTransactions(walletId);
      final merged = await Outbox.instance.applyOverlay(cached);
      final selectedPeriod = ref.read(periodFilterProvider);
      final periodItems = merged
          .where((tx) => selectedPeriod.containsDate(tx.date))
          .toList();
      final previous = state.value ?? const TransactionsState();
      state = AsyncData(
        previous.copyWith(items: periodItems, total: periodItems.length),
      );
      final wallet = await CacheService.instance.loadWallet();
      if (wallet?.id == walletId) {
        ref.read(walletControllerProvider.notifier).setWallet(wallet!);
      }
    } catch (_) {
      // L'outbox conserve ses écritures ; la prochaine lecture rechargera le cache.
    }
  }

  /// Revalidation en arrière-plan : l'écran n'attend plus trois GET après le POST.
  void _refreshAfterWrite() {
    _ignoreRefresh(ref.read(transactionsProvider.notifier).refresh());
    _ignoreRefresh(ref.read(dashboardControllerProvider.notifier).refresh());
    _ignoreRefresh(ref.read(walletControllerProvider.notifier).refresh());
    // Ces écrans rafraîchiront leurs données seulement quand ils seront visibles.
    ref.invalidate(statsControllerProvider);
    ref.invalidate(budgetsControllerProvider);
    _ignoreRefresh(ref.read(syncInfoProvider.notifier).refresh());
  }

  void _ignoreRefresh(Future<void> future) {
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object error, StackTrace stackTrace) {},
      ),
    );
  }

  void _logMutationTiming(
    String operation,
    int durationMs, {
    required bool confirmed,
  }) {
    if (kReleaseMode) return;
    debugPrint(
      'mybudget.mutation operation=$operation durationMs=$durationMs serverConfirmed=$confirmed',
    );
  }

  Future<void> refresh() async {
    final previous = state.value;
    try {
      state = AsyncData(await build());
    } catch (_) {
      // Avec un état existant, un refresh échoué ne fait pas disparaître les données.
      if (previous != null) {
        state = AsyncData(previous);
      } else {
        rethrow;
      }
    }
  }

  Future<void> setTypeFilter(String type) async {
    final wallet = ref.watch(walletControllerProvider).value;
    final previous = state.value;
    if (wallet == null || previous == null) return;
    try {
      // Les dernières valeurs restent affichées pendant le changement de filtre.
      final base = previous.copyWith(typeFilter: type);
      final q = _query(wallet.id, base, firstPage: true);
      final page = await TransactionRepository.instance.list(
        wallet.id,
        query: q,
      );
      final period = ref.read(periodFilterProvider);
      final merged = (await Outbox.instance.applyOverlay(
        page.transactions,
      )).where((tx) => period.containsDate(tx.date)).toList();
      state = AsyncData(
        base.copyWith(
          items: merged,
          total: merged.length,
          totalExpenses: page.totalExpenses,
          totalIncomes: page.totalIncomes,
          page: page.page,
          pages: page.pages,
          typeFilter: type,
        ),
      );
    } catch (e, st) {
      // Repli local : filtre côté client sur le cache complet.
      final fallback = await _localFiltered(
        wallet.id,
        previous,
        typeFilter: type,
      );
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
    final period = ref.read(periodFilterProvider);
    var merged = (await Outbox.instance.applyOverlay(
      cached,
    )).where((tx) => period.containsDate(tx.date)).toList();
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
    // La recherche est instantanée/local : on remplace les données sans écran de chargement.
    final base = previous.copyWith(clearSearch: true, search: search);
    final cached = await CacheService.instance.loadTransactions(wallet.id);
    final period = ref.read(periodFilterProvider);
    final mergedAll = (await Outbox.instance.applyOverlay(
      cached,
    )).where((tx) => period.containsDate(tx.date)).toList();
    // Recherche dans tout l'historique local (instantanée, fonctionne hors-ligne).
    final filtered = q.isEmpty
        ? mergedAll
        : searchTransactions(
            mergedAll,
            q,
            typeFilter: base.typeFilter,
            walletName: wallet.name,
          );
    state = AsyncData(
      base.copyWith(items: filtered, total: filtered.length, page: 1, pages: 1),
    );
  }

  Future<void> loadMore() async {
    final wallet = ref.watch(walletControllerProvider).value;
    final s = state.value;
    if (wallet == null || s == null || !s.hasMore || s.isLoadingMore) return;
    state = AsyncData(s.copyWith(isLoadingMore: true));
    try {
      final q = _query(wallet.id, s, firstPage: false);
      q['page'] = '${s.page + 1}';
      final page = await TransactionRepository.instance.list(
        wallet.id,
        query: q,
      );
      final period = ref.read(periodFilterProvider);
      final merged = (await Outbox.instance.applyOverlay(
        page.transactions,
      )).where((tx) => period.containsDate(tx.date)).toList();
      // Les opérations pending n'apparaissent qu'en première page : on déduplique.
      final existingIds = s.items.map((t) => t.id).toSet();
      final fresh = merged.where((t) => !existingIds.contains(t.id)).toList();
      state = AsyncData(
        s.copyWith(
          items: [...s.items, ...fresh],
          page: page.page,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      state = AsyncData(s.copyWith(isLoadingMore: false));
    }
  }

  /// Après création/modification/suppression : rejoue la file puis rafraîchit
  /// liste + solde + dashboard, et attend réellement les rechargements.
  /// Se termine toujours (jamais de chargement infini).
  Future<void> refreshAll() async {
    final flushResult = await Outbox.instance.flush();
    if (flushResult.hasFailures) {
      ref
          .read(syncNoticeProvider.notifier)
          .setFailed(
            flushResult.failures.length,
            flushResult.failures.first.message,
          );
    } else if (flushResult.replayed > 0) {
      ref.read(syncNoticeProvider.notifier).clear();
    }
    ref.invalidate(dashboardControllerProvider);
    ref.invalidate(walletControllerProvider);
    ref.invalidate(budgetsControllerProvider);
    ref.invalidate(statsControllerProvider);
    try {
      await ref
          .read(dashboardControllerProvider.future)
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      // Le repli cache du dashboard gère déjà l'erreur.
    }
    try {
      await ref
          .read(walletControllerProvider.future)
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      // Idem : le contrôleur porte déjà son état de repli.
    }
    await refresh();
    await ref.read(syncInfoProvider.notifier).refresh();
  }

  static String messageFrom(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map<String, dynamic> &&
          data['error'] is Map<String, dynamic>) {
        final err = data['error'] as Map<String, dynamic>;
        if (err['message'] is String) return err['message'] as String;
      }
      return 'Synchronisation indisponible — réessayez';
    }
    return 'Une erreur est survenue';
  }
}

final transactionsProvider =
    AsyncNotifierProvider<TransactionsController, TransactionsState>(
      TransactionsController.new,
    );

/// Phase 6 — tableau de bord. En cas de coupure réseau :
/// fallback sur le dernier cache réel + bandeau hors-ligne.
class DashboardController extends AsyncNotifier<DashboardData?> {
  Future<void> _flushOutboxQuietly() async {
    try {
      await Outbox.instance.flush();
    } catch (_) {
      // Le cache reste consultable même si la synchronisation échoue.
    }
  }

  @override
  Future<DashboardData?> build() async {
    final period = ref.watch(periodFilterProvider);
    final periodKey =
        '_${period.periodTypeApi}_${period.startIso}_${period.endIso}';
    final wallet = await ref.watch(walletControllerProvider.future);
    if (wallet == null) return null;
    final cachedRaw = await CacheService.instance.loadDashboard(
      wallet.id,
      periodKey: periodKey,
    );
    if (cachedRaw != null) {
      // Cache affiché immédiatement ; revalidation en arrière-plan.
      unawaited(_refreshFromNetwork(wallet.id, cachedRaw, period));
      unawaited(_flushOutboxQuietly());
      final fromCache = _fromCache(wallet.id, cachedRaw);
      return fromCache.withLatest(
        (await Outbox.instance.applyOverlay(
          fromCache.latestTransactions,
        )).where((tx) => period.containsDate(tx.date)).toList(),
      );
    }
    unawaited(_flushOutboxQuietly());
    try {
      final data = await DataRepository.instance.dashboard(
        wallet.id,
        periodType: period.periodTypeApi,
        dateFrom: period.startIso,
        dateTo: period.endIso,
      );
      await CacheService.instance.saveDashboard(
        wallet.id,
        data,
        periodKey: periodKey,
      );
      return data;
    } catch (_) {
      // Aucun cache et backend injoignable : l'écran affiche l'erreur + réessayer.
      rethrow;
    }
  }

  Future<void> _refreshFromNetwork(
    String walletId,
    Map<String, dynamic> cachedRaw,
    PeriodFilterState period,
  ) async {
    final periodKey =
        '_${period.periodTypeApi}_${period.startIso}_${period.endIso}';
    try {
      final data = await DataRepository.instance.dashboard(
        walletId,
        periodType: period.periodTypeApi,
        dateFrom: period.startIso,
        dateTo: period.endIso,
      );
      await CacheService.instance.saveDashboard(
        walletId,
        data,
        periodKey: periodKey,
      );
      if (_isCurrentPeriod(period)) state = AsyncData(data);
    } catch (_) {
      // Backend injoignable : le cache déjà affiché reste la donnée de référence.
      if (_isCurrentPeriod(period)) {
        state = AsyncData(_fromCache(walletId, cachedRaw));
      }
    }
  }

  bool _isCurrentPeriod(PeriodFilterState period) {
    final current = ref.read(periodFilterProvider);
    return current.mode == period.mode &&
        current.startIso == period.startIso &&
        current.endIso == period.endIso;
  }

  DashboardData _fromCache(String walletId, Map<String, dynamic> cached) {
    final weekly =
        (cached['weeklySeries'] as List?)
            ?.map(
              (p) => DailyPoint.fromJson(Map<String, dynamic>.from(p as Map)),
            )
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
    );
  }

  Future<void> refresh() async {
    final period = ref.read(periodFilterProvider);
    final periodKey =
        '_${period.periodTypeApi}_${period.startIso}_${period.endIso}';
    final wallet = ref.read(walletControllerProvider).value;
    state = await AsyncValue.guard(() async {
      if (wallet == null) {
        return build();
      }
      try {
        final data = await DataRepository.instance.dashboard(
          wallet.id,
          periodType: period.periodTypeApi,
          dateFrom: period.startIso,
          dateTo: period.endIso,
        );
        await CacheService.instance.saveDashboard(
          wallet.id,
          data,
          periodKey: periodKey,
        );
        return data;
      } catch (_) {
        final raw = await CacheService.instance.loadDashboard(
          wallet.id,
          periodKey: periodKey,
        );
        if (raw != null) return _fromCache(wallet.id, raw);
        rethrow;
      }
    });
  }
}

final dashboardControllerProvider =
    AsyncNotifierProvider<DashboardController, DashboardData?>(
      DashboardController.new,
    );

/// Phase 8 — statistiques (cache local isolé par portefeuille et période).
class StatsController extends AsyncNotifier<StatsData?> {
  @override
  Future<StatsData?> build() async {
    final period = ref.watch(periodFilterProvider);
    final wallet = await ref.watch(walletControllerProvider.future);
    if (wallet == null) return null;
    try {
      final data = await DataRepository.instance.stats(
        wallet.id,
        periodType: period.periodTypeApi,
        dateFrom: period.startIso,
        dateTo: period.endIso,
      );
      await CacheService.instance.saveStats(
        wallet.id,
        periodType: period.periodTypeApi,
        dateFrom: period.startIso,
        dateTo: period.endIso,
        stats: {
          'period': data.period,
          'dateFrom': data.dateFrom,
          'dateTo': data.dateTo,
          'totals': {
            'periodExpenses': data.periodExpenses,
            'periodIncomes': data.periodIncomes,
            'periodSavings': data.periodSavings,
            'previousPeriodExpenses': data.previousPeriodExpenses,
            'averageDaily': data.averageDaily,
          },
          'dailySeries': [
            for (final p in data.dailySeries)
              {'date': p.date, 'expenses': p.expenses},
          ],
          'byCategory': [
            for (final c in data.byCategory)
              {
                'category': c.category,
                'total': c.total,
                'count': c.count,
                'percent': c.percent,
              },
          ],
        },
      );
      return data;
    } catch (_) {
      final cached = await CacheService.instance.loadStats(
        wallet.id,
        periodType: period.periodTypeApi,
        dateFrom: period.startIso,
        dateTo: period.endIso,
      );
      if (cached != null) return StatsData.fromJson(cached);
      rethrow;
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(build);
  }
}

final statsControllerProvider =
    AsyncNotifierProvider<StatsController, StatsData?>(StatsController.new);

/// Phase 9 — budgets (cache local + file d'attente pour un usage hors-ligne).
class BudgetsController extends AsyncNotifier<List<Budget>> {
  PeriodFilterState get _selectedPeriod => ref.read(periodFilterProvider);

  String get _periodCacheKey {
    final period = _selectedPeriod;
    return '_${period.periodTypeApi}_${period.startIso}_${period.endIso}';
  }

  @override
  Future<List<Budget>> build() async {
    final wallet = await ref.watch(walletControllerProvider.future);
    if (wallet == null) return const [];
    final period = ref.watch(periodFilterProvider);
    final periodKey =
        '_${period.periodTypeApi}_${period.startIso}_${period.endIso}';
    try {
      final budgets = await DataRepository.instance.budgets(
        wallet.id,
        periodType: period.periodTypeApi,
        dateFrom: period.startIso,
        dateTo: period.endIso,
      );
      await CacheService.instance.saveBudgets(
        wallet.id,
        budgets.map((b) => b.toJson()).toList(),
        periodKey: periodKey,
      );
      final fresh = await Outbox.instance.applyBudgetOverlay(
        budgets,
        periodType: period.periodTypeApi,
        dateFrom: period.startIso,
        dateTo: period.endIso,
      );
      return fresh;
    } on DioException catch (_) {
      final cached = await CacheService.instance.loadBudgets(
        wallet.id,
        periodKey: periodKey,
      );
      final merged = await Outbox.instance.applyBudgetOverlay(
        cached,
        periodType: period.periodTypeApi,
        dateFrom: period.startIso,
        dateTo: period.endIso,
      );
      if (merged.isNotEmpty || cached.isNotEmpty) return merged;
      rethrow;
    }
  }

  Future<void> refresh() async {
    await Outbox.instance.flush();
    final wallet = ref.read(walletControllerProvider).value;
    // Pas de spinner plein écran si un cache existe (repli instantané).
    final hasCache =
        wallet != null &&
        (await CacheService.instance.loadBudgets(
          wallet.id,
          periodKey: _periodCacheKey,
        )).isNotEmpty;
    if (!hasCache) {
      state = const AsyncLoading();
    }
    state = await AsyncValue.guard(() => build());
  }

  Future<void> _saveCache(
    String walletId,
    List<Budget> budgets, {
    String? periodKey,
  }) async {
    await CacheService.instance.saveBudgets(
      walletId,
      budgets.map((b) => b.toJson()).toList(),
      periodKey: periodKey ?? _periodCacheKey,
    );
  }

  /// Crée un budget. Renvoie true si l'opération a été mise en file hors-ligne
  /// (aucune confirmation serveur — ne pas afficher de succès), false si le
  /// backend l'a bien enregistrée.
  Future<bool> create({
    required String category,
    required int limitAmount,
    String? categoryId,
  }) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return true;
    final period = _selectedPeriod;
    final periodKey = _periodCacheKey;
    var queued = false;
    try {
      await DataRepository.instance.createBudget(
        wallet.id,
        category: category,
        limitAmount: limitAmount,
        periodType: period.periodTypeApi,
        startDate: period.startIso,
        endDate: period.endIso,
        isRecurring: period.mode == PeriodMode.monthly,
        categoryId: categoryId,
      );
    } on DioException catch (e) {
      if (!_isNetworkish(e)) rethrow;
      queued = true;
      final localId = Outbox.instance.newLocalId();
      final cached = await CacheService.instance.loadBudgets(
        wallet.id,
        periodKey: periodKey,
      );
      await _saveCache(wallet.id, [
        ...cached,
        Budget(
          id: localId,
          walletId: wallet.id,
          category: category,
          limitAmount: limitAmount,
          periodType: period.periodTypeApi,
          startDate: period.startIso,
          endDate: period.endIso,
        ),
      ]);
      await Outbox.instance.enqueue(
        OutboxOp(
          id: localId,
          kind: OutboxKind.budgetUpsert,
          walletId: wallet.id,
          payload: {
            'id': localId,
            'category': category,
            'limitAmount': limitAmount,
            'periodType': period.periodTypeApi,
            'startDate': period.startIso,
            'endDate': period.endIso,
            'isRecurring': period.mode == PeriodMode.monthly,
            'categoryId': ?categoryId,
          },
          createdAt: DateTime.now(),
        ),
      );
      await ref.read(syncInfoProvider.notifier).refresh();
    }
    await refresh();
    return queued;
  }

  /// Modifie la limite. Renvoie true si la modification attend la synchronisation
  /// (hors-ligne), false si le backend l'a bien enregistrée.
  Future<bool> updateLimit(String budgetId, int limitAmount) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return true;
    if (Outbox.instance.isLocalId(budgetId)) {
      // Budget pas encore synchronisé : patcher le cache + l'opération en attente.
      final cached = await CacheService.instance.loadBudgets(
        wallet.id,
        periodKey: _periodCacheKey,
      );
      final patched = cached
          .map(
            (b) => b.id == budgetId
                ? Budget(
                    id: b.id,
                    walletId: b.walletId,
                    category: b.category,
                    limitAmount: limitAmount,
                    periodType: b.periodType,
                    startDate: b.startDate,
                    endDate: b.endDate,
                  )
                : b,
          )
          .toList();
      await _saveCache(wallet.id, patched);
      await Outbox.instance.updatePendingUpsertAmount(budgetId, limitAmount);
      await refresh();
      return true;
    }
    var queued = false;
    try {
      await DataRepository.instance.updateBudget(
        wallet.id,
        budgetId,
        limitAmount: limitAmount,
      );
    } on DioException catch (e) {
      if (!_isNetworkish(e)) rethrow;
      queued = true;
      final cached = await CacheService.instance.loadBudgets(
        wallet.id,
        periodKey: _periodCacheKey,
      );
      final patched = cached
          .map(
            (b) => b.id == budgetId
                ? Budget(
                    id: b.id,
                    walletId: b.walletId,
                    category: b.category,
                    limitAmount: limitAmount,
                    periodType: b.periodType,
                    startDate: b.startDate,
                    endDate: b.endDate,
                    spent: b.spent,
                    percent: limitAmount > 0
                        ? ((b.spent / limitAmount) * 100).round()
                        : 0,
                    alertLevel: b.alertLevel,
                  )
                : b,
          )
          .toList();
      await _saveCache(wallet.id, patched);
      final matchingBudgets = cached.where((b) => b.id == budgetId);
      final existingBudget = matchingBudgets.isEmpty
          ? null
          : matchingBudgets.first;
      await Outbox.instance.enqueue(
        OutboxOp(
          id: budgetId,
          kind: OutboxKind.budgetUpsert,
          walletId: wallet.id,
          payload: {
            'id': budgetId,
            'limitAmount': limitAmount,
            if (existingBudget != null) ...{
              'periodType': existingBudget.periodType,
              'startDate': existingBudget.startDate,
              'endDate': existingBudget.endDate,
            },
          },
          createdAt: DateTime.now(),
        ),
      );
      await ref.read(syncInfoProvider.notifier).refresh();
    }
    await refresh();
    return queued;
  }

  /// Supprime un budget. Renvoie true si la suppression attend la synchronisation.
  Future<bool> remove(String budgetId) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return true;
    final cached = await CacheService.instance.loadBudgets(
      wallet.id,
      periodKey: _periodCacheKey,
    );
    if (Outbox.instance.isLocalId(budgetId)) {
      // Jamais synchronisé : retirer la création de la file + du cache.
      await Outbox.instance.removePendingOp(budgetId);
      await _saveCache(
        wallet.id,
        cached.where((b) => b.id != budgetId).toList(),
      );
      await refresh();
      return true;
    }
    var queued = false;
    try {
      await DataRepository.instance.deleteBudget(wallet.id, budgetId);
    } on DioException catch (e) {
      if (!_isNetworkish(e)) rethrow;
      queued = true;
      await _saveCache(
        wallet.id,
        cached.where((b) => b.id != budgetId).toList(),
      );
      await Outbox.instance.enqueue(
        OutboxOp(
          id: budgetId,
          kind: OutboxKind.budgetDelete,
          walletId: wallet.id,
          payload: {'id': budgetId},
          createdAt: DateTime.now(),
        ),
      );
      await ref.read(syncInfoProvider.notifier).refresh();
    }
    await refresh();
    return queued;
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
    AsyncNotifierProvider<BudgetsController, List<Budget>>(
      BudgetsController.new,
    );
