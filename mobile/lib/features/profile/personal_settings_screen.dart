import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/category_names.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/ui_copy.dart';
import '../../models/category.dart';
import '../../providers/app_prefs_provider.dart';
import '../../providers/category_provider.dart';
import '../../providers/currency_provider.dart';
import '../../services/category_repository.dart';
import '../profile/currency_sheet.dart';

class PersonalSettingsScreen extends ConsumerWidget {
  const PersonalSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final theme = ref.watch(themeControllerProvider).value ?? ThemeMode.system;
    final locale =
        ref.watch(localeControllerProvider).value ?? const Locale('fr');
    final categories = ref.watch(categoriesProvider);

    return Scaffold(
      appBar: AppBar(title: Text(uiCopy(context, 'Paramètres personnels'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _section(context, uiCopy(context, 'Préférences')),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: Text(uiCopy(context, 'Apparence')),
                  trailing: DropdownButton<ThemeMode>(
                    value: theme,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(
                        value: ThemeMode.system,
                        child: Text(uiCopy(context, 'Système')),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.light,
                        child: Text(uiCopy(context, 'Clair')),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.dark,
                        child: Text(uiCopy(context, 'Sombre')),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        ref
                            .read(themeControllerProvider.notifier)
                            .setMode(value);
                      }
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.language),
                  title: Text(uiCopy(context, 'Langue')),
                  trailing: DropdownButton<String>(
                    value: locale.languageCode,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(value: 'fr', child: Text(uiCopy(context, 'Français'))),
                      DropdownMenuItem(value: 'en', child: Text(uiCopy(context, 'English'))),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        ref
                            .read(localeControllerProvider.notifier)
                            .setLanguage(value);
                      }
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.currency_exchange),
                  title: Text(uiCopy(context, 'Devise d’affichage')),
                  subtitle: Text(ref.watch(currencyControllerProvider).code),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (_) => const CurrencySheet(),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.notifications_outlined),
                  title: Text(uiCopy(context, 'Notifications')),
                  subtitle: Text(uiCopy(context, 'Historique des alertes financières')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/notifications'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _section(context, uiCopy(context, 'Finances')),
          Card(
            child: Column(
              children: [
                _link(
                  context,
                  Icons.account_balance_wallet_outlined,
                  uiCopy(context, 'Portefeuilles'),
                  uiCopy(context, 'Gérer tes comptes'),
                  '/wallets',
                ),
                const Divider(height: 1),
                _link(
                  context,
                  Icons.event_repeat_outlined,
                  uiCopy(context, 'Opérations récurrentes'),
                  uiCopy(context, 'Gérer les prochaines échéances'),
                  '/recurring',
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: _section(context, uiCopy(context, 'Catégories'))),
              IconButton(
                tooltip: uiCopy(context, 'Ajouter une catégorie'),
                onPressed: () => _addCategory(context, ref),
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          Card(
            child: categories.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => ListTile(
                title: Text(uiCopy(context, 'Catégories indisponibles')),
                trailing: IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () =>
                      ref.read(categoriesProvider.notifier).refresh(),
                ),
              ),
              data: (items) => items.isEmpty
                  ? ListTile(title: Text(uiCopy(context, 'Aucune catégorie chargée')))
                  : Column(
                      children: [
                        for (final category in items)
                          _categoryTile(context, ref, category),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 18),
          _section(context, uiCopy(context, 'Compte')),
          Card(
            child: ListTile(
              leading: Icon(
                Icons.manage_accounts_outlined,
                color: scheme.primary,
              ),
              title: Text(uiCopy(context, 'Compte et sécurité')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/account/settings'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      title,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
    ),
  );

  Widget _link(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    String route,
  ) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => context.push(route),
  );

  Widget _categoryTile(
    BuildContext context,
    WidgetRef ref,
    Category category,
  ) => ListTile(
    title: Text(localizeCategoryName(category.name, AppLocalizations.of(context) ?? lookupAppLocalizations(Localizations.localeOf(context)))),
    subtitle: Text(category.type == 'income' ? uiCopy(context, 'Revenu') : uiCopy(context, 'Dépense')),
    trailing: category.isDefault
        ? null
        : PopupMenuButton<String>(
            onSelected: (action) => action == 'rename'
                ? _renameCategory(context, ref, category)
                : _deleteCategory(context, ref, category),
            itemBuilder: (menuContext) => [
              PopupMenuItem(value: 'rename', child: Text(uiCopy(menuContext, 'Renommer'))),
              PopupMenuItem(value: 'delete', child: Text(uiCopy(menuContext, 'Supprimer'))),
            ],
          ),
  );

  Future<void> _addCategory(BuildContext context, WidgetRef ref) async {
    final values = await _categoryDialog(context, title: uiCopy(context, 'Nouvelle catégorie'));
    if (values == null) return;
    try {
      await CategoryRepository.instance.create(
        type: values.$1,
        name: values.$2,
        clientId: const Uuid().v4(),
      );
      await ref.read(categoriesProvider.notifier).refreshAfterLocalChange();
    } catch (error) {
      if (context.mounted) {
        _message(context, '${uiCopy(context, 'Création impossible')} : $error');
      }
    }
  }

  Future<void> _renameCategory(
    BuildContext context,
    WidgetRef ref,
    Category category,
  ) async {
    final values = await _categoryDialog(
      context,
      title: uiCopy(context, 'Renommer la catégorie'),
      initialName: category.name,
      initialType: category.type,
    );
    if (values == null) return;
    try {
      await CategoryRepository.instance.rename(category.id, values.$2);
      await ref.read(categoriesProvider.notifier).refreshAfterLocalChange();
    } catch (error) {
      if (context.mounted) {
        _message(context, 'Modification impossible : $error');
      }
    }
  }

  Future<void> _deleteCategory(
    BuildContext context,
    WidgetRef ref,
    Category category,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(uiCopy(dialog, 'Supprimer cette catégorie ?')),
        content: Text(
          uiCopy(dialog, 'Les opérations existantes seront conservées et réaffectées à « Autres ».', english: 'Existing transactions will be kept and moved to “Other”.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(uiCopy(dialog, 'Annuler')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(uiCopy(dialog, 'Supprimer')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await CategoryRepository.instance.delete(category.id);
    } on BudgetLinkedException catch (error) {
      if (!context.mounted) return;
      final removeBudget = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(uiCopy(dialog, 'Un budget utilise cette catégorie')),
          content: Text(
            uiCopy(dialog, 'Le budget « ${error.budgets.first.name} » sera également supprimé. Continuer ?', english: 'The “${error.budgets.first.name}” budget will also be deleted. Continue?'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(uiCopy(dialog, 'Annuler')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(uiCopy(dialog, 'Continuer')),
            ),
          ],
        ),
      );
      if (removeBudget != true) return;
      await CategoryRepository.instance.delete(
        category.id,
        confirmBudgets: true,
      );
    } catch (error) {
      if (context.mounted) _message(context, 'Suppression impossible : $error');
      return;
    }
    await ref.read(categoriesProvider.notifier).refreshAfterLocalChange();
  }

  Future<(String, String)?> _categoryDialog(
    BuildContext context, {
    required String title,
    String initialName = '',
    String initialType = 'expense',
  }) async {
    final name = TextEditingController(text: initialName);
    var type = initialType;
    final result = await showDialog<(String, String)?>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                maxLength: 30,
                decoration: InputDecoration(labelText: uiCopy(context, 'Nom')),
              ),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: InputDecoration(labelText: uiCopy(context, 'Type')),
                items: [
                  DropdownMenuItem(value: 'expense', child: Text(uiCopy(context, 'Dépense'))),
                  DropdownMenuItem(value: 'income', child: Text(uiCopy(context, 'Revenu'))),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => type = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(uiCopy(context, 'Annuler')),
            ),
            FilledButton(
              onPressed: () {
                final value = name.text.trim();
                if (value.isNotEmpty) Navigator.pop(dialog, (type, value));
              },
              child: Text(uiCopy(context, 'Enregistrer')),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    return result;
  }

  void _message(BuildContext context, String text) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(uiCopy(context, text))));
}
