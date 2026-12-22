import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_localizations.dart';
import '../l10n/ui_copy.dart';
import '../providers/period_filter_provider.dart';

class PeriodSelectorBar extends ConsumerWidget {
  const PeriodSelectorBar({super.key, this.onPeriodChanged});

  final VoidCallback? onPeriodChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(periodFilterProvider);
    final notifier = ref.read(periodFilterProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context);
    final l10n = AppLocalizations.of(context) ?? lookupAppLocalizations(locale);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _modeChip(
                context,
                label: l10n.week,
                selected: period.mode == PeriodMode.weekly,
                onTap: () {
                  notifier.setMode(PeriodMode.weekly);
                  onPeriodChanged?.call();
                },
              ),
              const SizedBox(width: 6),
              _modeChip(
                context,
                label: l10n.month,
                selected: period.mode == PeriodMode.monthly,
                onTap: () {
                  notifier.setMode(PeriodMode.monthly);
                  onPeriodChanged?.call();
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              IconButton.filledTonal(
                onPressed: () {
                  notifier.previousPeriod();
                  onPeriodChanged?.call();
                },
                icon: const Icon(Icons.chevron_left_rounded),
                visualDensity: VisualDensity.compact,
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: period.mode == PeriodMode.monthly
                      ? () => _pickMonth(context, period, notifier)
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        Text(
                          period.labelFor(locale.languageCode),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                          ),
                        ),
                        if (!period.isCurrentPeriod)
                          GestureDetector(
                            onTap: () {
                              notifier.goToToday();
                              onPeriodChanged?.call();
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                period.mode == PeriodMode.monthly
                                    ? l10n.returnToMonth
                                    : l10n.returnToToday,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.primary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: uiCopy(context, 'Période suivante', english: 'Next period'),
                onPressed: () {
                  notifier.nextPeriod();
                  onPeriodChanged?.call();
                },
                icon: const Icon(Icons.chevron_right_rounded),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _modeChip(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary
                : scheme.primaryContainer.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? scheme.onPrimary : scheme.primary,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickMonth(
    BuildContext context,
    PeriodFilterState period,
    PeriodFilterNotifier notifier,
  ) async {
    final locale = Localizations.localeOf(context);
    final isEnglish = locale.languageCode == 'en';
    const frMonths = [
      'Janv.',
      'Févr.',
      'Mars',
      'Avr.',
      'Mai',
      'Juin',
      'Juil.',
      'Août',
      'Sept.',
      'Oct.',
      'Nov.',
      'Déc.',
    ];
    const enMonths = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final labels = isEnglish ? enMonths : frMonths;
    final now = DateTime.now();

    final selected = await showModalBottomSheet<({int year, int month})>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        var displayYear = period.anchorDate.year;
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final scheme = Theme.of(sheetContext).colorScheme;
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      IconButton.filledTonal(
                        onPressed: () => setSheetState(() => displayYear--),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Text(
                          '$displayYear',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      IconButton.filledTonal(
                        onPressed: () => setSheetState(() => displayYear++),
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 2.2,
                        ),
                    itemCount: 12,
                    itemBuilder: (_, index) {
                      final month = index + 1;
                      final isSelected =
                          displayYear == period.anchorDate.year &&
                          month == period.anchorDate.month;
                      final isCurrent =
                          displayYear == now.year && month == now.month;
                      return Material(
                        color: isSelected
                            ? scheme.primary
                            : isCurrent
                            ? scheme.primary.withValues(alpha: 0.12)
                            : scheme.surfaceContainerHighest.withValues(
                                alpha: 0.5,
                              ),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.pop(sheetContext, (
                            year: displayYear,
                            month: month,
                          )),
                          child: Center(
                            child: Text(
                              labels[index],
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isSelected || isCurrent
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: isSelected
                                    ? scheme.onPrimary
                                    : isCurrent
                                    ? scheme.primary
                                    : scheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(sheetContext, (
                        year: now.year,
                        month: now.month,
                      )),
                      icon: const Icon(Icons.today_rounded, size: 18),
                      label: Text(
                        uiCopy(
                          sheetContext,
                          'Revenir au mois actuel',
                          english: 'Return to current month',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    if (selected != null) {
      notifier.selectMonth(selected.year, selected.month);
      onPeriodChanged?.call();
    }
  }
}
