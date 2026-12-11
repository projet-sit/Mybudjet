import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/password_policy.dart';
import '../../providers/auth_provider.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/ui_copy.dart';

/// Réglages communs au compte, quel que soit l'espace actif.
class AccountSettingsScreen extends ConsumerWidget {
  const AccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = Theme.of(context).colorScheme;
    final session = ref.watch(authControllerProvider).value;
    final user = session?.user;
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(Localizations.localeOf(context));

    return Scaffold(
      appBar: AppBar(title: Text(l10n.accountSettings)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(
                user?.displayName.trim().isNotEmpty == true
                    ? user!.displayName
                    : l10n.informationsDuCompte,
              ),
              subtitle: Text(user?.identifier ?? uiCopy(context, 'Adresse de connexion')),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: Text(l10n.changerMotDePasse),
                  subtitle: Text(l10n.passwordChangeEndsSessions),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _changePassword(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: Text(l10n.privacyPolicy),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/privacy-policy'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () => _logout(context, ref),
            icon: const Icon(Icons.logout),
            label: Text(l10n.logout),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: color.error,
              side: BorderSide(color: color.error),
            ),
            onPressed: () => _deleteAccount(context, ref),
            icon: const Icon(Icons.delete_forever_outlined),
            label: Text(l10n.supprimerCompte),
          ),
          const SizedBox(height: 8),
          Text(
            uiCopy(context, 'La suppression efface définitivement le compte et les données associées.'),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: color.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(uiCopy(dialogContext, 'Se déconnecter ?')),
        content: Text(uiCopy(dialogContext, 'Tes données restent enregistrées sur ton compte.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(uiCopy(dialogContext, 'Annuler')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(uiCopy(dialogContext, 'Déconnexion')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(authControllerProvider.notifier).logout();
    } catch (_) {
      // La session locale est supprimée même si l'API est indisponible.
    }
    if (context.mounted) context.go('/login');
  }

  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirmation = TextEditingController();
    final values = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(uiCopy(dialogContext, 'Modifier le mot de passe')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: current,
              obscureText: true,
              decoration: InputDecoration(
                labelText: uiCopy(dialogContext, 'Mot de passe actuel'),
              ),
            ),
            TextField(
              controller: next,
              obscureText: true,
              decoration: InputDecoration(
                labelText: uiCopy(dialogContext, 'Nouveau mot de passe'),
              ),
            ),
            TextField(
              controller: confirmation,
              obscureText: true,
              decoration: InputDecoration(
                labelText: uiCopy(dialogContext, 'Confirmer le nouveau mot de passe'),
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
            onPressed: () => Navigator.pop(dialogContext, [
              current.text,
              next.text,
              confirmation.text,
            ]),
            child: Text(uiCopy(dialogContext, 'Enregistrer')),
          ),
        ],
      ),
    );
    current.dispose();
    next.dispose();
    confirmation.dispose();
    if (values == null || !context.mounted) return;
    final passwordError = passwordValidationError(values[1]);
    if (values[1] != values[2] || passwordError != null) {
      final message = uiCopy(
        context,
        values[1] != values[2]
            ? 'Les mots de passe ne correspondent pas.'
            : passwordError!,
      );
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    try {
      await ref
          .read(authControllerProvider.notifier)
          .changePassword(currentPassword: values[0], newPassword: values[1]);
      if (context.mounted) context.go('/login');
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
        content: Text(uiCopy(context, AuthController.messageFrom(error))),
      ),
      );
    }
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(uiCopy(dialogContext, 'Supprimer définitivement le compte ?')),
        content: Text(
          uiCopy(dialogContext, 'Cette action supprimera le compte et ses données. Elle est irréversible.'),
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
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(authControllerProvider.notifier).deleteAccount();
      if (context.mounted) context.go('/login');
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
        content: Text(uiCopy(context, AuthController.messageFrom(error))),
      ),
      );
    }
  }
}
