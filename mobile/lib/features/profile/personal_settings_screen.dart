import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_logo.dart';
import '../../providers/app_prefs_provider.dart';
import '../../providers/currency_provider.dart';
import '../../providers/category_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../providers/profile_photo_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/space_provider.dart';
import '../../core/utils/money.dart';
import '../../l10n/app_localizations.dart';

/// Page de paramètres de l'espace personnel.
/// Naviguée depuis ProfileScreen via context.go('/personal/settings').
class PersonalSettingsScreen extends ConsumerWidget {
  const PersonalSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = Theme.of(context).colorScheme;
    final alerts = ref.watch(alertsEnabledProvider).value ?? true;
    final currency = ref.watch(currencyControllerProvider);
    final locale = ref.watch(localeControllerProvider);
    final themeMode = ref.watch(themeControllerProvider);
    final wallet = ref.watch(walletControllerProvider);
    final user = ref.read(authControllerProvider).value?.user;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Paramètres personnels'),
        backgroundColor: color.surface,
        foregroundColor: color.onSurface,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- PROFIL PERSONNEL ---
            _buildProfileSection(context, ref, user, wallet),

            const SizedBox(height: 24),

            // --- PRÉFÉRENCES FINANCIÈRES ---
            _buildFinancialPreferencesSection(context, ref, currency),

            const SizedBox(height: 24),

            // --- GESTION DES PORTEFEUILLES ---
            _buildWalletsSection(context, ref, wallet),

            const SizedBox(height: 24),

            // --- CATÉGORIES ---
            _buildCategoriesSection(context, ref),

            const SizedBox(height: 24),

            // --- NOTIFICATIONS ---
            _buildNotificationsSection(context, ref, alerts),

            const SizedBox(height: 24),

