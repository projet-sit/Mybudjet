import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_localizations.dart';

/// Page de paramètres généraux du compte.
/// Commune aux espaces personnel et entreprise.
class AccountSettingsScreen extends ConsumerWidget {
  const AccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Paramètres du compte'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- INFORMATIONS DE CONNEXION ---
            _buildAuthSection(context, color, l10n),

            const SizedBox(height: 24),

            // --- INFORMATIONS DU COMPTE ---
            _buildAccountInfoSection(context, color, l10n),

            const SizedBox(height: 24),

            // --- SÉCURITÉ ---
            _buildSecuritySection(context, color, l10n),

            const SizedBox(height: 24),

            // --- SESSIONS ET APPAREILS ---
            _buildSessionsSection(context, color, l10n),

            const SizedBox(height: 24),

            // --- ACTIONS ---
            _buildActionsSection(context, color, l10n),
          ],
        ),
      ),
    );
  }

  /// Section Informations de connexion
  Widget _buildAuthSection(BuildContext context, ColorScheme color, AppLocalizations l10n) {
    return Card(
      color: color.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.informationsConnexion,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),

            ListTile(
              leading: Icon(Icons.lock_outlined, color: color.outline),
              title: Text(
                'Modifier le mot de passe',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              trailing: const Icon(Icons.chevron_right, color: Color(0xFFE0EFF8)),
              onTap: () {},
            ),

            const Divider(height: 24, color: Color(0xFFE0EFF8)),

            ListTile(
              leading: Icon(Icons.verified_outlined, color: color.outline),
              title: Text(
                'Vérification de l\'email',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              trailing: Icon(Icons.check_circle, color: Colors.green, size: 20),
            ),
          ],
        ),
      ),
    );
  }

  /// Section Informations du compte
  Widget _buildAccountInfoSection(BuildContext context, ColorScheme color, AppLocalizations l10n) {
    return Card(
      color: color.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.informationsDuCompte,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),

            ListTile(
              leading: Icon(Icons.phone_outlined, color: color.outline),
              title: Text(
                'Téléphone',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'Numéro de téléphone facultatif',
                style: TextStyle(fontSize: 11, color: color.onSurfaceVariant),
              ),
              trailing: const Icon(Icons.chevron_right, color: Color(0xFFE0EFF8)),
            ),

            const SizedBox(height: 12),

            ListTile(
              leading: Icon(Icons.swap_horiz_outlined, color: color.outline),
              title: Text(
                'Passer d\'un espace à l\'autre',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'Passer de personnel à entreprise ou inversement',
                style: TextStyle(fontSize: 11, color: color.onSurfaceVariant),
              ),
              trailing: const Icon(Icons.chevron_right, color: Color(0xFFE0EFF8)),
              onTap: () {
                if (!context.mounted) return;
                context.go('/personal');
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Section Sécurité
  Widget _buildSecuritySection(BuildContext context, ColorScheme color, AppLocalizations l10n) {
    return Card(
      color: color.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sécurité',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),

            // Masquer les soldes
            ListTile(
              leading: Icon(Icons.remove_red_eye_outlined, color: color.primary),
              title: Text('Masquer les soldes'),
              subtitle: Text(
                'Cacher les soldes des portefeuilles de la vue d\'accueil',
                style: TextStyle(fontSize: 11, color: color.onSurfaceVariant),
              ),
              trailing: const Icon(Icons.chevron_right, color: Color(0xFFE0EFF8)),
            ),

            const Divider(height: 24, color: Color(0xFFE0EFF8)),

            // Déverrouillage biométrique
            ListTile(
              leading: Icon(Icons.fingerprint_outlined, color: color.primary),
              title: Text('Déverrouillage biométrique'),
              subtitle: Text(
                'Authentification faciale ou empreinte digitale',
                style: TextStyle(fontSize: 11, color: color.onSurfaceVariant),
              ),
              trailing: const Icon(Icons.chevron_right, color: Color(0xFFE0EFF8)),
            ),

            const Divider(height: 24, color: Color(0xFFE0EFF8)),

            // Gérer les sessions
            ListTile(
              leading: Icon(Icons.remove, color: color.outline),
              title: Text('Sessions actives'),
              subtitle: Text(
                'Voir et fermer les sessions sur d\'autres appareils',
                style: TextStyle(fontSize: 11, color: color.onSurfaceVariant),
              ),
              trailing: const Icon(Icons.chevron_right, color: Color(0xFFE0EFF8)),
              onTap: () {},
            ),
          ],
        ),
      ),
    );
  }

  /// Section Sessions et appareils
  Widget _buildSessionsSection(BuildContext context, ColorScheme color, AppLocalizations l10n) {
    return Card(
      color: color.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sessions',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),

            const Text(
              'Aucune session distante active',
              style: TextStyle(fontSize: 12, color: Color(0xFF5B7C94)),
            ),

            const SizedBox(height: 16),

            ListTile(
              leading: Icon(Icons.logout_outlined, color: color.outline),
              title: Text(
                'Déconnexion de tous les appareils',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'L\'utilisateur sera déconnecté de tous ses appareils',
                style: TextStyle(fontSize: 11, color: color.onSurfaceVariant),
              ),
              trailing: const Icon(Icons.chevron_right, color: Color(0xFFE0EFF8)),
              onTap: () {
                if (!context.mounted) return;
                context.go('/login');
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Section Actions
  Widget _buildActionsSection(BuildContext context, ColorScheme color, AppLocalizations l10n) {
    return Card(
      color: color.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Actions',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),

            // Exportation des données
            ListTile(
              leading: Icon(Icons.download_outlined, color: color.outline),
              title: Text(
                'Exportation des données',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'Télécharger vos données personnelles',
                style: TextStyle(fontSize: 11, color: color.onSurfaceVariant),
              ),
              trailing: const Icon(Icons.chevron_right, color: Color(0xFFE0EFF8)),
              onTap: () {},
            ),

            const Divider(height: 24, color: Color(0xFFE0EFF8)),

            // Suppression du compte
            OutlinedButton.icon(
              onPressed: () {},
              icon: const Icon(Icons.delete_forever_outlined, color: Color(0xFFE0EFF8)),
              label: const Text('Supprimer mon compte'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
                side: BorderSide(
                    color: Theme.of(context).colorScheme.error.withValues(alpha: 0.5)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}