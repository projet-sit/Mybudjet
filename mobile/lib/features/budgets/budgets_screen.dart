import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/utils/category_names.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/ui_copy.dart';
import '../../core/widgets/app_feedback.dart';
import '../../providers/currency_provider.dart';
import '../../services/currency_service.dart';
import '../../models/category.dart';
import '../../models/dashboard.dart';
import '../../providers/category_provider.dart';
import '../../providers/period_summary_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../providers/period_filter_provider.dart';
import '../../widgets/period_selector_bar.dart';
import '../../widgets/transaction_tile.dart' show categoryIcon;

/// Budgets (maquette « MyBudget ») : progression par catégorie,
/// ajustement ±5000 FCFA, alertes 50/80/100 %.
class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context);
    final l10n = AppLocalizations.of(context) ?? lookupAppLocalizations(locale);
    final budgetsState = ref.watch(budgetsControllerProvider);
    final summaryState = ref.watch(periodSummaryProvider);
    final wallet = ref.watch(walletControllerProvider).value;
    final period = ref.watch(periodFilterProvider);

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
                    l10n.budgetsTab,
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
                    tooltip: l10n.newBudget,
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
              l10n.budgetPageSubtitle,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: PeriodSelectorBar(),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: budgetsState.when(
              skipLoadingOnReload: false,
              skipLoadingOnRefresh: true,
              loading: () => Center(
                key: ValueKey('budgets_loading_${period.startIso}_${period.endIso}'),
                child: const CircularProgressIndicator(),
              ),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        uiCopy(
                          context,
                          TransactionsController.messageFrom(error),
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.error),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => ref
                            .read(budgetsControllerProvider.notifier)
                            .refresh(),
                        child: Text(uiCopy(context, 'Réessayer')),
                      ),
                    ],
                  ),
                ),
              ),
              data: (budgets) {
                final summary = summaryState.isLoading
                    ? null
                    : summaryState.value;
                if (budgets.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.verified_outlined,
                            size: 52,
                            color: scheme.primary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            uiCopy(context, 'Aucun budget défini'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            uiCopy(
                              context,
                              'Vous n\'avez pas encore défini votre budget pour ce mois. Commencez par organiser vos finances selon vos besoins.',
                              english:
                                  'You have not set a budget for this month yet. Start organizing your finances around your needs.',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: wallet == null
                                ? null
                                : _createBudgetDialog,
                            icon: const Icon(Icons.add_rounded),
                            label: Text(
                              uiCopy(
                                context,
                                'Créer mon budget pour ce mois',
                                english: 'Create my budget for this month',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final totalBudget = budgets.fold<int>(
                  0,
                  (sum, b) => sum + b.limitAmount,
                );
                final totalSpent = budgets.fold<int>(
                  0,
                  (sum, b) => sum + b.spent,
                );
                final totalRemaining = (totalBudget - totalSpent).clamp(
                  0,
                  totalBudget,
                );
                final totalPercent = totalBudget > 0
                    ? ((totalSpent / totalBudget) * 100).round()
                    : 0;
                final monthlyIncome = summary?.totalIncome ?? 0;
                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(periodSummaryProvider);
                    await ref.read(budgetsControllerProvider.notifier).refresh();
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
                    children: [
                      _budgetSummaryCard(
                        totalBudget: totalBudget,
                        totalSpent: totalSpent,
                        totalRemaining: totalRemaining,
                        totalPercent: totalPercent,
                        monthlyIncome: monthlyIncome,
                        incomeLoading: summaryState.isLoading,
                      ),
                      const SizedBox(height: 14),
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

  Widget _budgetSummaryCard({
    required int totalBudget,
    required int totalSpent,
    required int totalRemaining,
    required int totalPercent,
    required int monthlyIncome,
    required bool incomeLoading,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final progress = (totalPercent / 100).clamp(0.0, 1.0);
    final statusColor = totalPercent >= 100
        ? scheme.error
        : totalPercent >= 75
        ? AppColors.warningText(Theme.of(context).brightness)
        : scheme.primary;

    return Container(
      padding: const EdgeInsets.all(16),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      uiCopy(context, 'Budget total', english: 'Total budget'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatMoneyCurrent(totalBudget),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$totalPercent%',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: progress),
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 8,
                backgroundColor: scheme.outline,
                valueColor: AlwaysStoppedAnimation<Color>(statusColor),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _summaryMetric(
                  uiCopy(context, 'Dépensé', english: 'Spent'),
                  formatMoneyCurrent(totalSpent),
                  scheme.error,
                ),
              ),
              Expanded(
                child: _summaryMetric(
                  uiCopy(context, 'Restant', english: 'Remaining'),
                  formatMoneyCurrent(totalRemaining),
                  scheme.primary,
                ),
              ),
              Expanded(
                child: _summaryMetric(
                  uiCopy(context, 'Revenus', english: 'Income'),
                  incomeLoading ? '…' : formatMoneyCurrent(monthlyIncome),
                  AppColors.incomeGreen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryMetric(String label, String value, Color color) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _budgetCard(Budget b) {
    final scheme = Theme.of(context).colorScheme;
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(
          Localizations.maybeLocaleOf(context) ?? const Locale('fr'),
        );
    final progress = (b.percent / 100).clamp(0.0, 1.0);
    final color = b.percent >= 100
        ? scheme.error
        : b.percent >= 75
        ? AppColors.warningText(Theme.of(context).brightness)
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
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  categoryIcon(b.category, true),
                  color: color,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localizeCategoryName(b.category, l10n),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      '${formatMoneyCurrent(b.spent)} / ${formatMoneyCurrent(b.limitAmount)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (b.startDate != null && b.endDate != null)
                      Text(
                        '${b.startDate} – ${b.endDate}',
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                '${b.percent}%',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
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
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(uiCopy(context, 'Modifier la limite')),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(uiCopy(context, 'Supprimer')),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: progress),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 8,
                backgroundColor: scheme.outline,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${uiCopy(context, 'Reste')} ${formatMoneyCurrent(b.remaining)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              _adjustButton('−5 000', () => _adjust(b, -5000)),
              const SizedBox(width: 6),
              _adjustButton('+5 000', () => _adjust(b, 5000)),
            ],
          ),
          if (b.alertLevel >= 50) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 15, color: color),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    b.overage > 0
                        ? '${uiCopy(context, 'Dépassement de')} ${formatMoneyCurrent(b.overage)}'
                        : b.alertLevel >= 100
                        ? uiCopy(context, 'Budget atteint')
                        : uiCopy(
                            context,
                            'Attention : ${b.alertLevel}% du budget utilisé',
                            english:
                                'Warning: ${b.alertLevel}% of the budget used',
                          ),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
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
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: scheme.primary,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _adjust(Budget b, int delta) async {
    final next = (b.limitAmount + delta).clamp(1000, 100000000);
    try {
      final queued = await ref
          .read(budgetsControllerProvider.notifier)
          .updateLimit(b.id, next);
      if (queued) {
        if (mounted) {
          showInfoSnackBar(
            context,
            uiCopy(context, 'Ajustement enregistré hors-ligne'),
            icon: Icons.cloud_off_outlined,
          );
        }
        return;
      }
      if (!mounted) return;
    } catch (e) {
      if (!mounted) return;
      showErrorSnackBar(
        context,
        uiCopy(context, TransactionsController.messageFrom(e)),
      );
    }
  }

  Future<void> _confirmDelete(Budget b) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          uiCopy(
            ctx,
            'Supprimer le budget ${b.category} ?',
            english: 'Delete the ${b.category} budget?',
          ),
        ),
        content: Text(uiCopy(ctx, 'Tu pourras le recréer à tout moment.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(uiCopy(ctx, 'Annuler')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(uiCopy(ctx, 'Supprimer')),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        final queued = await ref
            .read(budgetsControllerProvider.notifier)
            .remove(b.id);
        if (!mounted) return;
        if (queued) {
          showInfoSnackBar(
            context,
            uiCopy(
              context,
              'Suppression enregistrée hors-ligne — synchronisation dès le retour du réseau',
            ),
            icon: Icons.cloud_off_outlined,
          );
        } else {}
      } catch (e) {
        if (!mounted) return;
        showErrorSnackBar(
          context,
          uiCopy(context, TransactionsController.messageFrom(e)),
        );
      }
    }
  }

  Future<void> _createBudgetDialog() async {
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(
          Localizations.maybeLocaleOf(context) ?? const Locale('fr'),
        );
    final existing =
        ref.read(budgetsControllerProvider).value ?? const <Budget>[];
    final used = existing.map((b) => b.category).toSet();
    final currencyCode = ref.read(currencyControllerProvider).code;
    final isXof = currencyCode == 'XOF';
    final categories = ref.read(expenseCategoriesProvider);
    final available = categories.where((c) => !used.contains(c.name)).toList();
    if (available.isEmpty) {
      showInfoSnackBar(
        context,
        uiCopy(context, 'Un budget existe déjà pour chaque catégorie.'),
      );
      return;
    }

    final result =
        await showDialog<({String category, String? categoryId, int amount})>(
          context: context,
          builder: (dialogContext) {
            var category = available.first;
            final amountController = TextEditingController();
            return StatefulBuilder(
              builder: (dialogContext, setDialogState) => AlertDialog(
                title: Text(uiCopy(dialogContext, 'Créer un budget')),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${uiCopy(dialogContext, 'Période')} : ${ref.read(periodFilterProvider).labelFor(Localizations.localeOf(dialogContext).languageCode)}',
                      style: Theme.of(dialogContext).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<Category>(
                      initialValue: category,
                      items: [
                        for (final item in available)
                          DropdownMenuItem(
                            value: item,
                            child: Text(localizeCategoryName(item.name, l10n)),
                          ),
                      ],
                      onChanged: (value) =>
                          setDialogState(() => category = value ?? category),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountController,
                      keyboardType: isXof
                          ? TextInputType.number
                          : const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                      inputFormatters: [
                        isXof
                            ? FilteringTextInputFormatter.digitsOnly
                            : FilteringTextInputFormatter.allow(
                                RegExp(r'[\d,\.]'),
                              ),
                      ],
                      decoration: InputDecoration(
                        hintText:
                            '${uiCopy(dialogContext, 'Limite')} (${currencySymbol(currencyCode)})',
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text(uiCopy(dialogContext, 'Annuler')),
                  ),
                  FilledButton(
                    onPressed: () {
                      final amount = enteredToXof(
                        amountController.text,
                        currencyCode,
                      );
                      if (amount == null || amount <= 0) return;
                      Navigator.pop(dialogContext, (
                        category: category.name,
                        categoryId: category.id,
                        amount: amount,
                      ));
                    },
                    child: Text(uiCopy(dialogContext, 'Créer')),
                  ),
                ],
              ),
            );
          },
        );
    if (result != null) {
      try {
        final queued = await ref
            .read(budgetsControllerProvider.notifier)
            .create(
              category: result.category,
              limitAmount: result.amount,
              categoryId: result.categoryId,
            );
        if (!mounted) return;
        if (queued) {
          showInfoSnackBar(
            context,
            uiCopy(
              context,
              'Budget enregistré hors-ligne — synchronisation dès le retour du réseau',
            ),
            icon: Icons.cloud_off_outlined,
          );
        } else {}
      } catch (e) {
        if (!mounted) return;
        showErrorSnackBar(
          context,
          uiCopy(context, TransactionsController.messageFrom(e)),
        );
      }
    }
  }

  Future<void> _editBudgetDialog(Budget b) async {
    final code = ref.read(currencyControllerProvider).code;
    final isXof = usesWholeCurrencyUnits(code);
    // Le champ réaffiche la limite dans la devise active (pré-remplie).
    final prefill = isXof
        ? '${b.limitAmount}'
        : CurrencyService.convertFromXof(
            b.limitAmount,
            code,
          ).toStringAsFixed(2).replaceAll('.', ',');
    final controller = TextEditingController(text: prefill);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          uiCopy(
            dialogContext,
            'Budget ${b.category}',
            english: '${b.category} budget',
          ),
        ),
        content: TextField(
          controller: controller,
          keyboardType: isXof
              ? TextInputType.number
              : const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            isXof
                ? FilteringTextInputFormatter.digitsOnly
                : FilteringTextInputFormatter.allow(RegExp(r'[\d,\.]')),
          ],
          decoration: InputDecoration(
            hintText:
                '${uiCopy(dialogContext, 'Nouvelle limite')} (${currencySymbol(code)})',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(uiCopy(dialogContext, 'Annuler')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(uiCopy(dialogContext, 'Enregistrer')),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final amount = enteredToXof(controller.text, code);
      if (amount != null && amount > 0) {
        try {
          final queued = await ref
              .read(budgetsControllerProvider.notifier)
              .updateLimit(b.id, amount);
          if (!mounted) return;
          if (queued) {
            showInfoSnackBar(
              context,
              uiCopy(
                context,
                'Limite enregistrée hors-ligne — synchronisation dès le retour du réseau',
              ),
              icon: Icons.cloud_off_outlined,
            );
          } else {}
        } catch (e) {
          if (!mounted) return;
          showErrorSnackBar(
            context,
            uiCopy(context, TransactionsController.messageFrom(e)),
          );
        }
      }
    }
  }
}
