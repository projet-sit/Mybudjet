import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_feedback.dart';
import '../../core/widgets/animated_number_counter.dart';
import '../../models/dashboard.dart';
import '../../models/transaction.dart';
import '../../models/wallet.dart';
import '../../providers/shell_provider.dart';
import '../../providers/sync_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/period_filter_provider.dart';
import '../../services/cache_service.dart';
import '../../services/transaction_pdf_export_service.dart';
import '../../widgets/period_selector_bar.dart';
import '../../providers/period_summary_provider.dart';
import '../../l10n/ui_copy.dart';
import '../../widgets/transaction_tile.dart';
import '../reset/reset_flow.dart';
import '../transactions/transaction_detail_sheet.dart';

/// Accueil (maquette « MyBudget ») : salutation, solde, revenus/dépenses,
/// budget du mois, actions rapides, épargne, dernières opérations.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  /// Dernier portefeuille connu : une validation transitoire ne fait pas
  /// disparaître la zone « Reste » pendant l'écriture d'une opération.
  Wallet? _lastWallet;

  String _greeting(BuildContext context) {
    final hour = DateTime.now().hour;
    if (hour < 12) return uiCopy(context, 'Bonjour');
    if (hour < 18) return uiCopy(context, 'Bon après-midi');
    return uiCopy(context, 'Bonsoir');
  }

  void _openDetail(BuildContext context, Transaction tx) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TransactionDetailSheet(transaction: tx),
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final wallet = ref.read(walletControllerProvider).value;
    if (wallet == null) return;
    try {
      // Export PDF (comme avant), généré à partir du backend réel (repli : cache local).
      final path = await TransactionPdfExportService.export(
        walletId: wallet.id,
        walletName: wallet.name,
        displayName: ref.read(authControllerProvider).value?.user.displayName,
        languageCode: Localizations.localeOf(context).languageCode,
      );
      await CacheService.instance.shareFile(path);
      if (context.mounted) {}
    } catch (e) {
      if (context.mounted) {
        showErrorSnackBar(
          context,
          uiCopy(context, TransactionsController.messageFrom(e)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final warningText = AppColors.warningText(Theme.of(context).brightness);
    ref.listen(notificationControllerProvider, (previous, next) {
      final previousIds =
          previous?.value?.items.map((item) => item.id).toSet() ??
          const <String>{};
      final newest = next.value?.items
          .where((item) => !previousIds.contains(item.id))
          .firstOrNull;
      if (previous?.value == null || newest == null) {
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${newest.title} · ${newest.message}'),
              action: SnackBarAction(
                label: uiCopy(context, 'Voir'),
                onPressed: () => context.push('/notifications'),
              ),
            ),
          );
      });
    });
    // Une déconnexion réelle retire aussi la copie locale affichée.
    if (ref.watch(authControllerProvider).value == null) {
      _lastWallet = null;
    }
    final walletState = ref.watch(walletControllerProvider);
    if (walletState.value != null) {
      _lastWallet = walletState.value;
    }
    final wallet = walletState.value ?? _lastWallet;
    final mutationEvent = ref.watch(transactionMutationProvider);
    final dashboardState = ref.watch(dashboardControllerProvider);
    final selectedPeriod = ref.watch(periodFilterProvider);
    final periodSummaryState = ref.watch(periodSummaryProvider);
    final sync = ref.watch(syncInfoProvider);
    final notice = ref.watch(syncNoticeProvider);
    final offline = sync.isOffline;
    final pending = sync.isPending;

    // Chargement plein écran uniquement au tout premier chargement (aucune donnée).
    if (wallet == null && walletState.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(walletControllerProvider.notifier).refresh();
        await ref.read(dashboardControllerProvider.notifier).refresh();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          if (notice != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.error.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.sync_problem_rounded,
                    size: 18,
                    color: scheme.error,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${notice.failedCount} opération${notice.failedCount > 1 ? 's' : ''} non synchronisée${notice.failedCount > 1 ? 's' : ''}. ${notice.message}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: scheme.error,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: uiCopy(context, 'Réessayer'),
                    icon: Icon(
                      Icons.refresh_rounded,
                      size: 18,
                      color: scheme.error,
                    ),
                    onPressed: () async {
                      await ref
                          .read(transactionsProvider.notifier)
                          .refreshAll();
                      if (context.mounted &&
                          ref.read(syncNoticeProvider) == null) {}
                    },
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: uiCopy(context, 'Ignorer'),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: scheme.error,
                    ),
                    onPressed: () =>
                        ref.read(syncNoticeProvider.notifier).clear(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (offline || pending) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    offline
                        ? Icons.wifi_off_rounded
                        : Icons.cloud_sync_outlined,
                    size: 18,
                    color: warningText,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      offline
                          ? uiCopy(
                              context,
                              'Hors ligne — dernières données connues',
                            )
                          : uiCopy(
                              context,
                              '${sync.pendingCount} opération${sync.pendingCount > 1 ? 's' : ''} en attente de synchronisation',
                              english:
                                  '${sync.pendingCount} transaction${sync.pendingCount > 1 ? 's' : ''} waiting to sync',
                            ),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: warningText,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.refresh_rounded,
                      size: 18,
                      color: warningText,
                    ),
                    onPressed: () async {
                      await ref
                          .read(transactionsProvider.notifier)
                          .refreshAll();
                      await ref
                          .read(walletControllerProvider.notifier)
                          .refresh();
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          if (wallet != null)
            _HeroCard(
              wallet: wallet,
              dashboard: dashboardState.isLoading ? null : dashboardState.value,
              animationTrigger:
                  mutationEvent?.walletId == wallet.id &&
                      mutationEvent?.newAvailable == wallet.available
                  ? mutationEvent?.sequence
                  : null,
              greeting: _greeting(context),
              onAvatarTap: () {
                HapticFeedback.selectionClick();
                ref.read(shellTabProvider.notifier).set(4);
              },
            )
          else if (walletState.hasError)
            _ErrorCard(
              message: uiCopy(
                context,
                'Pas de connexion — impossible de récupérer tes données. Réessaie quand internet sera disponible.',
                english:
                    'No connection — your data could not be loaded. Try again when you are online.',
              ),
              onRetry: () =>
                  ref.read(walletControllerProvider.notifier).refresh(),
            )
          else
            _NoWalletCard(onCreate: () => context.go('/wallet-setup')),

          if (wallet != null) ...[
            const SizedBox(height: 14),
            PeriodSelectorBar(
              onPeriodChanged: () => ref.invalidate(periodSummaryProvider),
            ),
            const SizedBox(height: 12),
            _PeriodBudgetSection(
              state: periodSummaryState,
              periodLabel: selectedPeriod.labelFor(
                Localizations.localeOf(context).languageCode,
              ),
              onRetry: () => ref.invalidate(periodSummaryProvider),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                _QuickAction(
                  icon: Icons.bar_chart_rounded,
                  label: uiCopy(context, 'Stats'),
                  onTap: () => ref.read(shellTabProvider.notifier).set(3),
                ),
                _QuickAction(
                  icon: Icons.ios_share_rounded,
                  label: uiCopy(context, 'Export'),
                  onTap: sync.isOffline ? null : () => _export(context, ref),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _SavingsCard(wallet: wallet, onTap: () => context.push('/savings')),
            const SizedBox(height: 18),
            Row(
              children: [
                Text(
                  uiCopy(context, 'Dernières opérations'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    ref.read(shellTabProvider.notifier).set(1);
                  },
                  child: Text(uiCopy(context, 'Tout voir')),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: scheme.outline),
              ),
              child: dashboardState.when(
                skipLoadingOnReload: false,
                skipLoadingOnRefresh: true,
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    uiCopy(context, TransactionsController.messageFrom(error)),
                    style: TextStyle(color: scheme.error, fontSize: 12),
                  ),
                ),
                data: (dashboard) {
                  final items = dashboard?.latestTransactions ?? const [];
                  if (items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Column(
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 36,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            uiCopy(
                              context,
                              'Aucune transaction pour cette période',
                              english: 'No transactions for this period',
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0)
                          Divider(height: 1, indent: 66, color: scheme.outline),
                        TransactionTile(
                          transaction: items[i],
                          onTap: () => _openDetail(context, items[i]),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResteCounter extends StatefulWidget {
  const _ResteCounter({
    super.key,
    required this.value,
    required this.animationTrigger,
  });

  final int value;
  final Object? animationTrigger;

  @override
  State<_ResteCounter> createState() => _ResteCounterState();
}

class _ResteCounterState extends State<_ResteCounter> {
  @override
  Widget build(BuildContext context) => AnimatedNumberCounter(
    value: widget.value,
    animationTrigger: widget.animationTrigger,
    holdUntriggeredChanges: true,
    formatValue: formatMoneyCurrent,
    style: const TextStyle(
      color: Colors.white,
      fontSize: 30,
      fontWeight: FontWeight.w900,
      letterSpacing: -0.5,
    ),
  );
}

class _HeroCard extends ConsumerWidget {
  const _HeroCard({
    required this.wallet,
    required this.dashboard,
    required this.animationTrigger,
    required this.greeting,
    required this.onAvatarTap,
  });

  final Wallet wallet;
  final DashboardData? dashboard;
  final Object? animationTrigger;
  final String greeting;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initial = wallet.name.trim().isEmpty
        ? 'M'
        : wallet.name.trim()[0].toUpperCase();
    final available = (wallet.balance - wallet.savingsAmount).clamp(
      0,
      wallet.balance,
    );
    final unreadCount =
        ref.watch(notificationControllerProvider).value?.unreadCount ?? 0;

    return Container(
      key: const ValueKey('hero-card'),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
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
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: AppColors.deepGreen.withValues(alpha: 0.25),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      greeting,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      wallet.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: uiCopy(context, 'Notifications'),
                onPressed: () => context.push('/notifications'),
                icon: Badge(
                  isLabelVisible: unreadCount > 0,
                  label: Text(unreadCount > 99 ? '99+' : '$unreadCount'),
                  child: const Icon(
                    Icons.notifications_none_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onAvatarTap,
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    initial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      uiCopy(context, 'Reste'),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 2),
                    // La zone du montant garde toujours la même hauteur.
                    SizedBox(
                      height: 36,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _ResteCounter(
                          key: ValueKey(wallet.id),
                          value: available,
                          animationTrigger: animationTrigger,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (dashboard != null) ...[
                const SizedBox(width: 12),
                _HeroPercentRing(
                  percent: dashboard!.percentUsed.clamp(0, 999),
                  hasActivity:
                      dashboard!.totalExpenses > 0 ||
                      dashboard!.totalIncomes > 0,
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Pill(
                  icon: Icons.arrow_downward_rounded,
                  label: uiCopy(context, 'Revenus'),
                  amount: dashboard?.totalIncomes ?? 0,
                  iconColor: const Color(0xFF34D399),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Pill(
                  icon: Icons.arrow_upward_rounded,
                  label: uiCopy(context, 'Dépenses'),
                  amount: dashboard?.totalExpenses ?? 0,
                  iconColor: const Color(0xFFFDA4AF),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroPercentRing extends StatelessWidget {
  const _HeroPercentRing({
    required this.percent,
    required this.hasActivity,
  });

  final int percent;
  final bool hasActivity;

  @override
  Widget build(BuildContext context) {
    final progress = (percent / 100).clamp(0.0, 1.0);
    final ringColor = percent >= 100
        ? const Color(0xFFFDA4AF)
        : percent >= 80
        ? const Color(0xFFFCD34D)
        : const Color(0xFF6EE7B7);
    return Semantics(
      label: hasActivity
          ? uiCopy(context, '$percent % utilisé', english: '$percent% used')
          : uiCopy(context, '0 % utilisé', english: '0% used'),
      child: SizedBox(
        width: 58,
        height: 58,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 58,
              height: 58,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: progress),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => CircularProgressIndicator(
                  value: value,
                  strokeWidth: 6,
                  strokeCap: StrokeCap.round,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  valueColor: AlwaysStoppedAnimation<Color>(ringColor),
                ),
              ),
            ),
            Text(
              '${percent.clamp(0, 999)}%',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.label,
    required this.amount,
    required this.iconColor,
  });

  final IconData icon;
  final String label;
  final int amount;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 14, color: iconColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.white70, fontSize: 9.5),
                ),
                Text(
                  formatMoneyCurrent(amount, withCurrency: false),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PeriodBudgetSection extends StatelessWidget {
  const _PeriodBudgetSection({
    required this.state,
    required this.periodLabel,
    required this.onRetry,
  });

  final AsyncValue<PeriodSummaryData?> state;
  final String periodLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => state.when(
    skipLoadingOnReload: false,
    skipLoadingOnRefresh: true,
    loading: () => const Padding(
      padding: EdgeInsets.symmetric(vertical: 18),
      child: Center(child: LinearProgressIndicator()),
    ),
    error: (_, _) => Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              uiCopy(context, 'Budget indisponible pour cette période.'),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text(uiCopy(context, 'Réessayer')),
          ),
        ],
      ),
    ),
    data: (summary) => summary == null
        ? const SizedBox.shrink()
        : _BudgetCard(
            key: ValueKey('${summary.dateFrom}_${summary.dateTo}'),
            summary: summary,
            periodLabel: periodLabel,
          ),
  );
}

class _BudgetCard extends ConsumerWidget {
  const _BudgetCard({
    super.key,
    required this.summary,
    required this.periodLabel,
  });

  final PeriodSummaryData summary;
  final String periodLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final totalBudget = summary.totalBudget;
    final spent = summary.budgetSpent;
    final percent = summary.budgetPercent.clamp(0, 100);
    final remaining = summary.budgetRemaining;
    final progress = totalBudget > 0
        ? (spent / totalBudget).clamp(0.0, 1.0)
        : 0.0;
    final color = percent >= 90 ? scheme.error : scheme.primary;
    final title = switch (summary.periodType) {
      'weekly' => uiCopy(context, 'Budget de la semaine'),
      'custom' => uiCopy(context, 'Budget de la période'),
      _ => uiCopy(context, 'Budget du mois'),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            height: 72,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 72,
                  height: 72,
                  child: CircularProgressIndicator(
                    key: const ValueKey('budget-period-ring'),
                    value: percent / 100,
                    strokeWidth: 8,
                    strokeCap: StrokeCap.round,
                    backgroundColor: scheme.outline,
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
                Text(
                  '$percent%',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: uiCopy(context, 'Options'),
                      iconSize: 20,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 32,
                      ),
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        color: scheme.onSurfaceVariant,
                        size: 20,
                      ),
                      onSelected: (value) async {
                        if (value == 'reset') {
                          await showResetAllFlow(context, ref);
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'reset',
                          child: Text(uiCopy(context, 'Supprimer tout')),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${uiCopy(context, 'Période')} : $periodLabel',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  totalBudget == 0
                      ? uiCopy(
                          context,
                          'Vous n’avez pas encore défini votre budget pour ce mois. Commencez par organiser vos finances selon vos besoins.',
                          english:
                              'You have not set a budget for this month yet. Start organizing your finances around your needs.',
                        )
                      : uiCopy(
                          context,
                          '${formatMoneyCurrent(spent)} dépensés sur ${formatMoneyCurrent(totalBudget)}',
                          english:
                              '${formatMoneyCurrent(spent)} spent out of ${formatMoneyCurrent(totalBudget)}',
                        ),
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                if (totalBudget > 0)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 7,
                      backgroundColor: scheme.outline,
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  ),
                const SizedBox(height: 8),
                if (totalBudget == 0)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          ref.read(shellTabProvider.notifier).set(2),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(uiCopy(context, 'Créer mon budget')),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(48, 40),
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${uiCopy(context, 'Encore')} ${formatMoneyCurrent(remaining)}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, size: 22, color: scheme.primary),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavingsCard extends StatelessWidget {
  const _SavingsCard({required this.wallet, required this.onTap});

  final Wallet wallet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.primary.withValues(alpha: 0.14),
              scheme.primary.withValues(alpha: 0.05),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.primary.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.savings_outlined,
                color: scheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    uiCopy(context, 'Mon épargne'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatMoneyCurrent(wallet.savingsAmount),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${uiCopy(context, 'Reste à dépenser')} : ${formatMoneyCurrent(wallet.available)}',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: onRetry,
            child: Text(uiCopy(context, 'Réessayer')),
          ),
        ],
      ),
    );
  }
}

class _NoWalletCard extends StatelessWidget {
  const _NoWalletCard({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        children: [
          Icon(Icons.wallet_outlined, size: 56, color: scheme.primary),
          const SizedBox(height: 12),
          Text(
            uiCopy(context, 'Commençons par ton budget'),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            uiCopy(
              context,
              "Combien d'argent as-tu actuellement à disposition ?",
            ),
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: onCreate,
            child: Text(uiCopy(context, 'Créer mon portefeuille')),
          ),
        ],
      ),
    );
  }
}
