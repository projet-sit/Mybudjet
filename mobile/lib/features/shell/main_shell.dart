import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/shell_provider.dart';
import '../budgets/budgets_screen.dart';
import '../history/history_screen.dart';
import '../home/home_screen.dart';
import '../profile/profile_screen.dart';
import '../transactions/quick_add_sheet.dart';

/// Coquille principale (maquette « MyBudget ») :
/// Accueil • Opérations • [+ Ajout] • Budgets • Profil.
///
/// La barre de navigation est flottante et translucide (façon Instagram) :
/// détachée du bord bas, arrondie, légèrement transparente avec un flou
/// d'arrière-plan pour laisser deviner le contenu qui défile derrière elle.
class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  void _openQuickAdd(BuildContext context, WidgetRef ref) {
    // Ramène d'abord sur l'écran d'accueil avant d'ouvrir le formulaire d'opération.
    if (ref.read(shellTabProvider) != 0) {
      ref.read(shellTabProvider.notifier).set(0);
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const QuickAddSheet(),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(shellTabProvider);
    final screens = const [HomeScreen(), HistoryScreen(), BudgetsScreen(), ProfileScreen()];

    return Scaffold(
      // Le contenu défile sous la barre flottante : c'est ce qui rend
      // la transparence et le flou visibles.
      extendBody: true,
      body: SafeArea(bottom: false, child: IndexedStack(index: index, children: screens)),
      bottomNavigationBar: _FloatingNavBar(
        index: index,
        onSelect: (tab) => ref.read(shellTabProvider.notifier).set(tab),
        onAdd: () => _openQuickAdd(context, ref),
      ),
    );
  }
}

/// Barre de navigation flottante : pilule remontée au-dessus du bord bas,
/// fond translucide flouté (effet verre dépoli) et marges latérales.
class _FloatingNavBar extends StatelessWidget {
  const _FloatingNavBar({
    required this.index,
    required this.onSelect,
    required this.onAdd,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final radius = BorderRadius.circular(32);

    return Padding(
      // Barre bien remontée : marges latérales + espace net au-dessus du bord bas
      // (en plus de la zone système du téléphone).
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + bottomInset),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: (isDark ? Colors.black : AppColors.textDark)
                  .withValues(alpha: isDark ? 0.42 : 0.10),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                // Transparence bien visible façon verre dépoli : le contenu défilant transparaît.
                color: scheme.surface.withValues(alpha: isDark ? 0.48 : 0.56),
                borderRadius: radius,
                border: Border.all(
                  color: Colors.white.withValues(alpha: isDark ? 0.14 : 0.68),
                ),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: SizedBox(
                  height: 64,
                  child: Row(
                    children: [
                      _NavItem(
                        icon: Icons.home_outlined,
                        activeIcon: Icons.home_rounded,
                        label: 'Accueil',
                        selected: index == 0,
                        onTap: () => onSelect(0),
                      ),
                      _NavItem(
                        icon: Icons.receipt_long_outlined,
                        activeIcon: Icons.receipt_long,
                        label: 'Opérations',
                        selected: index == 1,
                        onTap: () => onSelect(1),
                      ),
                      SizedBox(
                        width: 58,
                        child: Center(child: _AddButton(onTap: onAdd)),
                      ),
                      _NavItem(
                        icon: Icons.verified_outlined,
                        activeIcon: Icons.verified,
                        label: 'Budgets',
                        selected: index == 2,
                        onTap: () => onSelect(2),
                      ),
                      _NavItem(
                        icon: Icons.person_outline,
                        activeIcon: Icons.person,
                        label: 'Profil',
                        selected: index == 3,
                        onTap: () => onSelect(3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Ajouter une opération',
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.deepGreenLight, AppColors.deepGreen],
          ),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppColors.deepGreen.withValues(alpha: 0.36),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: const Icon(Icons.add_rounded, color: Colors.white, size: 26),
          ),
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
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;

    return Expanded(
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              decoration: BoxDecoration(
                color: selected
                    ? scheme.primary.withValues(alpha: isDark ? 0.20 : 0.14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Icon(selected ? activeIcon : icon, size: 24, color: color),
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
