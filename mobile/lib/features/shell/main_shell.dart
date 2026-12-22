import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_feedback.dart';
import '../../providers/auth_provider.dart';
import '../../providers/shell_provider.dart';
import '../../l10n/app_localizations.dart';
import '../budgets/budgets_screen.dart';
import '../history/history_screen.dart';
import '../home/home_screen.dart';
import '../profile/profile_screen.dart';
import '../stats/stats_screen.dart';
import '../transactions/quick_add_sheet.dart';
import '../../l10n/ui_copy.dart';

/// Coquille principale (5 destinations) :
/// Accueil · Transactions · Budgets · Statistiques · Profil.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    // Une confirmation de bienvenue (connexion / création de compte) est
    // affichée une seule fois, à l'arrivée sur l'accueil.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _showAuthSuccessIfPending(),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _showAuthSuccessIfPending() async {
    final notice = ref.read(authNoticeProvider);
    if (notice == null || !mounted) return;
    ref.read(authNoticeProvider.notifier).set(null);
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('fr'));
    showSuccessSnackBar(
      context,
      notice == AuthNotice.register ? l10n.accountCreated : l10n.loginSuccess,
    );
  }

  void _openQuickAdd(BuildContext context) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const QuickAddSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(shellTabProvider);
    ref.listen<int>(shellTabProvider, (_, next) {
      if (!_pageController.hasClients) return;
      final page = _pageController.page?.round();
      if (page == next) return;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
    final scheme = Theme.of(context).colorScheme;
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(
          Localizations.maybeLocaleOf(context) ?? const Locale('fr'),
        );
    final screens = const [
      _KeepAlivePage(child: HomeScreen()),
      _KeepAlivePage(child: HistoryScreen()),
      _KeepAlivePage(child: BudgetsScreen()),
      _KeepAlivePage(child: StatsScreen(embedded: true)),
      _KeepAlivePage(child: ProfileScreen()),
    ];

    void selectTab(int next) {
      if (next == index) return;
      HapticFeedback.selectionClick();
      ref.read(shellTabProvider.notifier).set(next);
    }

    final showQuickAdd = index <= 2;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final userName =
        ref.watch(authControllerProvider).value?.user.displayName.trim() ?? '';
    final profileInitial = userName.isNotEmpty
        ? userName[0].toUpperCase()
        : null;

    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: PageView(
          controller: _pageController,
          physics: const NeverScrollableScrollPhysics(),
          onPageChanged: (page) {
            if (page != ref.read(shellTabProvider)) {
              ref.read(shellTabProvider.notifier).set(page);
            }
          },
          children: screens,
        ),
      ),
      floatingActionButton: showQuickAdd
          ? Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _AddButton(onTap: () => _openQuickAdd(context)),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(36),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              height: 62,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF14171A).withValues(alpha: 0.72)
                    : scheme.surface.withValues(alpha: 0.80),
                borderRadius: BorderRadius.circular(36),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.14)
                      : Colors.black.withValues(alpha: 0.08),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  _NavItem(
                    icon: Icons.home_outlined,
                    activeIcon: Icons.home_rounded,
                    label: l10n.homeTab,
                    selected: index == 0,
                    onTap: () => selectTab(0),
                  ),
                  _NavItem(
                    icon: Icons.receipt_long_outlined,
                    activeIcon: Icons.receipt_long_rounded,
                    label: l10n.transactionsTab,
                    selected: index == 1,
                    onTap: () => selectTab(1),
                  ),
                  _NavItem(
                    icon: Icons.account_balance_wallet_outlined,
                    activeIcon: Icons.account_balance_wallet_rounded,
                    label: l10n.budgetsTab,
                    selected: index == 2,
                    onTap: () => selectTab(2),
                  ),
                  _NavItem(
                    icon: Icons.bar_chart_outlined,
                    activeIcon: Icons.bar_chart_rounded,
                    label: uiCopy(context, 'Stats', english: 'Stats'),
                    selected: index == 3,
                    onTap: () => selectTab(3),
                  ),
                  _NavItem(
                    icon: Icons.person_outline_rounded,
                    activeIcon: Icons.person_rounded,
                    label: l10n.profile,
                    selected: index == 4,
                    avatarInitial: profileInitial,
                    onTap: () => selectTab(4),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.child});

  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin<_KeepAlivePage> {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.deepGreenLight, AppColors.deepGreen],
        ),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppColors.deepGreen.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.avatarInitial,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? avatarInitial;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activePillColor = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : scheme.primary.withValues(alpha: 0.14);
    final activeIconColor = isDark ? Colors.white : scheme.primary;
    final inactiveIconColor = isDark
        ? Colors.white.withValues(alpha: 0.78)
        : scheme.onSurfaceVariant;

    final Widget iconWidget;
    if (avatarInitial != null) {
      iconWidget = Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected
              ? scheme.primary
              : (isDark
                    ? Colors.white.withValues(alpha: 0.2)
                    : scheme.primary.withValues(alpha: 0.12)),
          border: Border.all(
            color: selected
                ? (isDark ? Colors.white : scheme.primary)
                : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Text(
          avatarInitial!,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: selected
                ? Colors.white
                : (isDark ? Colors.white : scheme.primary),
          ),
        ),
      );
    } else {
      iconWidget = AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeOutCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.88, end: 1).animate(animation),
            child: child,
          ),
        ),
        child: Icon(
          selected ? activeIcon : icon,
          key: ValueKey(selected),
          size: 27,
          color: selected ? activeIconColor : inactiveIconColor,
        ),
      );
    }

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Tooltip(
          message: label,
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              height: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? activePillColor : Colors.transparent,
                borderRadius: BorderRadius.circular(28),
              ),
              child: iconWidget,
            ),
          ),
        ),
      ),
    );
  }
}
