import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/money.dart';
import '../../providers/currency_provider.dart';
import '../../l10n/app_localizations.dart';

/// Panneau de sélection de la devise (Profil → Devise).
///
/// - neuf devises disponibles, XOF sélectionné par défaut ;
/// - affichage uniquement du nom et du symbole de chaque devise ;
/// - les taux sont rafraîchis en arrière-plan, rien n'est affiché à ce sujet ;
/// - au changement : confirmation de conversion vers la devise sélectionnée.
class CurrencySheet extends ConsumerWidget {
  const CurrencySheet({super.key});

  Future<void> _pick(BuildContext context, WidgetRef ref, String code) async {
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(
          Localizations.maybeLocaleOf(context) ?? const Locale('fr'),
        );
    final current = ref.read(currencyControllerProvider).code;
    if (code == current) {
      Navigator.of(context).pop();
      return;
    }
    // Confirmation courte au changement de devise.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.changeCurrency),
        content: Text(l10n.currencyConversionNotice),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.change),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(currencyControllerProvider.notifier).setCurrency(code);
    if (code != 'XOF' && code != 'XAF' && code != 'EUR') {
      // Taux le plus frais possible juste après le basculement — silencieux.
      unawaited(ref.read(currencyControllerProvider.notifier).refreshRates());
    }
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(
          Localizations.maybeLocaleOf(context) ?? const Locale('fr'),
        );
    final state = ref.watch(currencyControllerProvider);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.currency,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            for (final code in supportedCurrencies)
              _CurrencyTile(
                code: code,
                selected: code == state.code,
                onTap: () => _pick(context, ref, code),
              ),
          ],
        ),
      ),
    );
  }
}

class _CurrencyTile extends StatelessWidget {
  const _CurrencyTile({
    required this.code,
    required this.selected,
    required this.onTap,
  });

  final String code;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: 0.08)
            : scheme.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? scheme.primary : scheme.outline,
              ),
            ),
            child: Row(
              children: [
                Text(
                  currencySymbol(code),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _currencyName(
                      AppLocalizations.of(context) ??
                          lookupAppLocalizations(
                            Localizations.maybeLocaleOf(context) ??
                                const Locale('fr'),
                          ),
                      code,
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle, color: scheme.primary, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _currencyName(AppLocalizations l10n, String code) => switch (code) {
  'XOF' => l10n.currencyXof,
  'XAF' => l10n.currencyXaf,
  'USD' => l10n.currencyUsd,
  'EUR' => l10n.currencyEur,
  'GBP' => l10n.currencyGbp,
  'NGN' => l10n.currencyNgn,
  'GHS' => l10n.currencyGhs,
  'MAD' => l10n.currencyMad,
  'CAD' => l10n.currencyCad,
  _ => code,
};
