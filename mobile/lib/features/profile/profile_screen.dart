import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/utils/password_policy.dart';
import '../../models/user.dart';
import '../../models/wallet.dart';
import '../../providers/app_prefs_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/sync_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/cache_service.dart';
import '../../services/outbox.dart';
import '../../services/transaction_pdf_export_service.dart';
import '../reset/reset_flow.dart';

/// Profil (maquette « MyBudget ») : identité, résumé du portefeuille,
/// raccourcis rapides, préférences, exports PDF/CSV, confidentialité,
/// session et zone sensible.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _exportingPdf = false;
  bool _exportingCsv = false;
  bool _refreshing = false;
  String? _appVersion;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      final build = info.buildNumber.isNotEmpty ? ' (${info.buildNumber})' : '';
      setState(() => _appVersion = 'v${info.version}$build');
    } catch (_) {
      // Silencieux en environnement de test ou si le plugin est indisponible.
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await Future.wait([
        ref.read(walletControllerProvider.notifier).refresh(),
        ref.read(dashboardControllerProvider.notifier).refresh(),
        ref.read(transactionsProvider.notifier).refreshAll(),
      ]);
    } catch (_) {
      // Les bandeaux d'état reflètent déjà le mode hors ligne.
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _exportPdf() async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null || _exportingPdf) return;
    setState(() => _exportingPdf = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await TransactionPdfExportService.export(
        walletId: wallet.id,
        walletName: wallet.name,
        initialAmount: wallet.initialAmount,
        displayName: ref.read(authControllerProvider).value?.user.displayName,
      );
      await CacheService.instance.shareFile(path);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Export PDF impossible. Vérifie ta connexion puis réessaie.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  Future<void> _exportCsv() async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null || _exportingCsv) return;
    setState(() => _exportingCsv = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await CacheService.instance.exportCsv(wallet.id);
      await CacheService.instance.shareFile(path);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(TransactionsController.messageFrom(e))),
      );
    } finally {
      if (mounted) setState(() => _exportingCsv = false);
    }
  }

  Future<void> _resetAll() => showResetAllFlow(context, ref);

  Future<void> _editNameDialog() async {
    final user = ref.read(authControllerProvider).value?.user;
    final ctrl = TextEditingController(text: user?.displayName ?? '');
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modifier le nom'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Nom affiché'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              final v = ctrl.text.trim();
              if (v.length < 2) return;
              Navigator.pop(ctx, v);
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (newName == null || !mounted) return;
    try {
      await ref.read(authControllerProvider.notifier).updateDisplayName(newName);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nom mis à jour')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthController.messageFrom(e))),
      );
    }
  }

  Future<void> _changePasswordDialog() async {
    final currentCtrl = TextEditingController();
    final nextCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final result = await showDialog<({String current, String next})>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Changer le mot de passe'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentCtrl,
                obscureText: true,
                decoration: const InputDecoration(hintText: 'Mot de passe actuel'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nextCtrl,
                obscureText: true,
                decoration: const InputDecoration(hintText: 'Nouveau mot de passe'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                decoration: const InputDecoration(hintText: 'Confirmer le nouveau'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              final cur = currentCtrl.text;
              final nxt = nextCtrl.text;
              if (cur.isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Saisis ton mot de passe actuel.')),
                );
                return;
              }
              final policyError = passwordValidationError(nxt);
              if (policyError != null) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text(policyError)),
                );
                return;
              }
              if (nxt != confirmCtrl.text) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Les nouveaux mots de passe ne correspondent pas.'),
                  ),
                );
                return;
              }
              Navigator.pop(ctx, (current: cur, next: nxt));
            },
            child: const Text('Mettre à jour'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    try {
      await ref.read(authControllerProvider.notifier).changePassword(
            currentPassword: result.current,
            newPassword: result.next,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mot de passe modifié avec succès')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthController.messageFrom(e))),
      );
    }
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
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Déconnexion'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await ref.read(authControllerProvider.notifier).logout();
      } catch (_) {
        // La déconnexion locale prime : on continue vers le login.
        ref.invalidate(authControllerProvider);
      }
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Connectez-vous à internet pour supprimer votre compte.'),
        ),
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
        if (mounted) context.go('/login');
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AuthController.messageFrom(e))),
        );
      }
    }
  }

  void _showCurrencyInfo() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Devise du compte',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Ton portefeuille utilise le Franc CFA (XOF). Tous les montants, statistiques et exports sont affichés dans cette devise.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: scheme.primary.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_rounded, color: scheme.primary, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'FCFA (XOF) — Devise active',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final user = ref.watch(authControllerProvider).value?.user;
    final wallet = ref.watch(walletControllerProvider).value;
    final isDark =
        (ref.watch(themeControllerProvider).value ?? ThemeMode.light) == ThemeMode.dark;
    final alerts = ref.watch(alertsEnabledProvider).value ?? true;
    final sync = ref.watch(syncInfoProvider);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          // Marge basse : barre de navigation flottante + zone système.
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            MediaQuery.paddingOf(context).bottom + 96,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Profil',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                _SyncStatusChip(
                  offline: sync.isOffline,
                  pendingCount: sync.pendingCount,
                  refreshing: _refreshing,
                  onTap: _refresh,
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Carte identité + portefeuille
            _ProfileHeroCard(
              user: user,
              wallet: wallet,
              onWalletTap: wallet == null
                  ? () => context.go('/wallet-setup')
                  : () => context.push('/savings'),
            ),

            if (wallet != null) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  _QuickShortcut(
                    icon: Icons.bar_chart_rounded,
                    label: 'Stats',
                    onTap: () => context.push('/stats'),
                  ),
                  const SizedBox(width: 10),
                  _QuickShortcut(
                    icon: Icons.savings_outlined,
                    label: 'Épargne',
                    onTap: () => context.push('/savings'),
                  ),
                  const SizedBox(width: 10),
                  _QuickShortcut(
                    icon: Icons.archive_outlined,
                    label: 'Périodes',
                    onTap: () => context.push('/periods'),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 20),
            _sectionLabel(context, 'Préférences'),
            const SizedBox(height: 8),
            _SettingsCard(
              children: [
                _SettingsSwitchTile(
                  icon: Icons.dark_mode_outlined,
                  title: 'Mode sombre',
                  subtitle: 'Confort visuel le soir',
                  value: isDark,
                  onChanged: (value) =>
                      ref.read(themeControllerProvider.notifier).setDark(value),
                ),
                _divider(context),
                _SettingsSwitchTile(
                  icon: Icons.notifications_outlined,
                  title: 'Alertes de budget',
                  subtitle: 'Prévenir à 50 %, 80 % et 100 %',
                  value: alerts,
                  onChanged: (value) =>
                      ref.read(alertsEnabledProvider.notifier).setEnabled(value),
                ),
                _divider(context),
                _SettingsActionTile(
                  icon: Icons.payments_outlined,
                  title: 'Devise',
                  subtitle: 'FCFA (XOF)',
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'XOF',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  onTap: _showCurrencyInfo,
                ),
              ],
            ),

            const SizedBox(height: 18),
            _sectionLabel(context, 'Compte'),
            const SizedBox(height: 8),
            _SettingsCard(
              children: [
                _SettingsActionTile(
                  icon: Icons.badge_outlined,
                  title: 'Modifier le nom affiché',
                  subtitle: user?.displayName ?? 'Utilisateur MYBUDGET',
                  onTap: _editNameDialog,
                ),
                _divider(context),
                _SettingsActionTile(
                  icon: Icons.lock_outline_rounded,
                  title: 'Changer le mot de passe',
                  subtitle: 'Mettre à jour ton mot de passe de connexion',
                  onTap: _changePasswordDialog,
                ),
              ],
            ),

            const SizedBox(height: 18),
            _sectionLabel(context, 'Données & exports'),
            const SizedBox(height: 8),
            _SettingsCard(
              children: [
                _SettingsActionTile(
                  icon: Icons.flag_outlined,
                  title: 'Objectifs d’épargne',
                  subtitle: 'Projets et barre de progression',
                  enabled: wallet != null,
                  onTap: wallet == null ? null : () => context.push('/goals'),
                ),
                _divider(context),
                _SettingsActionTile(
                  icon: Icons.repeat_rounded,
                  title: 'Opérations récurrentes',
                  subtitle: 'Loyer, abonnements, revenus fixes',
                  enabled: wallet != null,
                  onTap: wallet == null ? null : () => context.push('/recurring'),
                ),
                _divider(context),
                _SettingsActionTile(
                  icon: Icons.archive_outlined,
                  title: 'Historique des périodes',
                  subtitle: 'Mois archivés, totaux, restauration',
                  onTap: () => context.push('/periods'),
                ),
                _divider(context),
                _SettingsActionTile(
                  icon: Icons.savings_outlined,
                  title: 'Mon épargne',
                  subtitle: wallet == null
                      ? 'Crée d’abord ton budget'
                      : 'Mise de côté : ${formatXof(wallet.savingsAmount)}',
                  enabled: wallet != null,
                  onTap: wallet == null ? null : () => context.push('/savings'),
                ),
                _divider(context),
                _SettingsActionTile(
                  icon: Icons.picture_as_pdf_outlined,
                  title: 'Exporter en PDF',
                  subtitle: 'Relevé complet de tes transactions',
                  enabled: wallet != null && !_exportingPdf,
                  trailing: _exportingPdf
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: wallet == null || _exportingPdf ? null : _exportPdf,
                ),
                _divider(context),
                _SettingsActionTile(
                  icon: Icons.table_chart_outlined,
                  title: 'Exporter en CSV',
                  subtitle: 'Tableur compatible Excel / Sheets',
                  enabled: wallet != null && !_exportingCsv && !sync.isOffline,
                  trailing: _exportingCsv
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: wallet == null || _exportingCsv || sync.isOffline
                      ? null
                      : _exportCsv,
                ),
              ],
            ),

            const SizedBox(height: 18),
            _sectionLabel(context, 'Confidentialité & infos'),
            const SizedBox(height: 8),
            _SettingsCard(
              children: [
                _SettingsActionTile(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Politique de confidentialité',
                  subtitle: 'Protection et usage de tes données',
                  onTap: () => context.push('/privacy-policy'),
                ),
                if (_appVersion != null) ...[
                  _divider(context),
                  _SettingsActionTile(
                    icon: Icons.info_outline_rounded,
                    title: 'Version de l’application',
                    subtitle: 'MYBUDGET $_appVersion',
                    showChevron: false,
                  ),
                ],
              ],
            ),

            const SizedBox(height: 18),
            _sectionLabel(context, 'Session'),
            const SizedBox(height: 8),
            _SettingsCard(
              children: [
                _SettingsActionTile(
                  icon: Icons.logout_rounded,
                  title: 'Se déconnecter',
                  subtitle: 'Tes données restent en sécurité sur le serveur',
                  onTap: _logout,
                ),
              ],
            ),

            const SizedBox(height: 18),
            _sectionLabel(context, 'Zone sensible', isDanger: true),
            const SizedBox(height: 8),
            _SettingsCard(
              borderColor: scheme.error.withValues(alpha: 0.28),
              children: [
                _SettingsActionTile(
                  icon: Icons.restart_alt_rounded,
                  title: 'Réinitialiser tout à 0',
                  subtitle: 'Archive la période en cours et garde l’épargne',
                  isDanger: true,
                  onTap: _resetAll,
                ),
                Divider(height: 1, indent: 64, color: scheme.error.withValues(alpha: 0.14)),
                _SettingsActionTile(
                  icon: Icons.delete_forever_outlined,
                  title: 'Supprimer mes données',
                  subtitle: 'Efface définitivement le compte et l’historique',
                  isDanger: true,
                  onTap: _deleteAccount,
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String label, {bool isDanger = false}) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: isDanger ? scheme.error : scheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _divider(BuildContext context) {
    return Divider(
      height: 1,
      indent: 64,
      color: Theme.of(context).colorScheme.outline,
    );
  }
}

class _SyncStatusChip extends StatelessWidget {
  const _SyncStatusChip({
    required this.offline,
    required this.pendingCount,
    required this.refreshing,
    required this.onTap,
  });

  final bool offline;
  final int pendingCount;
  final bool refreshing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasPending = pendingCount > 0;

    final Color bg;
    final Color fg;
    final IconData icon;
    final String label;

    if (offline) {
      bg = AppColors.warning.withValues(alpha: 0.15);
      fg = const Color(0xFFB45309);
      icon = Icons.wifi_off_rounded;
      label = 'Hors ligne';
    } else if (hasPending) {
      bg = AppColors.warning.withValues(alpha: 0.15);
      fg = const Color(0xFFB45309);
      icon = Icons.cloud_sync_outlined;
      label = '$pendingCount en attente';
    } else {
      bg = scheme.primary.withValues(alpha: 0.1);
      fg = scheme.primary;
      icon = Icons.cloud_done_outlined;
      label = 'Synchronisé';
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: fg.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (refreshing)
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 2, color: fg),
              )
            else
              Icon(icon, size: 13, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileHeroCard extends StatelessWidget {
  const _ProfileHeroCard({
    required this.user,
    required this.wallet,
    required this.onWalletTap,
  });

  final User? user;
  final Wallet? wallet;
  final VoidCallback onWalletTap;

  @override
  Widget build(BuildContext context) {
    final initial = (user?.displayName.trim().isNotEmpty ?? false)
        ? user!.displayName.trim()[0].toUpperCase()
        : 'M';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.deepGreenLight, AppColors.deepGreen, AppColors.deepGreenDark],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.deepGreen.withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 54,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                ),
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.displayName ?? 'Utilisateur MYBUDGET',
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
                      user?.email ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Material(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onWalletTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: wallet == null
                    ? const Row(
                        children: [
                          Icon(Icons.account_balance_wallet_outlined,
                              color: Colors.white, size: 18),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Configurer mon portefeuille',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              color: Colors.white, size: 20),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: _HeroStat(
                              label: 'Reste',
                              value: formatXof(wallet!.available, withCurrency: false),
                            ),
                          ),
                          _heroSeparator(),
                          Expanded(
                            child: _HeroStat(
                              label: 'Épargne',
                              value: formatXof(wallet!.savingsAmount, withCurrency: false),
                            ),
                          ),
                          _heroSeparator(),
                          Expanded(
                            child: _HeroStat(
                              label: 'Solde',
                              value: formatXof(wallet!.balance, withCurrency: false),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroSeparator() {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: Colors.white.withValues(alpha: 0.25),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70, fontSize: 10),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickShortcut extends StatelessWidget {
  const _QuickShortcut({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: scheme.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Column(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 19, color: scheme.primary),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children, this.borderColor});

  final List<Widget> children;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: borderColor ?? scheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon, this.isDanger = false, this.enabled = true});

  final IconData icon;
  final bool isDanger;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = isDanger ? scheme.error : scheme.primary;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, size: 19, color: color),
      ),
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  const _SettingsSwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile.adaptive(
      value: value,
      onChanged: onChanged,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      secondary: _IconBadge(icon: icon),
      title: Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: 11.5,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SettingsActionTile extends StatelessWidget {
  const _SettingsActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
    this.enabled = true,
    this.isDanger = false,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool enabled;
  final bool isDanger;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final titleColor = isDanger ? scheme.error : scheme.onSurface;
    return ListTile(
      enabled: enabled,
      onTap: enabled ? onTap : null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: _IconBadge(icon: icon, isDanger: isDanger, enabled: enabled),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: enabled ? titleColor : titleColor.withValues(alpha: 0.45),
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
      ),
      trailing: trailing ??
          (showChevron && onTap != null
              ? Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: isDanger
                      ? scheme.error.withValues(alpha: 0.65)
                      : scheme.onSurfaceVariant,
                )
              : null),
    );
  }
}
