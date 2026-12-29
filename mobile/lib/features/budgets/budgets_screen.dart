import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../models/categories.dart';
import '../../models/dashboard.dart';
import '../../providers/app_prefs_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../widgets/month_selector_bar.dart';

/// Budgets par catégorie (ex : Abonnements, Logement, Transport) et leur progression
/// pour le mois sélectionné.
class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  final _alerted = <String, int>{};

  IconData _categoryIcon(String category) {
    for (final (name, icon) in ExpenseCategories.list) {
      if (name == category) return icon;
    }
    return Icons.category_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final budgetsState = ref.watch(budgetsControllerProvider);
    final wallet = ref.watch(walletControllerProvider).value;
    final selectedMonth = ref.watch(selectedBudgetMonthProvider);
    final monthLabel = formatMonthKeyLabel(selectedMonth);

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Budgets',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: IconButton(
                    tooltip: 'Nouveau budget',
                    onPressed: wallet == null ? null : _createBudgetDialog,
                    icon: Icon(Icons.add_rounded, color: scheme.primary),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Fixe un budget par catégorie et suis sa progression.',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: MonthSelectorBar(),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: budgetsState.when(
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
                        onPressed: () => ref.read(budgetsControllerProvider.notifier).refresh(),
                        child: const Text('Réessayer'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (budgets) {
                final monthBudgets = budgets
                    .where((b) => b.month.isEmpty
                        ? selectedMonth == currentMonthKey()
                        : b.month == selectedMonth)
                    .toList();
                _checkAlerts(monthBudgets);
                if (monthBudgets.isEmpty) {
                  return Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        16,
                        24,
                        MediaQuery.paddingOf(context).bottom + 96,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.category_outlined, size: 52, color: scheme.primary),
                          const SizedBox(height: 12),
                          Text(
                            'Aucun budget pour $monthLabel',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Ajoute un budget pour une catégorie (ex : Abonnements, Logement, Transport) et suis sa progression.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                          ),
                          if (wallet != null) ...[
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: _createBudgetDialog,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Créer un budget'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () => ref.read(budgetsControllerProvider.notifier).refresh(),
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      0,
                      16,
                      MediaQuery.paddingOf(context).bottom + 96,
                    ),
                    children: [
                      for (final b in monthBudgets) _budgetCard(b),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _checkAlerts(List<Budget> budgets) {
    if (!(ref.read(alertsEnabledProvider).value ?? true)) return;
    for (final b in budgets) {
      final previous = _alerted[b.id] ?? 0;
      if (b.alertLevel > previous && b.alertLevel >= 50) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(BudgetsController.alertMessage(b))),
          );
        });
      }
      _alerted[b.id] = b.alertLevel;
    }
  }

  Widget _budgetCard(Budget b) {
    final scheme = Theme.of(context).colorScheme;
    final ratio = b.limitAmount > 0 ? b.spent / b.limitAmount : 0.0;
    final percent = (ratio * 100).round();
    final progress = ratio.clamp(0.0, 1.0);
    final isOver = b.spent > b.limitAmount;
    final color = (isOver || percent >= 100)
        ? scheme.error
        : percent >= 80
            ? AppColors.warning
            : scheme.primary;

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
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(_categoryIcon(b.category), color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.category,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      '${formatXof(b.spent, withCurrency: false)} / ${formatXof(b.limitAmount, withCurrency: false)} FCFA',
                      style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Text(
                '$percent%',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: color),
              ),
              PopupMenuButton<String>(
                iconSize: 20,
                icon: Icon(Icons.more_vert, color: scheme.onSurfaceVariant),
                onSelected: (value) async {
                  if (value == 'edit') {
                    _editBudgetDialog(b);
                  } else if (value == 'delete') {
                    await _confirmDelete(b);
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Modifier la limite')),
                  PopupMenuItem(value: 'delete', child: Text('Supprimer')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: scheme.outline,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isOver
                ? 'Dépassé de ${formatXof(b.spent - b.limitAmount)}'
                : 'Reste ${formatXof(b.remaining)}',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: isOver ? scheme.error : scheme.onSurfaceVariant,
            ),
          ),
          if (b.alertLevel >= 80) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 15, color: color),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    b.alertLevel >= 100
                        ? 'Budget dépassé'
                        : 'Attention : ${b.alertLevel}% du budget utilisé',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmDelete(Budget b) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer le budget ${b.category} ?'),
        content: const Text('Tu pourras le recréer à tout moment.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await ref.read(budgetsControllerProvider.notifier).remove(b.id);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(TransactionsController.messageFrom(e))),
        );
      }
    }
  }

  Future<void> _createBudgetDialog() async {
    final selectedMonth = ref.read(selectedBudgetMonthProvider);
    final monthLabel = formatMonthKeyLabel(selectedMonth);
    final existing = ref.read(budgetsControllerProvider).value ?? const <Budget>[];
    final used = existing.map((b) => b.category).toSet();
    final available = [
      for (final (name, _) in ExpenseCategories.list)
        if (!used.contains(name)) name,
    ];
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Un budget existe déjà pour chaque catégorie en $monthLabel.')),
      );
      return;
    }

    final result = await showDialog<({String category, int amount})>(
      context: context,
      builder: (dialogContext) {
        var category = available.first;
        final amountController = TextEditingController();
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text('Nouveau budget — $monthLabel'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Catégorie'),
                  items: [
                    for (final name in available) DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  onChanged: (value) => setDialogState(() => category = value ?? category),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Montant alloué (FCFA)',
                    hintText: 'Ex : 30000',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () {
                  final amount = int.tryParse(amountController.text.replaceAll(' ', ''));
                  if (amount == null || amount <= 0) return;
                  Navigator.pop(dialogContext, (category: category, amount: amount));
                },
                child: const Text('Créer'),
              ),
            ],
          ),
        );
      },
    );
    if (result != null) {
      try {
        await ref.read(budgetsControllerProvider.notifier).create(
              category: result.category,
              limitAmount: result.amount,
              month: selectedMonth,
            );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(TransactionsController.messageFrom(e))),
        );
      }
    }
  }

  Future<void> _editBudgetDialog(Budget b) async {
    final controller = TextEditingController(text: '${b.limitAmount}');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Budget ${b.category}'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Nouvelle limite (FCFA)',
            hintText: 'Ex : 35000',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (confirmed == true) {
      final amount = int.tryParse(controller.text.replaceAll(' ', ''));
      if (amount != null && amount > 0) {
        try {
          await ref.read(budgetsControllerProvider.notifier).updateLimit(b.id, amount);
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(TransactionsController.messageFrom(e))),
          );
        }
      }
    }
  }
}
