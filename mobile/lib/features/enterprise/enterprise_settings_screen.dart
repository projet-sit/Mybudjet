import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_logo.dart';
import '../../l10n/app_localizations.dart';

/// Page de paramètres de l'espace entreprise.
/// Naviguée depuis ProfileScreen via context.go('/enterprise/settings').
class EnterpriseSettingsScreen extends ConsumerWidget {
  const EnterpriseSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final color = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.parametresEntreprise),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- PROFIL ENTREPRISE ---
            _buildEnterpriseProfileSection(context, l10n, color),

            const SizedBox(height: 24),

            // --- INFORMATIONS ADMINISTRATIVES ---
            _buildAdministrativeSection(context, l10n, color),

            const SizedBox(height: 24),

            // --- PRÉFÉRENCES FINANCIÈRES ---
            _buildFinancialPreferencesEnterpriseSection(context, l10n, color),

            const SizedBox(height: 24),

            // --- FACTURATION ---
            _buildBillingSection(context, l10n, color),

            const SizedBox(height: 24),

            // --- COLLABORATEURS ---
            _buildCollaboratorsSection(context, l10n, color),

            const SizedBox(height: 24),

            // --- ABONNEMENT ---
            _buildSubscriptionSection(context, l10n, color),

            const SizedBox(height: 24),

            // --- ACTIONS ---
            _buildActionsSection(context, l10n, color),
          ],
        ),
      ),
    );
  }

  /// Section Profil entreprise
  Widget _buildEnterpriseProfileSection(
      BuildContext context, AppLocalizations l10n, ColorScheme colorScheme) {
    return Card(
      color: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.profilEntreprise,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),

            ListTile(
              title: Text(
                'Nom commercial',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              enabled: false,
            ),

            ListTile(
              title: Text(
                'Raison sociale',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              enabled: false,
            ),

            ListTile(
              title: Text(
                'Secteur d\'activité',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              enabled: false,
            ),

            ListTile(
              title: Text(
                'Description',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              enabled: false,
              maxLines: 2,
            ),
          ],
        ),
      ),
    );
  }

  /// Section Informations administratives
  Widget _buildAdministrativeSection(
      BuildContext context, AppLocalizations l10n, ColorScheme colorScheme) {
    return Card(
      color: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.informationsAdministratives,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),

            ListTile(
              title: Text(
                'Identifiant fiscal',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              hintText: 'Ex: SIRET, TVA',
            ),

            ListTile(
              title: Text(
                'IFU',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              hintText: 'Unité Bénin',
              enabled: false,
            ),

            ListTile(
              title: Text(
                'RCCM',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              hintText: 'Optionnel selon pays',
              enabled: false,
            ),

            ListTile(
              title: Text(
                'Informations de facturation',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              maxLines: 2,
            ),
          ],
        ),
      ),
    );
  }

  /// Section Préférences financières professionnelles
  Widget _buildFinancialPreferencesEnterpriseSection(
      BuildContext context, AppLocalizations l10n, ColorScheme colorScheme) {
    return Card(
      color: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.preferencesFinancieresEntreprise,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),

            // Devise principale
            _buildDropdownTile(context, l10n.devisePrincipale, {'XOF': 'FCFA', 'EUR': 'EUR', 'USD': 'USD'}, colorScheme),

            const SizedBox(height: 12),

            // Paramètres de taxes
            _buildDropdownTile(context, l10n.tauxTvaParDefaut, {'18%': '18%', '20%': '20%', 'Non applicable': 'Non applicable'}, colorScheme),

            const SizedBox(height: 12),

            // Préférences de facturation
            _buildBillingPreferences(context, colorScheme),
          ],
        ),
      ),
    );
  }

  /// Widget helper pour les listes déroulantes
  Widget _buildDropdownTile(
      BuildContext context, String label, Map<String, String> items, ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        DropdownButtonFormField<String>(
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
          ),
          items: items.keys.map((String value) {
            return DropdownMenuItem<String>(
              value: value,
              child: Text(items[value]!),
            );
          }).toList(),
          onChanged: (_) {},
        ),
      ],
    );
  }

  /// Section Préférences de facturation
  Widget _buildBillingPreferences(BuildContext context, ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Préférences de facturation',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        _buildDropdownTile(context, 'Préfixe de numérotation', {'AA-': 'AA-', 'Y-': 'Y-', 'None': 'Aucun'}, colorScheme),
        const SizedBox(height: 8),
        _buildDropdownTile(context, 'Délai de paiement par défaut', {'30 jours': '30 jours', '45 jours': '45 jours', '60 jours': '60 jours'}, colorScheme),
      ],
    );
  }

  /// Section Collaborateurs
  Widget _buildCollaboratorsSection(
      BuildContext context, AppLocalizations l10n, ColorScheme colorScheme) {
    return Card(
      color: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.collaborateurs,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),

            // Message si aucun collaborateur
            const Text(
              'Aucun collaborateur',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF5B7C94),
              ),
            ),

            const SizedBox(height: 16),

            // Bouton inviter
            ElevatedButton.icon(
              onPressed: () => _showAddCollaboratorDialog(context),
              icon: const Icon(Icons.person_add),
              label: const Text('Inviter un collaborateur'),
            ),
          ],
        ),
      ),
    );
  }

  /// Section Abonnement
  Widget _buildSubscriptionSection(
      BuildContext context, AppLocalizations l10n, ColorScheme colorScheme) {
    return Card(
      color: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.abonnement,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),

            // Formule actuelle
            Card(
              color: colorScheme.surface,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.subscription,
                          color: colorScheme.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        const Text('Formule actuelle :'),
                        const Spacer(),
                        const Text('Premium'),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Text('Statut : ', style: TextStyle(color: Colors.green)),
                        const Text('Actif'),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Text('Essai gratuit : ',
                            style: TextStyle(color: Colors.blue)),
                        const Text('14 jours restants'),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Gestion de l'essai
            Card(
              color: colorScheme.surface,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          color: colorScheme.outline,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        const Text('Gestion de l'essai gratuit :'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                        'L'essai gratuit de 14 jours est géré côté backend. Toute modification '
                        'des paramètres d\'essai invalidera l\'essai en cours.'),
                    const SizedBox(height: 8),
                    const Text(
                        'Ne pas réinitialiser l\'essai en modifiant les paramètres de '
                        'l\'application.'),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Historique des paiements
            Card(
              color: colorScheme.surface,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.history_outlined,
                          color: colorScheme.outline,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        const Text('Historique des paiements'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                        'Aucun paiement enregistré pour le moment. Les paiements de vos '
                        'clients apparaîtront ici.'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Section Actions
  Widget _buildActionsSection(BuildContext context, AppLocalizations l10n, ColorScheme colorScheme) {
    return Card(
      color: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.actions,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),

            // Gérer l'abonnement
            ListTile(
              leading: Icon(Icons.subscription_outlined,
                  color: colorScheme.outline),
              title: Text(
                'Gérer l\'abonnement',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                'Changer de formule ou résilier',
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              onTap: () => context.go('/enterprise/subscription'),
            ),

            const Divider(height: 24, color: Color(0xFFE0EFF8)),

            // Informations SasPay
            ListTile(
              leading: Icon(Icons.payments_outlined,
                  color: colorScheme.outline),
              title: Text(
                'Configuration SasPay',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                'Identifiant marchand, notifications',
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              onTap: () => _showSasPayInfo(context),
            ),

            const Divider(height: 24, color: Color(0xFFE0EFF8)),

            // Support
            ListTile(
              leading: Icon(Icons.support_outlined,
                  color: colorScheme.outline),
              title: Text(
                'Support enterprise',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                'Contactez notre équipe enterprise',
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              onTap: () => context.push('/enterprise/support'),
            ),
          ],
        ),
      ),
    );
  }

  /// Configuration SasPay info
  void _showSasPayInfo(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'Configuration SasPay',
          style: TextStyle(color: colorScheme.primary),
        ),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'L\'identifiant marchand et les secrets ne doivent jamais être '
                  'stockés en clair dans l\'application Flutter. Toute configuration '
                  'sensible doit être réalisée et stockée côté backend.'),
                const SizedBox(height: 16),
              Text(
                  'Contactez votre administrateur ou l\'équipe support pour '
                  'configurer SasPay sur votre compte marchand.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  /// Inviter un collaborateur
  void _showAddCollaboratorDialog(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'Inviter un collaborateur',
          style: TextStyle(color: colorScheme.primary),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              decoration: InputDecoration(
                labelText: 'Email du collaborateur',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.emailAddress,
              validator: (value) =>
                  value!.isEmpty ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              decoration: InputDecoration(
                labelText: 'Rôle',
                border: OutlineInputBorder(),
              ),
              validator: (value) => value!.isEmpty ? 'Required' : null,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              // TODO: Invite collaborator via repository
              Navigator.pop(dialogContext);
              _showSnackBar(context, 'Collaborateur invité');
            },
          ),
        ],
      ),
    );
  }

  void _showSnackBar(BuildContext context, String message) {
    final colorScheme = Theme.of(context).colorScheme;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: colorScheme.surface,
        action: SnackBarAction(
          label: 'Undo',
          textColor: colorScheme.primary,
          onPressed: () {},
        ),
      ),
    );
  }
}