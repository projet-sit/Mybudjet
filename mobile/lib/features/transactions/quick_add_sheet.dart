import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../models/categories.dart';
import '../../models/transaction.dart';
import '../../providers/sync_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/outbox.dart';

/// Formulaire plein écran d'ajout / modification d'une opération :
/// - vrai champ numérique pour le montant
/// - choix Dépense / Revenu
/// - sélection de catégorie (avec champ obligatoire « Préciser » si « Autres »)
/// - mode de paiement (pour les dépenses)
/// - aucun champ Note ni sélecteur « Aujourd'hui » (date du jour par défaut).
class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key, this.editing});

  final Transaction? editing;

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  static const _paymentMethods = ['Espèces', 'Mobile Money', 'Carte', 'Virement'];

  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _otherController = TextEditingController();

  String _mode = 'expense';
  String _category = 'Alimentation';
  String _paymentMethod = 'Espèces';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final tx = widget.editing;
    if (tx != null) {
      _mode = tx.type == 'income' ? 'income' : 'expense';
      _amountController.text = '${tx.amount}';
      _category = tx.category;
      _paymentMethod = tx.paymentMethod != null && _paymentMethods.contains(tx.paymentMethod)
          ? tx.paymentMethod!
          : 'Espèces';
      if (tx.category == 'Autres' && tx.description != null) {
        _otherController.text = tx.description!;
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _otherController.dispose();
    super.dispose();
  }

  List<String> get _categories => _mode == 'expense'
      ? ExpenseCategories.list.map((e) => e.$1).toList()
      : IncomeCategories.list;

  bool get _isOtherCategory => _category == 'Autres';

  void _setMode(String mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _category = _categories.first;
      if (!_isOtherCategory) _otherController.clear();
    });
  }

  String _resolveDate() {
    if (widget.editing != null) return widget.editing!.date;
    final selectedMonth = ref.read(selectedBudgetMonthProvider);
    final now = DateTime.now();
    if (selectedMonth == currentMonthKey(now)) {
      return DateFormat('yyyy-MM-dd').format(now);
    }
    return '$selectedMonth-01';
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final raw = _amountController.text.replaceAll(' ', '').trim();
    final amount = int.tryParse(raw) ?? 0;
    if (amount <= 0) {
      _snack('Entre un montant valide');
      return;
    }

    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) {
      _snack("Aucun portefeuille — crée-le d'abord");
      return;
    }

    final otherText = _otherController.text.trim();
    final description = _isOtherCategory && otherText.isNotEmpty
        ? otherText
        : (widget.editing?.category == _category ? widget.editing?.description : null);

    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final tx = Transaction(
        id: widget.editing?.id ?? '',
        walletId: wallet.id,
        type: _mode,
        amount: amount,
        category: _category,
        description: description,
        date: _resolveDate(),
        time: widget.editing?.time ?? DateFormat('HH:mm').format(DateTime.now()),
        paymentMethod: _mode == 'expense' ? _paymentMethod : null,
      );
      WriteResult result;
      if (widget.editing == null) {
        result = await Outbox.instance.createTransaction(wallet.id, tx);
      } else {
        result = await Outbox.instance.updateTransaction(wallet.id, tx);
      }
      if (!result.queued) {
        await ref.read(transactionsProvider.notifier).refreshAll();
      } else {
        ref.invalidate(dashboardControllerProvider);
        ref.invalidate(walletControllerProvider);
        ref.invalidate(transactionsProvider);
        await ref.read(syncInfoProvider.notifier).refresh();
      }
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.queued
                ? 'Enregistrée hors-ligne — synchronisation dès le retour du réseau'
                : (widget.editing == null ? 'Opération enregistrée' : 'Opération modifiée'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _snack(TransactionsController.messageFrom(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final fieldBg = isDark ? AppColors.darkBg : AppColors.offWhite;
    final isEditing = widget.editing != null;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
        title: Text(isEditing ? 'Modifier l’opération' : 'Nouvelle opération'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Type : Dépense / Revenu
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: fieldBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: scheme.outline),
                        ),
                        child: Row(
                          children: [
                            _segment('Dépense', 'expense', scheme),
                            _segment('Revenu', 'income', scheme),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Vrai champ de saisie du montant
                      Text(
                        'Montant',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _amountController,
                        autofocus: !isEditing,
                        keyboardType: const TextInputType.numberWithOptions(decimal: false),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(9),
                        ],
                        onChanged: (_) => setState(() {}),
                        textInputAction: _isOtherCategory
                            ? TextInputAction.next
                            : TextInputAction.done,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: scheme.onSurface,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Ex : 5000',
                          suffixText: 'FCFA',
                          suffixStyle: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurfaceVariant,
                          ),
                          filled: true,
                          fillColor: scheme.surface,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 18,
                          ),
                        ),
                        validator: (value) {
                          final parsed = int.tryParse((value ?? '').replaceAll(' ', '').trim());
                          if (parsed == null || parsed <= 0) {
                            return 'Saisis un montant supérieur à 0';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 22),

                      // Catégorie
                      Text(
                        'Catégorie',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final name in _categories)
                            ChoiceChip(
                              label: Text(
                                name,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: _category == name
                                      ? scheme.onPrimary
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                              selected: _category == name,
                              selectedColor: scheme.primary,
                              backgroundColor: scheme.surface,
                              showCheckmark: false,
                              side: BorderSide(
                                color: _category == name ? scheme.primary : scheme.outline,
                              ),
                              onSelected: (_) {
                                setState(() {
                                  _category = name;
                                  if (name != 'Autres') _otherController.clear();
                                });
                              },
                            ),
                        ],
                      ),

                      // Champ obligatoire quand « Autres » est sélectionné
                      if (_isOtherCategory) ...[
                        const SizedBox(height: 18),
                        Text(
                          _mode == 'expense'
                              ? 'Préciser la dépense'
                              : 'Préciser la source du revenu',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _otherController,
                          textCapitalization: TextCapitalization.sentences,
                          maxLength: 120,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: _mode == 'expense'
                                ? 'Ex : Réparation téléphone, don, coiffeur…'
                                : 'Ex : Remboursement, prime, vente…',
                            counterText: '',
                            prefixIcon: Icon(Icons.edit_outlined, color: scheme.primary),
                          ),
                          validator: (value) {
                            if (!_isOtherCategory) return null;
                            if ((value ?? '').trim().isEmpty) {
                              return _mode == 'expense'
                                  ? 'Précise dans quoi la dépense a été effectuée'
                                  : 'Précise la catégorie du revenu';
                            }
                            return null;
                          },
                        ),
                      ],

                      // Mode de paiement pour les dépenses
                      if (_mode == 'expense') ...[
                        const SizedBox(height: 22),
                        Text(
                          'Mode de paiement',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final method in _paymentMethods)
                              ChoiceChip(
                                label: Text(
                                  method,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: _paymentMethod == method
                                        ? scheme.onPrimary
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                                selected: _paymentMethod == method,
                                selectedColor: scheme.primary,
                                backgroundColor: scheme.surface,
                                showCheckmark: false,
                                side: BorderSide(
                                  color: _paymentMethod == method
                                      ? scheme.primary
                                      : scheme.outline,
                                ),
                                onSelected: (_) => setState(() => _paymentMethod = method),
                              ),
                          ],
                        ),
                      ],

                      // Aperçu discret
                      if ((int.tryParse(_amountController.text.replaceAll(' ', '')) ?? 0) > 0) ...[
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            '${_mode == 'expense' ? 'Dépense' : 'Revenu'} : ${formatXof(int.parse(_amountController.text.replaceAll(' ', '')))} • ${_isOtherCategory && _otherController.text.trim().isNotEmpty ? _otherController.text.trim() : _category}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Bouton d'action fixé en bas du formulaire plein écran
              Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  8,
                  20,
                  MediaQuery.paddingOf(context).bottom + 16,
                ),
                child: Container(
                  width: double.infinity,
                  height: 54,
                  decoration: BoxDecoration(
                    gradient: _saving
                        ? null
                        : const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [AppColors.deepGreenLight, AppColors.deepGreen],
                          ),
                    color: _saving ? scheme.primary.withValues(alpha: 0.5) : null,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: _saving ? null : _save,
                      child: Center(
                        child: _saving
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                isEditing ? 'Mettre à jour' : 'Enregistrer',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _segment(String label, String mode, ColorScheme scheme) {
    final selected = _mode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () => _setMode(mode),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected ? scheme.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: scheme.primary.withValues(alpha: 0.14),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
