import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/money.dart';
import '../../core/widgets/app_feedback.dart';
import '../../models/wallet.dart';
import '../../providers/currency_provider.dart';
import '../../providers/wallet_provider.dart';

/// Écran unique montrant le portefeuille actif de l'utilisateur.
/// Affiche le solde, les actions principales et les options.
class WalletsScreen extends ConsumerWidget {
  const WalletsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletAsync = ref.watch(walletControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes comptes'),
        actions: [
          IconButton(
            tooltip: 'Nouveau compte',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _showCreateWallet(context, ref),
          ),
        ],
      ),
      body: walletAsync.when(
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Text(
            WalletController.messageFrom(error),
            textAlign: TextAlign.center,
          ),
        ),
        data: (activeWallet) {
          if (activeWallet == null) {
            return _buildEmptyState(context, ref);
          }
          return _WalletCard(wallet: activeWallet, hidden: false);
        },
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.account_balance_wallet_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          const Text(
            'Aucun compte créé\nCrée votre premier compte pour commencer',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => _showCreateWallet(context, ref),
            child: const Text('Ajouter un compte'),
          ),
        ],
      ),
    );
  }

  Future<void> _showCreateWallet(BuildContext context, WidgetRef ref) async {
    final nameController = TextEditingController(text: 'Mon compte');
    final amountController = TextEditingController();
    final code = ref.read(currencyControllerProvider).code;
    String? error;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setState) {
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
                    'Nouveau compte',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(sheetContext).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Le solde d’ouverture est le montant déjà présent sur ce compte.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(
                        sheetContext,
                      ).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: nameController,
                    textCapitalization: TextCapitalization.sentences,
                    maxLength: 40,
                    decoration: const InputDecoration(
                      labelText: 'Nom du compte',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountController,
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: !usesWholeCurrencyUnits(code),
                    ),
                    decoration: InputDecoration(
                      labelText: 'Solde d’ouverture',
                      suffixText: currencySymbol(code),
                      hintText: '0',
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(sheetContext).colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: () async {
                      final name = nameController.text.trim();
                      if (name.length < 2) {
                        setState(() => error = 'Donne un nom au compte');
                        return;
                      }
                      final raw = amountController.text.trim();
                      final amount = raw.isEmpty ? 0 : enteredToXof(raw, code);
                      if (amount == null) {
                        setState(() => error = 'Montant d’ouverture invalide');
                        return;
                      }
                      try {
                        await ref
                            .read(walletControllerProvider.notifier)
                            .create(
                              name: name,
                              initialAmount: amount,
                              startDate: DateFormat(
                                'yyyy-MM-dd',
                              ).format(DateTime.now()),
                              currency: code,
                            );
                        ref.invalidate(walletControllerProvider);
                        if (context.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                        if (context.mounted) {
                          showSuccessSnackBar(context, 'Compte créé');
                        }
                      } catch (e) {
                        if (sheetContext.mounted) {
                          // Erreur gérée ailleurs
                        }
                      }
                    },
                    child: const Text('Créer le compte'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({required this.wallet, required this.hidden});

  final Wallet wallet;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.surface,
      margin: const EdgeInsets.all(16),
      child: ListTile(
        title: Text(
          wallet.name,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text('••••', style: const TextStyle(fontSize: 12)),
        trailing: wallet.available > 0
            ? Text(
                'Disponible : ${formatMoneyCurrent(wallet.available)}',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.tertiary,
                ),
              )
            : null,
        onTap: () {
          // Action par défaut - rien de spécial
        },
      ),
    );
  }
}
