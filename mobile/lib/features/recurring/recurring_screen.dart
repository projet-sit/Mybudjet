import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_feedback.dart';
import '../../l10n/ui_copy.dart';
import '../../models/personal_finance.dart';
import '../../models/wallet.dart';
import '../../providers/currency_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/personal_finance_repository.dart';

/// Opérations récurrentes : salaire, loyer, abonnements, factures…
///
/// Règle importante : rien n'est créé automatiquement. Chaque échéance est
/// affichée puis confirmée par l'utilisateur avant de devenir une vraie
/// opération (jamais de dépense inventée).
class RecurringScreen extends ConsumerStatefulWidget {
  const RecurringScreen({super.key});

  @override
  ConsumerState<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends ConsumerState<RecurringScreen> {
  Future<List<RecurringOperation>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<List<RecurringOperation>> _load() {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return Future.value(const []);
    return PersonalFinanceRepository.instance.recurring(wallet.id);
  }

  void _reload() {
    setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final wallet = ref.watch(walletControllerProvider).value;

    return Scaffold(
      appBar: AppBar(title: Text(uiCopy(context, 'Opérations récurrentes'))),
      floatingActionButton: wallet == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showCreate(context, wallet),
              icon: const Icon(Icons.add_rounded),
              label: Text(uiCopy(context, 'Ajouter')),
            ),
      body: wallet == null
          ? Center(child: Text(uiCopy(context, 'Crée d’abord un compte.')))
          : RefreshIndicator(
              onRefresh: () async {
                _reload();
                await _future;
              },
              child: FutureBuilder<List<RecurringOperation>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        Text(
                          uiCopy(context, _messageFrom(snapshot.error)),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _reload,
                          child: Text(uiCopy(context, 'Réessayer')),
                        ),
                      ],
                    );
                  }
                  final operations = snapshot.data ?? const [];
                  if (operations.isEmpty) {
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(24, 40, 24, 120),
                      children: [
                        Icon(
                          Icons.event_repeat_outlined,
                          size: 56,
                          color: scheme.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          uiCopy(context, 'Aucune opération récurrente.\n'
                          'Ajoute ton salaire, ton loyer ou un abonnement : '
                          'MyBudjet te rappellera chaque échéance sans jamais '
                          'créer de dépense à ton insu.', english: 'No recurring transactions yet.\nAdd your salary, rent, or a subscription. MyBudjet will remind you about each due item without ever creating an expense without your consent.'),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    );
                  }
                  final due = operations.where((o) => o.due).toList();
                  final upcoming = operations.where((o) => !o.due).toList();
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                    children: [
                      if (due.isNotEmpty) ...[
                        _sectionLabel(context, uiCopy(context, 'À confirmer')),
                        const SizedBox(height: 8),
                        for (final operation in due)
                          _RecurringCard(
                            operation: operation,
                            wallet: wallet,
                            onRun: () => _confirmRun(operation),
                            onDelete: () => _confirmDelete(operation),
                          ),
                        const SizedBox(height: 18),
                      ],
                      if (upcoming.isNotEmpty) ...[
                        _sectionLabel(context, uiCopy(context, 'À venir')),
                        const SizedBox(height: 8),
                        for (final operation in upcoming)
                          _RecurringCard(
                            operation: operation,
                            wallet: wallet,
                            onRun: null,
                            onDelete: () => _confirmDelete(operation),
                          ),
                      ],
                    ],
                  );
                },
              ),
            ),
    );
  }

  Widget _sectionLabel(BuildContext context, String label) => Text(
    label,
    style: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w800,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );

  Future<void> _confirmRun(RecurringOperation operation) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(uiCopy(dialogContext, 'Enregistrer cette échéance ?')),
        content: Text(
          '${uiCopy(dialogContext, operation.isExpense ? 'Dépense' : 'Revenu')} '
          '${formatMoneyCurrent(operation.amount)} · ${operation.category}\n'
          '${uiCopy(dialogContext, 'Date')} : ${formatDateFr(operation.nextRunDate)}\n\n'
          '${uiCopy(dialogContext, 'Une vraie opération sera créée dans ton historique.')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(uiCopy(dialogContext, 'Plus tard')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(uiCopy(dialogContext, 'Confirmer')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await PersonalFinanceRepository.instance.runRecurring(
        wallet.id,
        operation.id,
        date: operation.nextRunDate,
      );
      await ref.read(walletControllerProvider.notifier).refresh();
      ref.invalidate(transactionsProvider);
      ref.invalidate(dashboardControllerProvider);
      ref.invalidate(statsControllerProvider);
      if (!mounted) return;
      showSuccessSnackBar(context, uiCopy(context, 'Opération enregistrée'));
      _reload();
    } catch (e) {
      if (!mounted) return;
      showErrorSnackBar(context, uiCopy(context, _messageFrom(e)));
    }
  }

  Future<void> _confirmDelete(RecurringOperation operation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(uiCopy(dialogContext, 'Supprimer cette opération récurrente ?')),
        content: Text(
          uiCopy(dialogContext, 'Les opérations déjà enregistrées dans ton historique sont conservées. Seul le rappel sera supprimé.', english: 'Transactions already recorded in your history will be kept. Only the reminder will be deleted.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(uiCopy(dialogContext, 'Annuler')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(uiCopy(dialogContext, 'Supprimer')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    try {
      await PersonalFinanceRepository.instance.deleteRecurring(
        wallet.id,
        operation.id,
      );
      if (!mounted) return;
      showSuccessSnackBar(context, uiCopy(context, 'Rappel supprimé'));
      _reload();
    } catch (e) {
      if (!mounted) return;
      showErrorSnackBar(context, uiCopy(context, _messageFrom(e)));
    }
  }

  Future<void> _showCreate(BuildContext context, Wallet wallet) async {
    final amountController = TextEditingController();
    final categoryController = TextEditingController(text: 'Loyer');
    final descriptionController = TextEditingController();
    final scheme = Theme.of(context).colorScheme;
    var type = 'expense';
    var frequency = 'monthly';
    var nextRunDate = DateTime.now();
    var paymentMethod = 'Espèces';
    var saving = false;
    String? error;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setState) {
          final code = ref.read(currencyControllerProvider).code;
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    uiCopy(sheetContext, 'Nouvelle opération récurrente'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    uiCopy(sheetContext, 'Sert de rappel : chaque échéance sera confirmée avant d’être enregistrée.', english: 'This is a reminder: each due item must be confirmed before it is recorded.'),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(uiCopy(sheetContext, 'Dépense')),
                        selected: type == 'expense',
                        onSelected: (_) => setState(() => type = 'expense'),
                      ),
                      ChoiceChip(
                        label: Text(uiCopy(sheetContext, 'Revenu')),
                        selected: type == 'income',
                        onSelected: (_) => setState(() => type = 'income'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountController,
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: !usesWholeCurrencyUnits(code),
                    ),
                    decoration: InputDecoration(
                      labelText: uiCopy(sheetContext, 'Montant'),
                      suffixText: currencySymbol(code),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: categoryController,
                    maxLength: 40,
                    decoration: InputDecoration(
                      labelText: uiCopy(sheetContext, 'Catégorie'),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descriptionController,
                    maxLength: 120,
                    decoration: InputDecoration(
                      labelText: uiCopy(sheetContext, 'Description (optionnel)'),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: frequency,
                    decoration: InputDecoration(labelText: uiCopy(sheetContext, 'Fréquence')),
                    items: [
                      DropdownMenuItem(
                        value: 'daily',
                        child: Text(uiCopy(sheetContext, 'Chaque jour')),
                      ),
                      DropdownMenuItem(
                        value: 'weekly',
                        child: Text(uiCopy(sheetContext, 'Chaque semaine')),
                      ),
                      DropdownMenuItem(
                        value: 'monthly',
                        child: Text(uiCopy(sheetContext, 'Chaque mois')),
                      ),
                      DropdownMenuItem(
                        value: 'yearly',
                        child: Text(uiCopy(sheetContext, 'Chaque année')),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => frequency = value);
                    },
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.event_outlined, color: scheme.primary),
                    title: Text(uiCopy(sheetContext, 'Prochaine échéance')),
                    subtitle: Text(formatDateFr(_iso(nextRunDate))),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: sheetContext,
                        initialDate: nextRunDate,
                        firstDate: DateTime.now().subtract(
                          const Duration(days: 365),
                        ),
                        lastDate: DateTime.now().add(
                          const Duration(days: 3650),
                        ),
                      );
                      if (picked != null) setState(() => nextRunDate = picked);
                    },
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: paymentMethod,
                    decoration: InputDecoration(
                      labelText: uiCopy(sheetContext, 'Mode de paiement'),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'Espèces',
                        child: Text(uiCopy(sheetContext, 'Espèces')),
                      ),
                      DropdownMenuItem(
                        value: 'Mobile Money',
                        child: Text(uiCopy(sheetContext, 'Mobile Money')),
                      ),
                    DropdownMenuItem(value: 'Carte', child: Text(uiCopy(sheetContext, 'Carte'))),
                      DropdownMenuItem(
                        value: 'Virement',
                        child: Text(uiCopy(sheetContext, 'Virement')),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => paymentMethod = value);
                    },
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      error!,
                      style: TextStyle(color: scheme.error, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            final amount = enteredToXof(
                              amountController.text.trim(),
                              code,
                            );
                            final category = categoryController.text.trim();
                            if (amount == null || amount <= 0) {
                              setState(() => error = uiCopy(sheetContext, 'Entre un montant valide'));
                              return;
                            }
                            if (category.length < 2) {
                              setState(
                                () => error = uiCopy(sheetContext, 'Indique une catégorie'),
                              );
                              return;
                            }
                            setState(() {
                              saving = true;
                              error = null;
                            });
                            try {
                              await PersonalFinanceRepository.instance
                                  .createRecurring(
                                    wallet.id,
                                    type: type,
                                    amount: amount,
                                    category: category,
                                    description: descriptionController.text,
                                    paymentMethod: type == 'expense'
                                        ? paymentMethod
                                        : null,
                                    frequency: frequency,
                                    nextRunDate: _iso(nextRunDate),
                                  );
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              }
                              if (context.mounted) {
                                showSuccessSnackBar(
                                  context,
                                  uiCopy(context, 'Opération récurrente ajoutée'),
                                );
                              }
                              _reload();
                            } catch (e) {
                              if (sheetContext.mounted) {
                                setState(() {
                                  saving = false;
                                  error = _messageFrom(e);
                                });
                              }
                            }
                          },
                    child: saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : Text(uiCopy(sheetContext, 'Ajouter')),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static String _iso(DateTime date) =>
      DateFormat('yyyy-MM-dd').format(date);

  static String _messageFrom(Object? error) {
    if (error == null) return 'Une erreur est survenue';
    final message = error.toString();
    return message
        .replaceFirst('Exception: ', '')
        .replaceFirst('DioException [bad response]: ', '');
  }
}

class _RecurringCard extends StatelessWidget {
  const _RecurringCard({
    required this.operation,
    required this.wallet,
    required this.onRun,
    required this.onDelete,
  });

  final RecurringOperation operation;
  final Wallet wallet;
  final VoidCallback? onRun;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = operation.isExpense ? scheme.error : AppColors.deepGreen;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: operation.due
              ? scheme.primary.withValues(alpha: 0.7)
              : scheme.outline,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              operation.isExpense
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              color: color,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        operation.category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    if (operation.due) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Échéance',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatMoneyCurrent(operation.amount)} · '
                  '${RecurringOperation.frequencyLabel(operation.frequency)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Prochaine : ${formatDateFr(operation.nextRunDate)}'
                  '${operation.description != null && operation.description!.isNotEmpty ? ' · ${operation.description}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (onRun != null)
            TextButton(
              onPressed: onRun,
              child: Text(uiCopy(context, 'Enregistrer')),
            ),
          IconButton(
            tooltip: 'Supprimer',
            icon: const Icon(Icons.delete_outline, size: 19),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
