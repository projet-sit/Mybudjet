import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_prefs_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/currency_provider.dart';
import 'currency_sheet.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/ui_copy.dart';

/// Profil personnel : carte de compte, sections réglages (informations,
/// sécurité, notifications, apparence, budgets, données), assistance et
/// déconnexion. L'espace entreprise n'apparaît pas ici.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  void _showCurrencyPicker() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => const CurrencySheet(),
    );
  }

  /// Sous-titre de la ligne Devise : nom + symbole de la devise active.
  String _currencySubtitle(CurrencyState state, AppLocalizations l10n) =>
      switch (state.code) {
        'XOF' => l10n.currencyXof,
        'XAF' => l10n.currencyXaf,
        'USD' => l10n.currencyUsd,
        'EUR' => l10n.currencyEur,
        'GBP' => l10n.currencyGbp,
        'NGN' => l10n.currencyNgn,
        'GHS' => l10n.currencyGhs,
        'MAD' => l10n.currencyMad,
        'CAD' => l10n.currencyCad,
        _ => state.code,
      };

  /// Fiche « Mes informations » : initiales, nom, e-mail et type de compte.
  Future<void> _showPersonalInfo() async {
    final user = ref.read(authControllerProvider).value?.user;
    final name = (user?.displayName.trim().isNotEmpty ?? false)
        ? user!.displayName.trim()
        : uiCopy(context, 'Utilisateur MYBUDGET');
    final email = user?.identifier ?? '';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'M';

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.deepGreenLight, AppColors.deepGreen],
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                email,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(sheetContext).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  uiCopy(sheetContext, 'Compte Personnel'),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.person_outline_rounded),
                      title: Text(uiCopy(sheetContext, 'Nom complet')),
                      subtitle: Text(name),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.mail_outline_rounded),
                      title: Text(uiCopy(sheetContext, 'Adresse e-mail')),
                      subtitle: Text(email),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        Icons.verified_outlined,
                        color: Theme.of(sheetContext).colorScheme.primary,
                      ),
                      title: Text(uiCopy(sheetContext, 'Type de compte')),
                      subtitle: Text(uiCopy(sheetContext, 'Compte Personnel')),
                    ),
                    const Divider(height: 1),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                uiCopy(sheetContext, 'Ces informations proviennent de ton compte de connexion.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final user = ref.watch(authControllerProvider).value?.user;
    final currency = ref.watch(currencyControllerProvider);
    final themeMode =
        ref.watch(themeControllerProvider).value ?? ThemeMode.system;
    final locale =
        ref.watch(localeControllerProvider).value ?? const Locale('fr');
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(
          Localizations.maybeLocaleOf(context) ?? const Locale('fr'),
        );
    final name = (user?.displayName.trim().isNotEmpty ?? false)
        ? user!.displayName.trim()
        : uiCopy(context, 'Utilisateur MYBUDGET');
    final email = user?.identifier ?? '';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'M';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
        children: [
          Text(
            l10n.profile,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            l10n.profileSubtitle,
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          _profileCard(initial: initial, name: name, email: email),
          const SizedBox(height: 20),
          _sectionBar(context, uiCopy(context, 'Préférences', english: 'Preferences')),
          _card(
            context,
            children: [
              _navTile(
                context,
                icon: Icons.dark_mode_outlined,
                title: l10n.appearance,
                subtitle: switch (themeMode) {
                  ThemeMode.dark => l10n.darkTheme,
                  ThemeMode.light => l10n.lightTheme,
                  ThemeMode.system => l10n.systemTheme,
                },
                onTap: () => _showAppearanceSheet(
                  context,
                  themeMode: themeMode,
                  locale: locale,
                  currency: currency,
                  l10n: l10n,
                ),
              ),
              const Divider(height: 1, indent: 60),
              _navTile(
                context,
                icon: Icons.language_outlined,
                title: uiCopy(context, 'Langue', english: 'Language'),
                subtitle: locale.languageCode == 'en'
                    ? l10n.english
                    : l10n.french,
                onTap: () => _showAppearanceSheet(
                  context,
                  themeMode: themeMode,
                  locale: locale,
                  currency: currency,
                  l10n: l10n,
                ),
              ),
              const Divider(height: 1, indent: 60),
              _navTile(
                context,
                icon: Icons.payments_outlined,
                title: l10n.currency,
                subtitle: _currencySubtitle(currency, l10n),
                onTap: _showCurrencyPicker,
              ),
            ],
          ),
          const SizedBox(height: 18),
          _sectionBar(
            context,
            uiCopy(context, 'Compte & Outils', english: 'Account & Tools'),
          ),
          _card(
            context,
            children: [
              _navTile(
                context,
                icon: Icons.security_rounded,
                title: l10n.accountSecurity,
                subtitle: l10n.securitySubtitle,
                onTap: () => context.push('/account/settings'),
              ),
              const Divider(height: 1, indent: 60),
              _navTile(
                context,
                icon: Icons.notifications_outlined,
                title: uiCopy(context, 'Notifications'),
                subtitle: l10n.notificationsSubtitle,
                onTap: () => context.push('/notifications'),
              ),
              const Divider(height: 1, indent: 60),
              _navTile(
                context,
                icon: Icons.account_balance_wallet_outlined,
                title: uiCopy(context, 'Portefeuilles', english: 'Wallets'),
                subtitle: uiCopy(
                  context,
                  'Gérer tes comptes et soldes',
                  english: 'Manage your accounts and balances',
                ),
                onTap: () => context.push('/wallets'),
              ),
              const Divider(height: 1, indent: 60),
              _navTile(
                context,
                icon: Icons.repeat_rounded,
                title: uiCopy(
                  context,
                  'Opérations récurrentes',
                  english: 'Recurring transactions',
                ),
                subtitle: uiCopy(
                  context,
                  'Loyer, abonnements et revenus fixes',
                  english: 'Rent, subscriptions, and fixed income',
                ),
                onTap: () => context.push('/recurring'),
              ),
              const Divider(height: 1, indent: 60),
              _navTile(
                context,
                icon: Icons.help_outline_rounded,
                title: uiCopy(context, 'Aide & FAQ', english: 'Help & FAQ'),
                subtitle: uiCopy(
                  context,
                  'Questions fréquentes et support',
                  english: 'Common questions and support',
                ),
                onTap: () => context.push('/help'),
              ),
              const Divider(height: 1, indent: 60),
              _navTile(
                context,
                icon: Icons.privacy_tip_outlined,
                title: uiCopy(
                  context,
                  'Confidentialité',
                  english: 'Privacy',
                ),
                subtitle: uiCopy(
                  context,
                  'Politique et protection des données',
                  english: 'Data protection and policy',
                ),
                onTap: () => context.push('/privacy-policy'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: scheme.error,
              backgroundColor: scheme.error.withValues(alpha: 0.06),
              side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: _logout,
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: Text(
              l10n.logout,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  void _showAppearanceSheet(
    BuildContext context, {
    required ThemeMode themeMode,
    required Locale locale,
    required CurrencyState currency,
    required AppLocalizations l10n,
  }) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  uiCopy(sheetContext, 'Apparence'),
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.dark_mode_outlined),
                  title: Text(uiCopy(sheetContext, 'Mode sombre')),
                  trailing: DropdownButtonHideUnderline(
                    child: DropdownButton<ThemeMode>(
                      value: themeMode,
                      items: [
                        DropdownMenuItem(
                          value: ThemeMode.light,
                          child: Text(l10n.lightTheme),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.dark,
                          child: Text(l10n.darkTheme),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.system,
                          child: Text(l10n.systemTheme),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          ref
                              .read(themeControllerProvider.notifier)
                              .setMode(value);
                          Navigator.pop(sheetContext);
                        }
                      },
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.language_outlined),
                  title: Text(uiCopy(sheetContext, 'Langue')),
                  trailing: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: locale.languageCode,
                      items: [
                        DropdownMenuItem(value: 'fr', child: Text(l10n.french)),
                        DropdownMenuItem(
                          value: 'en',
                          child: Text(l10n.english),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          ref
                              .read(localeControllerProvider.notifier)
                              .setLanguage(value);
                          Navigator.pop(sheetContext);
                        }
                      },
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.payments_outlined),
                  title: Text(l10n.currency),
                  subtitle: Text(_currencySubtitle(currency, l10n)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showCurrencyPicker();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Carte de compte en dégradé : initiales, nom, e-mail, badge
  /// « Compte Personnel » et chevron vers la fiche d'informations.
  Widget _profileCard({
    required String initial,
    required String name,
    required String email,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.deepGreenLight,
            AppColors.deepGreen,
            AppColors.deepGreenDark,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _showPersonalInfo,
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.22),
                shape: BoxShape.circle,
              ),
              child: Text(
                initial,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(uiCopy(dialogContext, 'Se déconnecter ?')),
        content: Text(
          uiCopy(dialogContext, 'Tes données resteront enregistrées sur le serveur.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(uiCopy(dialogContext, 'Annuler')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(uiCopy(dialogContext, 'Déconnexion')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(authControllerProvider.notifier).logout();
    } catch (_) {
      // La déconnexion locale prime : on continue vers le login.
      ref.invalidate(authControllerProvider);
    }
  }

  /// Titre de section précédé d'une barre bleue.
  Widget _sectionBar(BuildContext context, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 15,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Ligne de carte : icône ronde, titre, sous-titre et chevron.
  Widget _navTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    bool enabled = true,
    Widget? trailing,
    IconData? trailingIcon,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      enabled: enabled,
      leading: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 19, color: scheme.primary),
      ),
      title: _TileTitle(title),
      subtitle: _TileSubtitle(subtitle),
      trailing:
          trailing ??
          Icon(
            trailingIcon ?? Icons.chevron_right,
            size: trailingIcon == null ? 20 : 18,
            color: scheme.onSurfaceVariant,
          ),
      onTap: onTap,
    );
  }

  Widget _card(BuildContext context, {required List<Widget> children}) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _TileTitle extends StatelessWidget {
  const _TileTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
    );
  }
}

class _TileSubtitle extends StatelessWidget {
  const _TileSubtitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