            // --- ACTIONS ---
            _buildActionsSection(context, ref),
          ],
        ),
      ),
    );
  }

  /// Section Profil personnel
  Widget _buildProfileSection(
      BuildContext context, WidgetRef ref, dynamic user, Wallet? wallet) {
    final l10n = AppLocalizations.of(context)!;

    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Photo de profil
            InkWell(
              borderRadius: BorderRadius.circular(34),
              onTap: () => _showPhotoOptions(context, ref),
              child: Stack(
                clip: Clip.none,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFE0EFF8), Color(0xFF38BDF8)],
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: user != null
                        ? ClipOval(
                            child: Image.memory(
                              user.photoBytes ??
                                  kDefaultPhotoBytes,
                              width: 80,
                              height: 80,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => _initialsWidget(user),
                            ),
                          )
                        : _initialsWidget(user),
                  ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border(
                          color: Color(0xFFE0EFF8),
                          width: 2,
                        ),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.photo_camera,
                          size: 13,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Nom d'utilisateur
            Text(
              user?.displayName ?? l10n.userMybudget,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0B3552),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),

            // Identifiant
            Text(
              user?.identifier ?? '',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _initialsWidget(dynamic user) {
    final initial =
        user?.displayName?.trim().isNotEmpty == true
            ? user.displayName.trim()[0].toUpperCase()
            : 'M';
    return Text(
      initial,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 26,
        fontWeight: FontWeight.w800,
      ),
    );
  }

  // Default photo bytes when no photo is selected
  static const kDefaultPhotoBytes = Uint8List(0);

  /// Section Préférences financières
  Widget _buildFinancialPreferencesSection(
      BuildContext context, WidgetRef ref, CurrencyState currency) {
    final l10n = AppLocalizations.of(context)!;

    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(context, l10n.preferencesFinancieres),
            const SizedBox(height: 8),

            // Devise d'affichage
            _buildCurrencyDropdown(context, ref, currency, l10n),

            const SizedBox(height: 12),

            // Format des montants
            _buildFormatDropdown(context, l10n),

            const SizedBox(height: 12),

            // Format de date
            _buildDateFormatDropdown(context, l10n),

            const SizedBox(height: 12),

            // Premier jour de la semaine
            _buildWeekStartDropdown(context, l10n),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrencyDropdown(
      BuildContext context, WidgetRef ref, CurrencyState currency,
      AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tileTitle(context, l10n.deviseDAffichage),
        DropdownButtonFormField<String>(
          value: currency.code,
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
          ),
          items: <String>['XOF', 'XAF', 'USD', 'EUR', 'GBP'].map((String value) {
            return DropdownMenuItem<String>(
              value: value,
              child: Text(l10n['currency$value'] ?? value),
            );
          }).toList(),
          onChanged: (String? newValue) {
            if (newValue != null) {
              ref.read(currencyControllerProvider).setCurrency(newValue);
            }
          },
        ),
      ],
    );
  }

  Widget _buildFormatDropdown(BuildContext context, AppLocalizations l10n) {
    return _buildSimpleDropdown(context, l10n.formatMontant,
        {'Standard': 'standard', 'Regroupé': 'grouped'});
  }

  Widget _buildDateFormatDropdown(BuildContext context, AppLocalizations l10n) {
    return _buildSimpleDropdown(context, l10n.formatDate,
        {'Jour/Mois': 'dd/MM/yyyy', 'Mois/Jour': 'MM/dd/yyyy', 'Année': 'yyyy'});
  }

  Widget _buildWeekStartDropdown(BuildContext context, AppLocalizations l10n) {
    return _buildSimpleDropdown(context, l10n.premierJourSemaine,
        {'Lundi': 'monday', 'Dimanche': 'sunday'});
  }

  Widget _buildSimpleDropdown(BuildContext context, String label,
      Map<String, String> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tileTitle(context, label),
        DropdownButtonFormField<String>(
          value: null,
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

  /// Section Gestion des portefeuilles
  Widget _buildWalletsSection(
      BuildContext context, WidgetRef ref, Wallet? wallet) {
    final l10n = AppLocalizations.of(context)!;

    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(context, l10n.gestionDesPortefeuilles),
            const SizedBox(height: 8),

            if (wallet == null) ...[
              _tileSubtitle(
                  context, l10n.creerPremierPortefeuille),
              const SizedBox(height: 8),
              _disabledTile(context, l10n.tapPourConfigurer),
            ] ...[
              _tileTitle(context, '${l10n.monPortefeuille} ${wallet.name}'),
              const SizedBox(height: 4),
              _tileSubtitle(context,
                  'Solde : ${formatMoneyCurrent(wallet.balance)}'),
              const SizedBox(height: 8),
              // Devise du portefeuille
              _tileSubtitle(context, 'Devise : ${wallet.currency}'),
              const Divider(height: 24),
            ] ...[
              // Liste des portefeuilles
              ..._buildWalletsList(context, ref),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWalletsList(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoryProvider);

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: categories.value?.length ?? 0 + 1, // +1 for "Add wallet"
      itemBuilder: (context, index) {
        if (index >= (categories.value?.length ?? 0)) {
          // Add wallet button
          return _addWalletTile(context);
        }
        final cat = categories.value?.elementAt(index);
        return _walletTile(context, cat);
      },
    );
  }

  Widget _addWalletTile(BuildContext context) {
    return ListTile(
      leading: Icon(Icons.add_chart_outlined,
          color: Theme.of(context).colorScheme.primary),
      title: const Text('Ajouter un portefeuille'),
      trailing: const Icon(Icons.chevron_right,
          color: Color(0xFFE0EFF8)),
      onTap: () => _showAddWalletDialog(context),
    );
  }

  Widget _walletTile(BuildContext context, dynamic cat) {
    return ListTile(
      leading: Icon(Icons.account_balance_wallet_outlined,
          color: Theme.of(context).colorScheme.primary),
      title: Text(cat.name),
      trailing: const Icon(Icons.chevron_right,
          color: Color(0xFFE0EFF8)),
      onTap: () => _showWalletDetails(context, cat),
    );
  }

  Widget _showWalletDetails(BuildContext context, dynamic cat) {
    return showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(cat.name),
        content: const Text('Configuration de portefeuille en cours'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Configurer'),
          ),
        ],
      ),
    );
  }

  Widget _showAddWalletDialog(BuildContext context) {
    final nameController = TextEditingController();
    final amountController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    return showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Nouveau portefeuille'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Nom du portefeuille',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value!.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: amountController,
                decoration: const InputDecoration(
                  labelText: 'Montant initial',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Required';
                  }
                  if (int.tryParse(value) == null) {
                    return 'Nombre valide requis';
                  }
                  if (int.parse(value) < 0) {
                    return 'Doit être positif';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                // TODO: Add wallet via repository
                Navigator.pop(dialogContext, {
                  'name': nameController.text,
                  'initialAmount': int.parse(amountController.text),
                });
              }
            },
            child: const Text('Créer'),
          ),
        ],
      ),
    );
  }

  /// Section Catégories
  Widget _buildCategoriesSection(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final categories = ref.watch(categoryProvider);

    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(context, l10n.catégories),
            const SizedBox(height: 8),

            // Catégories existantes
            ..._buildExistingCategories(context, ref),

            const SizedBox(height: 16),

            // Bouton ajouter
            _addCategoryButton(context, ref),
          ],
        ),
      ),
    );
  }

  Widget _buildExistingCategories(
      BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoryProvider).value ?? const [];

    if (categories.isEmpty) {
      return _tileSubtitle(
          context, 'Aucune catégorie — utilisez les par défaut');
    }

    return Column(
      children: categories.map((cat) {
        return _categoryTile(context, cat);
      }).toList(),
    );
  }

  Widget _categoryTile(BuildContext context, dynamic cat) {
    final color = Theme.of(context).colorScheme;

    return Card(
      color: color.surface,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.primary.withValues(alpha: 0.1),
          child: Icon(
            _categoryIcon(cat.name),
            color: color.primary,
            size: 20,
          ),
        ),
        title: Text(cat.name),
        subtitle: Text(
          '${_categoryOperationCount(cat)} ${l10n.opérations}',
          style: const TextStyle(
            fontSize: 11,
            color: Color(0xFF5B7C94),
          ),
        ),
        trailing: Wrap(
          children: [
            IconButton(
              icon: const Icon(Icons.edit, size: 18,
                  color: Color(0xFF38BDF8)),
              onPressed: () => _editCategory(context, cat),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 18,
                  color: Color(0xFFE0EFF8)),
              onPressed: () => _deleteCategory(context, cat),
            ),
          ],
        ),
      ),
    );
  }

  IconData _categoryIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('aliment') ||
        lower.contains('food')) return Icons.restaurant;
    if (lower.contains('transpor') || lower.contains('transport'))
        return Icons.directions_car;
    if (lower.contains('logement') || lower.contains('home')) return Icons.home;
    if (lower.contains('santé') || lower.contains('health')) return Icons.medical_services;
    if (lower.contains('éduc') || lower.contains('education')) return Icons.school;
    if (lower.contains('commun') || lower.contains('commun')) return Icons.group;
    if (lower.contains('loisir') || lower.contains('loisir') ||
        lower.contains('divert')) return Icons.movie;
    if (lower.contains('achat') || lower.contains('shop')) return Icons.shopping_basket;
    if (lower.contains('famille')) return Icons.family_restroom;
    if (lower.contains('salaire') || lower.contains('salary')) return Icons.money;
    if (lower.contains('commerce')) return Icons.business;
    return Icons.category;
  }

  int _categoryOperationCount(Category cat) {
    // Compter les opérations associées - simplifié
    return 0;
  }

  Widget _addCategoryButton(BuildContext context, WidgetRef ref) {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: () => _showAddCategoryDialog(context, ref),
        child: Text(
          '+ ${AppLocalizations.of(context)!.nouvelleCatégorie}',
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _showAddCategoryDialog(BuildContext context, WidgetRef ref) {
    final nameController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    return showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Nouvelle catégorie'),
        content: Form(
          key: formKey,
          child: TextFormField(
            decoration: const InputDecoration(
              labelText: 'Nom de la catégorie',
              border: OutlineInputBorder(),
            ),
            validator: (value) =>
                value!.isEmpty ? 'Required' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                // TODO: Add category via repository
                Navigator.pop(dialogContext);
              }
            },
            child: const Text('Créer'),
          ),
        ],
      ),
    );
  }

  /// Section Notifications
  Widget _buildNotificationsSection(
      BuildContext context, WidgetRef ref, bool alerts) {
    final l10n = AppLocalizations.of(context)!;
    final color = Theme.of(context).colorScheme;

    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(context, l10n.notifications),
            const SizedBox(height: 8),

            // Alertes de budget
            SwitchListTile.adaptive(
              value: alerts,
              onChanged: (value) async {
                await ref
                    .read(alertsEnabledProvider.notifier)
                    .setEnabled(value);
                if (value) {
                  final granted =
                      await BudgetAlertsService.instance.requestPermission();
                  if (!mounted) return;
                  if (!granted) {
                    if (!context.mounted) return;
                    _showSnackBar(context,
                        'Notifications refusées. Autorise-les dans les réglages Android');
                    // Revenir à l'état précédent
                    await ref
                        .read(alertsEnabledProvider.notifier)
                        .setEnabled(false);
                  }
                }
              },
              secondary: Icon(
                Icons.notifications_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: _TileTitle('Alertes de budget'),
              subtitle: const _TileSubtitle(
                  'Notifier à 80 % et 100 % du budget'),
            ),

            const Divider(height: 24, color: Color(0xFFE0EFF8)),

            // Rappels de dépenses
            SwitchListTile.adaptive(
              value: true, // TODO: read from prefs
              onChanged: (value) {
                // TODO: save preference
              },
              secondary: Icon(
                Icons.receipt_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: _TileTitle('Rappels de dépenses'),
              subtitle: const _TileSubtitle('Saisir une dépense quotidienne'),
            ),

            const Divider(height: 24, color: Color(0xFFE0EFF8)),

            // Rappels de revenus récurrents
            SwitchListTile.adaptive(
              value: true, // TODO: read from prefs
              onChanged: (value) {
                // TODO: save preference
              },
              secondary: Icon(
                Icons.schedule_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: _TileTitle('Rappels de revenus récurrents'),
              subtitle: const _TileSubtitle('Salaire, loyer, abonnements'),
            ),

            const Divider(height: 24, color: Color(0xFFE0EFF8)),

            // Résumé hebdomadaire
            SwitchListTile.adaptive(
              value: true, // TODO: read from prefs
              onChanged: (value) {
                // TODO: save preference
              },
              secondary: Icon(
                Icons.calendar_today_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: _TileTitle('Résumé financier hebdomadaire'),
              subtitle: const _TileSubtitle('Tous les dimanches à 9h'),
            ),

            const Divider(height: 24, color: Color(0xFFE0EFF8)),

            // Bilan mensuel
            SwitchListTile.adaptive(
              value: true, // TODO: read from prefs
              onChanged: (value) {
                // TODO: save preference
              },
              secondary: Icon(
                Icons.bar_chart_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: _TileTitle('Bilan mensuel'),
              subtitle: const _TileSubtitle('1er du mois à 8h'),
            ),
          ],
        ),
      ),
    );
  }

  /// Section Actions
  Widget _buildActionsSection(BuildContext context, WidgetRef ref) {
    final color = Theme.of(context).colorScheme;

    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(context, 'Actions'),
            const SizedBox(height: 8),

            // Réinitialiser les préférences
            ListTile(
              leading: Icon(Icons.restore_outlined,
                  color: Theme.of(context).colorScheme.outline),
              title: _TileTitle('Réinitialiser les préférences'),
              subtitle: const _TileSubtitle('Remettre les valeurs par défaut'),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              onTap: () => _resetPreferences(context, ref),
            ),

            const Divider(height: 24, color: Color(0xFFE0EFF8)),

            // Vider le cache
            ListTile(
              leading: Icon(Icons.cleaning_services_outlined,
                  color: Theme.of(context).colorScheme.outline),
              title: _TileTitle('Vider le cache'),
              subtitle: const _TileSubtitle('Supprimer les données temporaires'),
              trailing: const Icon(Icons.chevron_right,
                  color: Color(0xFFE0EFF8)),
              onTap: () => _clearCache(context),
            ),
          ],
        ),
      ),
    );
  }

  void _resetPreferences(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Réinitialiser les préférences'),
        content: const Text(
            'Tes préférences personnelles seront remises à zéro.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              // Reset theme to light
              ref.read(themeControllerProvider.notifier).setMode(ThemeMode.light);
              // Reset locale to French
              ref.read(localeControllerProvider.notifier).setLanguage('fr');
              // Reset alerts to enabled
              ref.read(alertsEnabledProvider.notifier).setEnabled(true);
              Navigator.pop(dialogContext);
              _showSnackBar(context, 'Préférences réinitialisées');
            },
            child: const Text('Réinitialiser'),
          ),
        ],
      ),
    );
  }

  void _clearCache(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Vider le cache'),
        content: const Text(
            'Voulez-vous supprimer les données temporaires ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              // Clear various caches
              Navigator.pop(dialogContext);
              _showSnackBar(context, 'Cache vidé');
            },
          ),
        ],
      ),
    );
  }

  void _showSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Theme.of(context).colorScheme.surface,
        action: SnackBarAction(
          label: 'Undo',
          textColor: Theme.of(context).colorScheme.primary,
          onPressed: () {},
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }

  Widget _tileTitle(BuildContext context, String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _tileSubtitle(BuildContext context, String subtitle) {
    return Text(
      subtitle,
      style: TextStyle(
        fontSize: 11,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }

  Widget _disabledTile(BuildContext context, String subtitle) {
    return ListTile(
      leading: Icon(Icons.lock_outline,
          color: Theme.of(context).colorScheme.outline),
      title: const Text('Non disponible'),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: const Icon(Icons.lock_open,
          color: Color(0xFFE0EFF8)),
    );
  }
}