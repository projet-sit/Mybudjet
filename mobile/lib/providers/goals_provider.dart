import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/goal.dart';
import '../services/goal_repository.dart';
import 'transaction_provider.dart';
import 'wallet_provider.dart';

class GoalsController extends AsyncNotifier<List<SavingsGoal>> {
  @override
  Future<List<SavingsGoal>> build() async {
    final wallet = await ref.watch(walletControllerProvider.future);
    if (wallet == null) return const [];
    return GoalRepository.instance.list(wallet.id);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => build());
  }

  Future<void> create({
    required String name,
    required int targetAmount,
    String? deadline,
  }) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    await GoalRepository.instance.create(
      wallet.id,
      name: name,
      targetAmount: targetAmount,
      deadline: deadline,
    );
    await refresh();
  }

  Future<void> remove(String goalId) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    await GoalRepository.instance.remove(wallet.id, goalId);
    await refresh();
  }

  Future<void> contribute(String goalId, int amount) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    await GoalRepository.instance.contribute(wallet.id, goalId, amount);
    ref.invalidate(walletControllerProvider);
    ref.invalidate(dashboardControllerProvider);
    await refresh();
  }

  Future<void> withdraw(String goalId, int amount) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    await GoalRepository.instance.withdraw(wallet.id, goalId, amount);
    ref.invalidate(walletControllerProvider);
    ref.invalidate(dashboardControllerProvider);
    await refresh();
  }
}

final goalsControllerProvider =
    AsyncNotifierProvider<GoalsController, List<SavingsGoal>>(GoalsController.new);
