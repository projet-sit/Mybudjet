import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/auth_provider.dart';
import '../../providers/space_provider.dart';

/// Réglages communs au compte, quel que soit l'espace actif.
class AccountSettingsScreen extends ConsumerWidget {
  const AccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = Theme.of(context).colorScheme;
    final session = ref.watch(authControllerProvider).value;
    final activeSpace = ref.watch(activeSpaceProvider);
    final user = session?.user;

    return Scaffold(
      appBar: AppBar(title: const Text('Compte et sécurité')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(
                user?.displayName.trim().isNotEmpty == true
                    ? user!.displayName
                    : 'Mon compte',
              ),
              subtitle: Text(user?.identifier ?? 'Adresse de connexion'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.swap_horiz),
                  title: const Text('Changer d’espace'),
                  subtitle: Text(
                    activeSpace == 'enterprise'
                        ? 'Espace entreprise actif'
                        : 'Espace personnel actif',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _switchSpace(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Modifier le mot de passe'),
                  subtitle: const Text(
                    'Le changement fermera les autres sessions.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _changePassword(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.mail_outline),
                  title: const Text('Invitations entreprise'),
                  subtitle: const Text('Consulter les invitations reçues'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/enterprise/invitations'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('Confidentialité'),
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
            label: const Text('Se déconnecter'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: color.error,
              side: BorderSide(color: color.error),
            ),
            onPressed: () => _deleteAccount(context, ref),
            icon: const Icon(Icons.delete_forever_outlined),
            label: const Text('Supprimer mon compte'),
          ),
          const SizedBox(height: 8),
          Text(
            'La suppression efface définitivement le compte et les données associées.',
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
        title: const Text('Se déconnecter ?'),
        content: const Text('Tes données restent enregistrées sur ton compte.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Déconnexion'),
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

  Future<void> _switchSpace(BuildContext context, WidgetRef ref) async {
    final current = ref.read(activeSpaceProvider);
    final next = current == 'enterprise' ? 'personal' : 'enterprise';
    await ref.read(activeSpaceProvider.notifier).set(next);
    try {
      await ref.read(spacesProvider.notifier).select(next);
    } catch (_) {
      // Le choix local reste utilisable hors ligne.
    }
    if (!context.mounted) return;
    if (next == 'personal') {
      context.go('/home');
      return;
    }
    final spaces = ref.read(spacesProvider).value;
    context.go(
      spaces?.isEnterpriseConfigured == true
          ? '/enterprise/home'
          : '/enterprise/setup',
    );
  }

  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirmation = TextEditingController();
    final values = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Modifier le mot de passe'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: current,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Mot de passe actuel',
              ),
            ),
            TextField(
              controller: next,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Nouveau mot de passe',
              ),
            ),
            TextField(
              controller: confirmation,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Confirmer le nouveau mot de passe',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, [
              current.text,
              next.text,
              confirmation.text,
            ]),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    current.dispose();
    next.dispose();
    confirmation.dispose();
    if (values == null || !context.mounted) return;
    if (values[1].length < 6 || values[1] != values[2]) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Le nouveau mot de passe doit contenir au moins 6 caractères et les confirmations doivent correspondre.',
          ),
        ),
      );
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
        SnackBar(content: Text(AuthController.messageFrom(error))),
      );
    }
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer définitivement le compte ?'),
        content: const Text(
          'Cette action supprimera le compte et ses données. Elle est irréversible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Supprimer'),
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
        SnackBar(content: Text(AuthController.messageFrom(error))),
      );
    }
  }
}
