import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../models/categories.dart';
import '../../models/recurring.dart';
import '../../providers/recurring_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/wallet_provider.dart';

/// Opérations récurrentes (loyer, abonnements, salaire…).
/// Permet d'enregistrer chaque opération en 1 clic pour le mois en cours,
/// sans risque de doublon.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final wallet = ref.watch(walletControllerProvider).value;
    final state = ref.watch(recurringControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Opérations récurrentes'),
        actions: [
          if (wallet != null)
            IconButton(
              tooltip: 'Nouvelle récurrence',
              icon: const Icon(Icons.add_rounded),
              onPressed: () => _createDialog(context, ref),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(recurringControllerProvider.notifier).refresh(),
        child: state.when(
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
                    onPressed: () => ref.read(recurringControllerProvider.notifier).refresh(),
                    child: const Text('Réessayer'),
                  ),
                ],
              ),
            ),
          ),
          data: (data) {
            if (data.items.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 48),
                  Icon(Icons.repeat_rounded, size: 56, color: scheme.primary),
                  const SizedBox(height: 12),
                  Text(
                    'Aucune opération récurrente',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Ajoute ton loyer, tes abonnements ou ton salaire pour les enregistrer en 1 clic chaque mois.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                  ),
                  if (wallet != null) ...[
                    const SizedBox(height: 20),
                    Center(
                      child: FilledButton.icon(
                        onPressed: () => _createDialog(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Ajouter une récurrence'),
                      ),
                    ),
                  ],
                ],
              );
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Text(
                  'Enregistre chaque charge ou revenu fixe en 1 clic pour le mois en cours (sans doublon).',
                  style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                for (final item in data.items)
                  _RecurringCard(item: item, currentMonth: data.currentMonth),
              ],
            );
          },
        ),
      ),
    );
  }

  static Future<void> _createDialog(BuildContext context, WidgetRef ref) async {
    String type = 'expense';
    String category = ExpenseCategories.list.first.$1;
    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final dayCtrl = TextEditingController(text: '1');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cats = type == 'expense'
              ? ExpenseCategories.list.map((e) => e.$1).toList()
              : IncomeCategories.list;
          if (!cats.contains(category)) category = cats.first;

          return AlertDialog(
            title: const Text('Nouvelle opération récurrente'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'expense', label: Text('Dépense')),
                      ButtonSegment(value: 'income', label: Text('Revenu')),
                    ],
                    selected: {type},
                    onSelectionChanged: (s) => setDialogState(() => type = s.first),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    items: [
                      for (final c in cats) DropdownMenuItem(value: c, child: Text(c)),
                    ],
                    onChanged: (v) => setDialogState(() => category = v ?? category),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(hintText: 'Montant (FCFA)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(hintText: 'Libellé (ex : Loyer, Netflix...)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: dayCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(hintText: 'Jour du mois (1-31)'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
              FilledButton(
                onPressed: () {
                  final amount = int.tryParse(amountCtrl.text.replaceAll(' ', ''));
                  if (amount == null || amount <= 0) return;
                  Navigator.pop(ctx, true);
                },
                child: const Text('Ajouter'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true) return;
    final amount = int.tryParse(amountCtrl.text.replaceAll(' ', '')) ?? 0;
    final day = (int.tryParse(dayCtrl.text) ?? 1).clamp(1, 31);
    if (amount <= 0) return;

    try {
      await ref.read(recurringControllerProvider.notifier).create(
            type: type,
            amount: amount,
            category: category,
            description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
            dayOfMonth: day,
          );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(TransactionsController.messageFrom(e))),
      );
    }
  }
}

class _RecurringCard extends ConsumerWidget {
  const _RecurringCard({required this.item, required this.currentMonth});

  final RecurringTransaction item;
  final String currentMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final applied = item.isAppliedFor(currentMonth);
    final accent = item.isIncome ? AppColors.incomeGreen : scheme.error;

    return Container(
      padding: const EdgeInsets.all(14),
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
                  color: accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  item.isIncome ? Icons.arrow_downward_rounded : Icons.repeat_rounded,
                  color: accent,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.description?.isNotEmpty == true ? item.description! : item.category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      '${item.category} • Le ${item.dayOfMonth} du mois',
                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Text(
                '${item.isIncome ? '+' : '−'}${formatXof(item.amount, withCurrency: false)}',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: accent),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Supprimer',
                icon: Icon(Icons.delete_outline_rounded, size: 18, color: scheme.onSurfaceVariant),
                onPressed: () async {
                  try {
                    await ref.read(recurringControllerProvider.notifier).remove(item.id);
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(TransactionsController.messageFrom(e))),
                    );
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: applied
                ? OutlinedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.check_circle_rounded, size: 16),
                    label: const Text('Enregistré ce mois'),
                  )
                : FilledButton.icon(
                    onPressed: () async {
                      try {
                        await ref
                            .read(recurringControllerProvider.notifier)
                            .applyForCurrentMonth(item.id);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Opération enregistrée pour ce mois')),
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(TransactionsController.messageFrom(e))),
                        );
                      }
                    },
                    icon: const Icon(Icons.add_task_rounded, size: 16),
                    label: const Text('Enregistrer ce mois'),
                  ),
          ),
        ],
      ),
    );
  }
}
