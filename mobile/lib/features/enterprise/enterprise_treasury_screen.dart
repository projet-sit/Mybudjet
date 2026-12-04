import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/money.dart';
import 'enterprise_models.dart';
import 'enterprise_repository.dart';

/// Trésorerie de l'espace entreprise : soldes des comptes professionnels,
/// revenus / dépenses et journal des transactions.
///
/// Données isolées de l'espace personnel (tables dédiées côté serveur).
class EnterpriseTreasuryScreen extends StatefulWidget {
  const EnterpriseTreasuryScreen({super.key});

  @override
  State<EnterpriseTreasuryScreen> createState() =>
      _EnterpriseTreasuryScreenState();
}

class _EnterpriseTreasuryScreenState extends State<EnterpriseTreasuryScreen> {
  List<EnterpriseAccount> _accounts = [];
  List<EnterpriseTransaction> _transactions = [];
  FinanceSummary? _summary;
  String _filter = ''; // '' | 'income' | 'expense'
  bool _loading = true;
  bool _error = false;

  bool get _english => Localizations.localeOf(context).languageCode == 'en';
  String tr(String fr, String en) => _english ? en : fr;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final accounts = await EnterpriseRepository.instance.listAccounts();
      final transactions = await EnterpriseRepository.instance.listTransactions(
        type: _filter.isEmpty ? null : _filter,
      );
      final summary = await EnterpriseRepository.instance.summary();
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _transactions = transactions.transactions;
        _summary = summary;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // -------------------------------------------------------------- actions

