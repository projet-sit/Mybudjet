import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/period_filter_provider.dart';

class PeriodSelectorBar extends ConsumerWidget {
  const PeriodSelectorBar({super.key, this.onPeriodChanged});

  final VoidCallback? onPeriodChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(periodFilterProvider);
    final notifier = ref.read(periodFilterProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final canGoForward = period.endDate.isBefore(todayDate);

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
                label: 'Semaine',
                selected: period.mode == PeriodMode.weekly,
                onTap: () {
                  notifier.setMode(PeriodMode.weekly);
                  onPeriodChanged?.call();
                },
              ),
              const SizedBox(width: 6),
              _modeChip(
                context,
                label: 'Mois',
                selected: period.mode == PeriodMode.monthly,
                onTap: () {
                  notifier.setMode(PeriodMode.monthly);
                  onPeriodChanged?.call();
                },
              ),
              const SizedBox(width: 6),
              _modeChip(
                context,
                label: 'Personnalisé',
                selected: period.mode == PeriodMode.custom,
                onTap: () async {
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                    initialDateRange: DateTimeRange(
                      start: period.startDate,
                      end: period.endDate,
                    ),
                    locale: const Locale('fr'),
                  );
                  if (picked != null) {
                    notifier.setCustomRange(picked.start, picked.end);
                    onPeriodChanged?.call();
                  } else if (period.mode != PeriodMode.custom) {
                    notifier.setMode(PeriodMode.custom);
                    onPeriodChanged?.call();
                  }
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
                          period.label,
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
                                    ? 'Revenir à ce mois'
                                    : 'Revenir à aujourd’hui',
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
                onPressed: canGoForward
                    ? () {
                        notifier.nextPeriod();
                        onPeriodChanged?.call();
                      }
                    : null,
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
    final picked = await showDatePicker(
      context: context,
      initialDate: period.anchorDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('fr'),
    );
    if (picked != null) {
      notifier.selectMonth(picked.year, picked.month);
      onPeriodChanged?.call();
    }
  }
}
