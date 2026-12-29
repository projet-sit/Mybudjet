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

/// Saisie rapide (maquette) : Dépense/Revenu, montant, catégories, pavé numérique,
/// plus options facultatives (note, date, mode de paiement).
/// Sert aussi à modifier une opération existante.
class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key, this.editing});

  final Transaction? editing;

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  static const _paymentMethods = ['Espèces', 'Mobile Money', 'Carte', 'Virement'];

  String _mode = 'expense';
  String _amount = '';
  String _category = 'Alimentation';
  String _paymentMethod = 'Espèces';
  late DateTime _selectedDate;
  late final TextEditingController _noteController;
  bool _showDetails = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final tx = widget.editing;
    if (tx != null) {
      _mode = tx.type == 'income' ? 'income' : 'expense';
      _amount = '${tx.amount}';
      _category = tx.category;
      _paymentMethod = tx.paymentMethod != null && _paymentMethods.contains(tx.paymentMethod)
          ? tx.paymentMethod!
          : 'Espèces';
      _selectedDate = DateTime.tryParse(tx.date) ?? DateTime.now();
      _noteController = TextEditingController(text: tx.description ?? '');
      _showDetails = (tx.description?.trim().isNotEmpty ?? false);
    } else {
      _selectedDate = DateTime.now();
      _noteController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  List<String> get _categories => _mode == 'expense'
      ? ExpenseCategories.list.map((e) => e.$1).toList()
      : IncomeCategories.list;

  void _setMode(String mode) {
    setState(() {
      _mode = mode;
      _category = _categories.first;
    });
  }

  void _key(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      if (key == '⌫') {
        if (_amount.isNotEmpty) {
          _amount = _amount.substring(0, _amount.length - 1);
        }
      } else if (key == '000') {
        if (_amount.isNotEmpty && _amount.length + 3 <= 9) {
          _amount += '000';
        }
      } else {
        if (_amount == '0') _amount = '';
        if (_amount.length + 1 <= 9) _amount += key;
      }
      _amount = _amount.replaceFirst(RegExp(r'^0+'), '');
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 3, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  String _formatDateChip(DateTime d) {
    final now = DateTime.now();
    if (d.year == now.year && d.month == now.month && d.day == now.day) {
      return 'Aujourd’hui';
    }
    return DateFormat('dd/MM/yyyy').format(d);
  }

  Future<void> _save() async {
    final amount = int.tryParse(_amount.isEmpty ? '0' : _amount) ?? 0;
    if (amount <= 0) {
      _snack('Entre un montant');
      return;
    }
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) {
      _snack("Aucun portefeuille — crée-le d'abord");
      return;
    }

    final note = _noteController.text.trim();
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final tx = Transaction(
        id: widget.editing?.id ?? '',
        walletId: wallet.id,
        type: _mode,
        amount: amount,
        category: _category,
        description: note.isEmpty ? null : note,
        date: DateFormat('yyyy-MM-dd').format(_selectedDate),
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
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fieldBg = isDark ? AppColors.darkBg : AppColors.offWhite;
    final label = _amount.isEmpty ? '0' : formatXof(int.parse(_amount), withCurrency: false);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: fieldBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    _segment('Dépense', 'expense', scheme),
                    _segment('Revenu', 'income', scheme),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: label,
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                        letterSpacing: -0.5,
                      ),
                    ),
                    TextSpan(
                      text: ' FCFA',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final name = _categories[i];
                    final selected = name == _category;
                    return GestureDetector(
                      onTap: () => setState(() => _category = name),
                      child: Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: selected ? scheme.primary : scheme.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: selected ? scheme.primary : scheme.outline),
                        ),
                        child: Text(
                          name,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),

              // Date + bouton Détails (note & mode de paiement)
              Row(
                children: [
                  ActionChip(
                    avatar: Icon(Icons.calendar_today_outlined, size: 14, color: scheme.primary),
                    label: Text(
                      _formatDateChip(_selectedDate),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    onPressed: _pickDate,
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: Icon(
                      _showDetails ? Icons.expand_less_rounded : Icons.edit_note_rounded,
                      size: 16,
                      color: scheme.primary,
                    ),
                    label: Text(
                      _showDetails ? 'Masquer détails' : 'Note / paiement',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    onPressed: () => setState(() => _showDetails = !_showDetails),
                  ),
                ],
              ),

              if (_showDetails) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _noteController,
                  maxLength: 120,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    hintText: 'Note facultative (ex : Déjeuner, taxi...)',
                    counterText: '',
                    filled: true,
                    fillColor: fieldBg,
                    prefixIcon: Icon(Icons.notes_rounded, size: 18, color: scheme.primary),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
                if (_mode == 'expense') ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _paymentMethods.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, i) {
                        final method = _paymentMethods[i];
                        final selected = method == _paymentMethod;
                        return ChoiceChip(
                          label: Text(method, style: const TextStyle(fontSize: 11)),
                          selected: selected,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(() => _paymentMethod = method),
                        );
                      },
                    ),
                  ),
                ],
              ],

              const SizedBox(height: 10),
              for (final row in const [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
                ['000', '0', '⌫'],
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      for (final key in row)
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: key == row.last ? 0 : 6,
                            ),
                            child: Material(
                              color: fieldBg,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _key(key),
                                onLongPress: key == '⌫'
                                    ? () {
                                        HapticFeedback.mediumImpact();
                                        setState(() => _amount = '');
                                      }
                                    : null,
                                child: SizedBox(
                                  height: 46,
                                  child: Center(
                                    child: Text(
                                      key,
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.onSurface,
                                      ),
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
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                height: 50,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.deepGreenLight, AppColors.deepGreen],
                  ),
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
                              child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                            )
                          : Text(
                              widget.editing == null ? 'Enregistrer' : 'Mettre à jour',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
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
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? scheme.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: scheme.primary.withValues(alpha: 0.15),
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
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
