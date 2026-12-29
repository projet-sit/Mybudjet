import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/recurring.dart';
import '../services/recurring_repository.dart';
import 'transaction_provider.dart';
import 'wallet_provider.dart';

class RecurringState {
  const RecurringState({required this.items, required this.currentMonth});

  final List<RecurringTransaction> items;
  final String currentMonth;
}

class RecurringController extends AsyncNotifier<RecurringState> {
  @override
  Future<RecurringState> build() async {
    final wallet = await ref.watch(walletControllerProvider.future);
    if (wallet == null) {
      return RecurringState(items: const [], currentMonth: currentMonthKey());
    }
    final res = await RecurringRepository.instance.list(wallet.id);
    return RecurringState(
      items: res.items,
      currentMonth: res.currentMonth.isNotEmpty ? res.currentMonth : currentMonthKey(),
    );
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => build());
  }

  Future<void> create({
    required String type,
    required int amount,
    required String category,
    String? description,
    required int dayOfMonth,
    String? paymentMethod,
  }) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    await RecurringRepository.instance.create(
      wallet.id,
      type: type,
      amount: amount,
      category: category,
      description: description,
      dayOfMonth: dayOfMonth,
      paymentMethod: paymentMethod,
    );
    await refresh();
  }

  Future<void> remove(String id) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    await RecurringRepository.instance.remove(wallet.id, id);
    await refresh();
  }

  Future<void> applyForCurrentMonth(String id) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    await RecurringRepository.instance.applyForCurrentMonth(wallet.id, id);
    await ref.read(transactionsProvider.notifier).refreshAll();
    await refresh();
  }
}

final recurringControllerProvider =
    AsyncNotifierProvider<RecurringController, RecurringState>(RecurringController.new);
