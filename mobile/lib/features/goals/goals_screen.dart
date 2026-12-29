import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../models/goal.dart';
import '../../providers/goals_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/wallet_provider.dart';

/// Objectifs d'épargne avec barre de progression, versements et retraits.
class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final wallet = ref.watch(walletControllerProvider).value;
    final goalsState = ref.watch(goalsControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Objectifs d’épargne'),
        actions: [
          if (wallet != null)
            IconButton(
              tooltip: 'Nouvel objectif',
              icon: const Icon(Icons.add_rounded),
              onPressed: () => _createGoalDialog(context, ref),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(goalsControllerProvider.notifier).refresh(),
        child: goalsState.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    TransactionsController.messageFrom(error),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.error),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => ref.read(goalsControllerProvider.notifier).refresh(),
                    child: const Text('Réessayer'),
                  ),
                ],
              ),
            ),
          ),
          data: (goals) {
            if (goals.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 48),
                  Icon(Icons.flag_outlined, size: 56, color: scheme.primary),
                  const SizedBox(height: 12),
                  Text(
                    'Aucun objectif d’épargne',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Crée un objectif (téléphone, voyage, urgence…) et suis ta progression.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                  ),
                  if (wallet != null) ...[
                    const SizedBox(height: 20),
                    Center(
                      child: FilledButton.icon(
                        onPressed: () => _createGoalDialog(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Créer un objectif'),
                      ),
                    ),
                  ],
                ],
              );
            }

            final totalSaved = goals.fold<int>(0, (s, g) => s + g.savedAmount);
            final totalTarget = goals.fold<int>(0, (s, g) => s + g.targetAmount);
            final overall = totalTarget > 0 ? (totalSaved / totalTarget).clamp(0.0, 1.0) : 0.0;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.deepGreenLight, AppColors.deepGreen, AppColors.deepGreenDark],
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Progression globale',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${formatXof(totalSaved, withCurrency: false)} / ${formatXof(totalTarget)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: overall,
                          minHeight: 8,
                          backgroundColor: Colors.white.withValues(alpha: 0.25),
                          valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                for (final g in goals) _GoalCard(goal: g),
              ],
            );
          },
        ),
      ),
    );
  }

  static Future<void> _createGoalDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    final result = await showDialog<({String name, int target})>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvel objectif'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Nom (ex : Voyage, PC...)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: targetCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(hintText: 'Montant cible (FCFA)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              final target = int.tryParse(targetCtrl.text.replaceAll(' ', ''));
              if (name.length < 2 || target == null || target <= 0) return;
              Navigator.pop(ctx, (name: name, target: target));
            },
            child: const Text('Créer'),
          ),
        ],
      ),
    );
    if (result == null) return;
    try {
      await ref.read(goalsControllerProvider.notifier).create(
            name: result.name,
            targetAmount: result.target,
          );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(TransactionsController.messageFrom(e))),
      );
    }
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.goal});

  final SavingsGoal goal;

  Future<void> _move(BuildContext context, WidgetRef ref, {required bool deposit}) async {
    final ctrl = TextEditingController();
    final maxHint = deposit ? goal.remaining : goal.savedAmount;
    final amount = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(deposit ? 'Verser — ${goal.name}' : 'Retirer — ${goal.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              deposit
                  ? 'Reste à atteindre : ${formatXof(maxHint)}'
                  : 'Disponible sur cet objectif : ${formatXof(maxHint)}',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(hintText: 'Montant (FCFA)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(ctrl.text.replaceAll(' ', ''));
              if (value == null || value <= 0) return;
              Navigator.pop(ctx, value);
            },
            child: Text(deposit ? 'Verser' : 'Retirer'),
          ),
        ],
      ),
    );
    if (amount == null) return;
    try {
      if (deposit) {
        await ref.read(goalsControllerProvider.notifier).contribute(goal.id, amount);
      } else {
        await ref.read(goalsControllerProvider.notifier).withdraw(goal.id, amount);
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            deposit
                ? '${formatXof(amount)} ajoutés à ${goal.name}'
                : '${formatXof(amount)} retirés de ${goal.name}',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(TransactionsController.messageFrom(e))),
      );
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(goalsControllerProvider.notifier).remove(goal.id);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(TransactionsController.messageFrom(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final barColor = goal.isCompleted ? AppColors.incomeGreen : scheme.primary;

    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  goal.isCompleted ? Icons.check_circle_rounded : Icons.flag_outlined,
                  color: barColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      '${formatXof(goal.savedAmount, withCurrency: false)} / ${formatXof(goal.targetAmount)}',
                      style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Text(
                '${goal.percent}%',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: barColor),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Supprimer',
                icon: Icon(Icons.delete_outline_rounded, size: 18, color: scheme.onSurfaceVariant),
                onPressed: () => _delete(context, ref),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: goal.progress,
              minHeight: 8,
              backgroundColor: scheme.outline,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: goal.savedAmount <= 0 ? null : () => _move(context, ref, deposit: false),
                  child: const Text('Retirer'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: goal.isCompleted ? null : () => _move(context, ref, deposit: true),
                  child: const Text('Verser'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
