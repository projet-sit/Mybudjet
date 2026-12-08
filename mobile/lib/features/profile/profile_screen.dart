import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_feedback.dart';
import '../../providers/app_prefs_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/currency_provider.dart';
import '../../providers/profile_photo_provider.dart';
import '../../providers/shell_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/cache_service.dart';
import '../../services/outbox.dart';
import '../../services/budget_alerts_service.dart';
import '../../services/transaction_pdf_export_service.dart';
import 'currency_sheet.dart';
import '../reset/reset_flow.dart';
import '../../l10n/app_localizations.dart';

/// Profil personnel : carte de compte, sections réglages (informations,
/// sécurité, notifications, apparence, budgets, données), assistance et
/// déconnexion. L'espace entreprise n'apparaît pas ici.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _exporting = false;

  Future<void> _exportPdf() async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    setState(() => _exporting = true);
    try {
      final path = await TransactionPdfExportService.export(
        walletId: wallet.id,
        walletName: wallet.name,
        displayName: ref.read(authControllerProvider).value?.user.displayName,
      );
      await CacheService.instance.shareFile(path);
      if (!mounted) return;
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(
          context,
          'Export PDF impossible. Vérifie ta connexion puis réessaie.',
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _showCurrencyPicker() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => const CurrencySheet(),
    );
  }

  Future<void> _contactSupport() async {
    // Le numéro n'apparaît nulle part dans l'UI : uniquement dans les constantes.
    try {
      final launched = await launchUrl(
        AppConstants.whatsappContactUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) _snack('Impossible d’ouvrir WhatsApp');
    } catch (_) {
      if (mounted) _snack('Impossible d’ouvrir WhatsApp');
    }
  }

  void _snack(String message) {
    showErrorSnackBar(context, message);
  }

  Future<void> _resetAll() => showResetAllFlow(context, ref);

  /// Bascule sur un onglet de la coquille (Accueil / Opérations / Budgets).
  void _goTab(int index) {
    HapticFeedback.selectionClick();
    ref.read(shellTabProvider.notifier).set(index);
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

  /// Interrupteur « Alertes de budget » : à l'activation, demande la permission
  /// POST_NOTIFICATIONS (Android 13+). En cas de refus, l'interrupteur reste coupé.
  Future<void> _toggleBudgetAlerts(bool value) async {
    if (value) {
      final granted = await BudgetAlertsService.instance.requestPermission();
      if (!mounted) return;
      if (!granted) {
        showWarningSnackBar(
          context,
          'Notifications refusées. Autorise-les dans les réglages Android pour recevoir les alertes de budget.',
        );
        return;
      }
    }
    await ref.read(alertsEnabledProvider.notifier).setEnabled(value);
  }

  Future<void> _pickPhoto(BuildContext context, ImageSource source) async {
    try {
      // Android : la caméra est une permission dangereuse → demande à chaud.
      if (source == ImageSource.camera) {
        final status = await Permission.camera.request();
        if (!status.isGranted) {
          if (!context.mounted) return;
          showErrorSnackBar(
            context,
            'Caméra non autorisée. Autorise-la dans les réglages Android.',
          );
          return;
        }
      }
      await ref.read(profilePhotoProvider.notifier).setFromPick(source);
      if (context.mounted) {}
    } catch (_) {
      if (!context.mounted) return;
      showErrorSnackBar(
        context,
        'Photo impossible. Vérifie les autorisations de la galerie/caméra.',
      );
    }
  }

  Future<void> _removePhoto() async {
    await ref.read(profilePhotoProvider.notifier).clear();
    if (mounted) {}
  }

  Future<void> _showPhotoOptions() async {
    final hasPhoto = ref.read(profilePhotoProvider).value != null;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir dans la galerie'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickPhoto(context, ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Prendre une photo'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickPhoto(context, ImageSource.camera);
              },
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Retirer la photo'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _removePhoto();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// Fiche « Mes informations » : photo, nom, e-mail et type de compte.
  Future<void> _showPersonalInfo() async {
    final user = ref.read(authControllerProvider).value?.user;
    final name = (user?.displayName.trim().isNotEmpty ?? false)
        ? user!.displayName.trim()
        : 'Utilisateur MYBUDGET';
    final email = user?.identifier ?? '';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'M';

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final photoPath = ref.read(profilePhotoProvider).value;
          return SafeArea(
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
                            colors: [
                              AppColors.deepGreenLight,
                              AppColors.deepGreen,
                            ],
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: photoPath != null
                            ? ClipOval(
                                child: Image.file(
                                  File(photoPath),
                                  width: 88,
                                  height: 88,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Text(
                                    initial,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              )
                            : Text(
                                initial,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 30,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: _photoBadge(
                          onTap: () async {
                            await _showPhotoOptions();
                            if (sheetContext.mounted) setSheetState(() {});
                          },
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
                      color: Theme.of(
                        sheetContext,
                      ).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        sheetContext,
                      ).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Compte Personnel',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.person_outline),
                          title: const Text('Nom complet'),
                          subtitle: Text(name),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.mail_outline),
                          title: const Text('Adresse e-mail'),
                          subtitle: Text(email),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.verified_outlined,
                            color: Theme.of(sheetContext).colorScheme.primary,
                          ),
                          title: const Text('Type de compte'),
                          subtitle: const Text('Compte Personnel'),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.photo_camera_outlined),
                          title: const Text('Changer la photo'),
                          subtitle: const Text('Galerie ou appareil photo'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            await _showPhotoOptions();
                            if (sheetContext.mounted) setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Ces informations proviennent de ton compte de connexion.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Pastille caméra posée sur l'avatar (galerie / photo).
  Widget _photoBadge({required VoidCallback onTap}) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      shape: CircleBorder(side: BorderSide(color: scheme.outline)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(Icons.photo_camera, size: 14, color: scheme.primary),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final user = ref.watch(authControllerProvider).value?.user;
    final wallet = ref.watch(walletControllerProvider).value;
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
    final alerts = ref.watch(alertsEnabledProvider).value ?? true;
    final photoPath = ref.watch(profilePhotoProvider).value;
    final name = (user?.displayName.trim().isNotEmpty ?? false)
        ? user!.displayName.trim()
        : 'Utilisateur MYBUDGET';
    final email = user?.identifier ?? '';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'M';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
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
            'Gérez vos paramètres personnels',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          _profileCard(
            initial: initial,
            photoPath: photoPath,
            name: name,
            email: email,
          ),
          const SizedBox(height: 20),
          _sectionBar(context, 'Informations personnelles'),
          _card(
            context,
            children: [
              _navTile(
                context,
                icon: Icons.person_rounded,
                title: 'Mes informations',
                subtitle: 'Nom, email, photo de profil',
                onTap: _showPersonalInfo,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _sectionBar(context, 'Sécurité'),
          _card(
            context,
            children: [
              _navTile(
                context,
                icon: Icons.security_rounded,
                title: 'Sécurité du compte',
                subtitle: 'Mot de passe, vérification en 2 étapes',
                onTap: () => context.push('/account/settings'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _sectionBar(context, 'Notifications'),
          _card(
            context,
            children: [
              _navTile(
                context,
                icon: Icons.notifications_rounded,
                title: 'Mes notifications',
                subtitle: 'Gérez vos alertes et préférences',
                onTap: () => context.push('/notification-detection'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _sectionBar(context, 'Apparence'),
          _card(
            context,
            children: [
              _navTile(
                context,
                icon: Icons.palette_rounded,
                title: 'Apparence',
                subtitle: 'Mode sombre, langue, devise',
                onTap: () => _showAppearanceSheet(
                  context,
                  themeMode: themeMode,
                  locale: locale,
                  currency: currency,
                  l10n: l10n,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _sectionBar(context, 'Mes budgets'),
          _card(
            context,
            children: [
              _navTile(
                context,
                icon: Icons.pie_chart_rounded,
                title: 'Mes budgets',
                subtitle: 'Définissez et gérez vos budgets personnels',
                onTap: () => _goTab(2),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _sectionBar(context, 'Historique et données'),
          _card(
            context,
            children: [
              _navTile(
                context,
                icon: Icons.description_rounded,
                title: 'Historique et données',
                subtitle: 'Consultez votre historique et exportez vos rapports',
                onTap: () => _goTab(1),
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
            label: const Text(
              'Se déconnecter',
              style: TextStyle(fontWeight: FontWeight.w700),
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
                  'Apparence',
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.dark_mode_outlined),
                  title: const Text('Mode sombre'),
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
                  title: const Text('Langue'),
                  trailing: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: locale.languageCode,
                      items: [
                        DropdownMenuItem(value: 'fr', child: Text(l10n.french)),
                        DropdownMenuItem(value: 'en', child: Text(l10n.english)),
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
                  trailing: const Icon(Icons.chevron_right),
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

  /// Carte de compte en dégradé : avatar + caméra, nom, e-mail, badge
  /// « Compte Personnel » et chevron vers la fiche d'informations.
  Widget _profileCard({
    required String initial,
    required String? photoPath,
    required String name,
    required String email,
  }) {
    final scheme = Theme.of(context).colorScheme;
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
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    shape: BoxShape.circle,
                  ),
                  child: photoPath != null
                      ? ClipOval(
                          child: Image.file(
                            File(photoPath),
                            width: 60,
                            height: 60,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Text(
                              initial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        )
                      : Text(
                          initial,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: _photoBadge(onTap: _showPhotoOptions),
                ),
              ],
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
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Compte Personnel',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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
        title: const Text('Se déconnecter ?'),
        content: const Text('Tes données resteront enregistrées sur le serveur.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Déconnexion'),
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

  Future<void> _deleteAccount() async {
    final pending = await Outbox.instance.count();
    if (!mounted) return;
    if (pending > 0) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Opérations en attente'),
          content: const Text(
            'Des opérations ne sont pas encore synchronisées. Connectez-vous à internet avant de continuer.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Continuer quand même'),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }
    final results = await Connectivity().checkConnectivity();
    final offline = results.every((r) => r == ConnectivityResult.none);
    if (offline) {
      if (!mounted) return;
      showWarningSnackBar(
        context,
        'Connectez-vous à internet pour supprimer votre compte.',
      );
      return;
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer définitivement ?'),
        content: const Text(
          'TOUTES tes données seront effacées (compte, portefeuille, opérations, budgets, épargne). '
          'Cette action est définitive et ne peut pas être annulée.',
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
            child: const Text('Supprimer définitivement'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await ref.read(authControllerProvider.notifier).deleteAccount();
        if (!mounted) return;
        if (mounted) context.go('/login');
      } catch (e) {
        if (!mounted) return;
        showErrorSnackBar(context, AuthController.messageFrom(e));
      }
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
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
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