  Future<void> _addAccount() async {
    final name = TextEditingController();
    final amount = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Nouveau compte', 'New account')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              maxLength: 100,
              decoration: InputDecoration(
                labelText: tr('Nom du compte', 'Account name'),
                hintText: tr('Banque, caisse, mobile money…', 'Bank, cash…'),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr('Solde initial (XOF)', 'Opening balance (XOF)'),
                hintText: '0',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('Annuler', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(tr('Créer', 'Create')),
          ),
        ],
      ),
    );
    if (saved != true) return;
    try {
      await EnterpriseRepository.instance.createAccount(
        name: name.text.trim(),
        initialAmount: int.tryParse(amount.text.trim()) ?? 0,
      );
      _message(tr('Compte créé', 'Account created'));
      await _load();
    } catch (_) {
      _message(
        tr(
          'Création impossible. Vérifie ta connexion et réessaie.',
          'Could not create. Check your connection and try again.',
        ),
      );
    }
  }

  Future<void> _addTransaction() async {
    if (_accounts.isEmpty) {
      await _addAccount();
      return;
    }
    var type = 'income';
    var accountId = _accounts.first.id;
    final label = TextEditingController();
    final amount = TextEditingController();
    final category = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(tr('Nouvelle transaction', 'New transaction')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Type revenu / dépense.
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'income',
                      label: Text(tr('Revenu', 'Income')),
                      icon: const Icon(Icons.trending_up_rounded, size: 18),
                    ),
                    ButtonSegment(
                      value: 'expense',
                      label: Text(tr('Dépense', 'Expense')),
                      icon: const Icon(Icons.trending_down_rounded, size: 18),
                    ),
                  ],
                  selected: {type},
                  onSelectionChanged: (selection) =>
                      setDialogState(() => type = selection.first),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: accountId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: tr('Compte', 'Account'),
                  ),
                  items: [
                    for (final account in _accounts)
                      DropdownMenuItem(
                        value: account.id,
                        child: Text(
                          account.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => accountId = value);
                    }
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: label,
                  autofocus: true,
                  maxLength: 180,
                  decoration: InputDecoration(
                    labelText: tr('Libellé', 'Label'),
                    hintText: tr('Vente, loyer, carburant…', 'Sales, rent…'),
                  ),
                ),
                TextField(
                  controller: amount,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: tr('Montant (XOF)', 'Amount (XOF)'),
                    hintText: '0',
                  ),
                ),
                TextField(
                  controller: category,
                  maxLength: 80,
                  decoration: InputDecoration(
                    labelText: tr('Catégorie (optionnel)', 'Category (optional)'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(tr('Annuler', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(tr('Enregistrer', 'Save')),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    try {
      await EnterpriseRepository.instance.createTransaction(
        accountId: accountId,
        type: type,
        amount: int.tryParse(amount.text.trim()) ?? 0,
        label: label.text.trim(),
        category: category.text.trim(),
      );
      _message(tr('Transaction enregistrée', 'Transaction saved'));
      await _load();
    } catch (_) {
      _message(
        tr(
          'Enregistrement impossible (solde insuffisant ?). Réessaie.',
          'Could not save (insufficient balance?). Try again.',
        ),
      );
    }
  }

  Future<void> _deleteTransaction(EnterpriseTransaction tx) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Supprimer la transaction ?', 'Delete transaction?')),
        content: Text(
          tr(
            '« ${tx.label} » sera retirée du compte. Le solde est recrédité.',
            '“${tx.label}” will be removed. The balance is credited back.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('Annuler', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.expenseRed,
            ),
            child: Text(tr('Supprimer', 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await EnterpriseRepository.instance.deleteTransaction(tx.id);
      await _load();
    } catch (_) {
      _message(
        tr(
          'Suppression impossible (solde insuffisant ?). Réessaie.',
          'Could not delete (insufficient balance?). Try again.',
        ),
      );
    }
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_outlined, size: 48, color: scheme.primary),
              const SizedBox(height: 12),
              Text(
                tr(
                  'Impossible de charger la trésorerie',
                  'Could not load treasury',
                ),
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: Text(tr('Réessayer', 'Retry')),
              ),
            ],
          ),
        ),
      );
    }

    final summary = _summary;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        children: [
          Text(
            tr('Trésorerie', 'Treasury'),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 10),
          // Solde global.
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [scheme.primary, scheme.primary.withValues(alpha: 0.78)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Solde total', 'Total balance'),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  formatMoney(summary?.balanceXof ?? 0),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _flowPill(
                        icon: Icons.trending_up_rounded,
                        label: tr('Revenus', 'Income'),
                        value: formatMoney(summary?.incomeXof ?? 0),
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _flowPill(
                        icon: Icons.trending_down_rounded,
                        label: tr('Dépenses', 'Expenses'),
                        value: formatMoney(summary?.expenseXof ?? 0),
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Comptes.
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Comptes', 'Accounts'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _addAccount,
                icon: const Icon(Icons.add, size: 18),
                label: Text(tr('Ajouter', 'Add')),
              ),
            ],
          ),
          for (final account in _accounts)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 18,
                    backgroundColor: AppColors.deepGreenLight,
                    child: Icon(
                      Icons.account_balance_outlined,
                      size: 18,
                      color: AppColors.deepGreenDark,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      account.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatMoney(account.balance),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: AppColors.textDark,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          // Ajout d'une transaction (l'écran vit dans l'IndexedStack du
          // shell : pas de FAB possible ici, donc un bouton explicite).
          FilledButton.icon(
            onPressed: _addTransaction,
            icon: const Icon(Icons.add),
            label: Text(
              tr('Nouvelle transaction', 'New transaction'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 12),
          // Filtres.
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Transactions', 'Transactions'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _filterChip('', tr('Toutes', 'All')),
              _filterChip('income', tr('Revenus', 'Income')),
              _filterChip('expense', tr('Dépenses', 'Expenses')),
            ],
          ),
          const SizedBox(height: 10),
          if (_transactions.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    size: 38,
                    color: scheme.primary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('Aucune transaction', 'No transactions'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr(
                      'Ajoute un revenu ou une dépense pour démarrer.',
                      'Add income or expense to get started.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            )
          else
            for (final tx in _transactions) _transactionTile(tx),
        ],
      ),
    );
  }

  Widget _flowPill({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: color.withValues(alpha: 0.85),
                ),
              ),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _filterChip(String value, String label) {
    final selected = _filter == value;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12.5)),
      selected: selected,
      onSelected: (_) async {
        setState(() => _filter = value);
        await _load();
      },
      selectedColor: AppColors.deepGreenLight,
      labelStyle: TextStyle(
        color: selected ? AppColors.deepGreenDark : AppColors.textMuted,
        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
      ),
    );
  }

  Widget _transactionTile(EnterpriseTransaction tx) {
    final income = tx.isIncome;
    final color = income ? AppColors.incomeGreen : AppColors.expenseRed;
    return Dismissible(
      key: ValueKey(tx.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 18),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: AppColors.expenseRed.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.delete_outline, color: AppColors.expenseRed),
      ),
      onDismissed: (_) => _deleteTransaction(tx),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: color.withValues(alpha: 0.12),
              child: Icon(
                income ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                size: 18,
                color: color,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.label.isEmpty ? '—' : tx.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      DateFormatUtil.formatDate(tx.occurredOn),
                      if (tx.category.isNotEmpty) tx.category,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${income ? '+' : '−'}${formatMoney(tx.amountXof, withCurrency: false)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
