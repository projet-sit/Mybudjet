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
import '../../services/data_repository.dart';

/// Budgets (maquette « MyBudget ») : budgets isolés par mois (YYYY-MM),
/// sélecteur de mois, synthèse mensuelle, ajustement ±5000 FCFA, alertes 50/80/100 %.
class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  final _alerted = <String, int>{};

  static const _frenchMonths = [
    'Janvier',
    'Février',
    'Mars',
    'Avril',
    'Mai',
    'Juin',
    'Juillet',
    'Août',
    'Septembre',
    'Octobre',
    'Novembre',
    'Décembre',
  ];

  String _formatMonthLabel(String monthKey) {
    final parts = monthKey.split('-');
    if (parts.length != 2) return monthKey;
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    if (month < 1 || month > 12) return monthKey;
    return '${_frenchMonths[month - 1]} $year';
  }

  Future<void> _pickMonth(String currentSelected) async {
    final now = DateTime.now();
    // Fenêtre de 24 mois : 12 mois passés + mois courant + 11 mois à venir.
    final months = [
      for (var offset = -12; offset <= 11; offset++)
        currentMonthKey(DateTime(now.year, now.month + offset, 1)),
    ];

    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        final currentKey = currentMonthKey(now);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Text(
                  'Choisir un mois',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: months.length,
                  itemBuilder: (context, i) {
                    final key = months[i];
                    final selected = key == currentSelected;
                    final isCurrent = key == currentKey;
                    return ListTile(
                      leading: Icon(
                        selected ? Icons.check_circle_rounded : Icons.calendar_month_outlined,
                        color: selected ? scheme.primary : scheme.onSurfaceVariant,
                      ),
                      title: Text(
                        _formatMonthLabel(key),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                          color: selected ? scheme.primary : scheme.onSurface,
                        ),
                      ),
                      trailing: isCurrent
                          ? Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: scheme.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Ce mois',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.primary,
                                ),
                              ),
                            )
                          : null,
                      onTap: () => Navigator.pop(sheetContext, key),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );

    if (picked != null && picked != currentSelected) {
      ref.read(selectedBudgetMonthProvider.notifier).setMonth(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final budgetsState = ref.watch(budgetsControllerProvider);
    final wallet = ref.watch(walletControllerProvider).value;
    final selectedMonth = ref.watch(selectedBudgetMonthProvider);
    final isCurrentMonth = selectedMonth == currentMonthKey();
    final monthLabel = _formatMonthLabel(selectedMonth);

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
              'Alloue et suis un budget séparé pour chaque mois.',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 12),

          // Sélecteur de mois isolé
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: scheme.outline),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Mois précédent',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              ref.read(selectedBudgetMonthProvider.notifier).shift(-1),
                          icon: Icon(Icons.chevron_left_rounded, color: scheme.onSurface),
                        ),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => _pickMonth(selectedMonth),
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.calendar_month_outlined,
                                    size: 16,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      monthLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Mois suivant',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              ref.read(selectedBudgetMonthProvider.notifier).shift(1),
                          icon: Icon(Icons.chevron_right_rounded, color: scheme.onSurface),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!isCurrentMonth) ...[
                  const SizedBox(width: 8),
                  ActionChip(
                    label: const Text('Ce mois'),
                    onPressed: () =>
                        ref.read(selectedBudgetMonthProvider.notifier).resetToCurrent(),
                  ),
                ],
              ],
            ),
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
                _checkAlerts(budgets);
                if (budgets.isEmpty) {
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
                          Icon(Icons.verified_outlined, size: 52, color: scheme.primary),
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
                            'Fixe un plafond par catégorie uniquement pour ce mois sans affecter les autres mois.',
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
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () => _copyFromPreviousMonth(selectedMonth),
                              icon: const Icon(Icons.content_copy_rounded, size: 16),
                              label: const Text('Copier du mois précédent'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }

                final totalLimit = budgets.fold<int>(0, (sum, b) => sum + b.limitAmount);
                final totalSpent = budgets.fold<int>(0, (sum, b) => sum + b.spent);
                final totalPercent = totalLimit > 0
                    ? ((totalSpent / totalLimit) * 100).round().clamp(0, 100)
                    : 0;
                final totalColor = totalPercent >= 100
                    ? scheme.error
                    : totalPercent >= 80
                        ? AppColors.warning
                        : scheme.primary;

                return RefreshIndicator(
                  onRefresh: () => ref.read(budgetsControllerProvider.notifier).refresh(),
                  child: ListView(
                    // Marge basse : barre de navigation flottante + zone système.
                    padding: EdgeInsets.fromLTRB(
                      16,
                      0,
                      16,
                      MediaQuery.paddingOf(context).bottom + 96,
                    ),
                    children: [
                      // Résumé mensuel
                      Container(
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: scheme.primary.withValues(alpha: 0.2)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Total alloué ($monthLabel)',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                ),
                                Text(
                                  '$totalPercent%',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w900,
                                    color: totalColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${formatXof(totalSpent, withCurrency: false)} / ${formatXof(totalLimit)}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: scheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: totalPercent / 100,
                                minHeight: 7,
                                backgroundColor: scheme.surface,
                                valueColor: AlwaysStoppedAnimation<Color>(totalColor),
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (final b in budgets) _budgetCard(b),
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
    final percent = b.percent.clamp(0, 100);
    final color = b.percent >= 100
        ? scheme.error
        : b.percent >= 80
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
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.verified_outlined, color: scheme.primary, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.category,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      '${formatXof(b.spent, withCurrency: false)} / ${formatXof(b.limitAmount, withCurrency: false)} FCFA',
                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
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
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: percent / 100,
              minHeight: 8,
              backgroundColor: scheme.outline,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Reste ${formatXof(b.remaining)}',
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                ),
              ),
              _adjustButton('−5 000', () => _adjust(b, -5000)),
              const SizedBox(width: 6),
              _adjustButton('+5 000', () => _adjust(b, 5000)),
            ],
          ),
          if (b.alertLevel >= 80) ...[
            const SizedBox(height: 10),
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

  Widget _adjustButton(String label, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primary.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: scheme.primary),
          ),
        ),
      ),
    );
  }

  Future<void> _copyFromPreviousMonth(String targetMonth) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    final parts = targetMonth.split('-');
    if (parts.length != 2) return;
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    final prevMonth = currentMonthKey(DateTime(year, month - 1, 1));
    final prevLabel = _formatMonthLabel(prevMonth);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final previous = await DataRepository.instance.budgets(wallet.id, month: prevMonth);
      if (previous.isEmpty) {
        messenger.showSnackBar(
          SnackBar(content: Text('Aucun budget trouvé pour $prevLabel.')),
        );
        return;
      }
      for (final b in previous) {
        await ref.read(budgetsControllerProvider.notifier).create(
              category: b.category,
              limitAmount: b.limitAmount,
              month: targetMonth,
            );
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${previous.length} budget${previous.length > 1 ? 's' : ''} copié${previous.length > 1 ? 's' : ''} depuis $prevLabel',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(TransactionsController.messageFrom(e))),
      );
    }
  }

  Future<void> _adjust(Budget b, int delta) async {
    final next = (b.limitAmount + delta).clamp(1000, 100000000);
    try {
      await ref.read(budgetsControllerProvider.notifier).updateLimit(b.id, next);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(TransactionsController.messageFrom(e))),
      );
    }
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
    final monthLabel = _formatMonthLabel(selectedMonth);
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
                  decoration: const InputDecoration(hintText: 'Limite (ex : 30000)'),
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
          decoration: const InputDecoration(hintText: 'Nouvelle limite'),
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
