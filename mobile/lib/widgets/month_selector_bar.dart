import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/transaction_provider.dart';

const frenchMonthNames = [
  'Janvier',
  'Février',
  'Mars',
  'Avril',
  'Mai',
  'Juin',
  'Juillet',
  'Août',
  'Septembre',
  'Octobre',
  'Novembre',
  'Décembre',
];

String formatMonthKeyLabel(String monthKey) {
  final parts = monthKey.split('-');
  if (parts.length != 2) return monthKey;
  final year = int.tryParse(parts[0]) ?? DateTime.now().year;
  final month = int.tryParse(parts[1]) ?? DateTime.now().month;
  if (month < 1 || month > 12) return monthKey;
  return '${frenchMonthNames[month - 1]} $year';
}

/// Barre partagée de sélection de mois (`‹ Décembre 2026 ›` + retour `Ce mois`).
class MonthSelectorBar extends ConsumerWidget {
  const MonthSelectorBar({super.key, this.onChanged});

  final ValueChanged<String>? onChanged;

  Future<void> _pickMonth(BuildContext context, WidgetRef ref, String currentSelected) async {
    final now = DateTime.now();
    final months = [
      for (var offset = -12; offset <= 11; offset++)
        currentMonthKey(DateTime(now.year, now.month + offset, 1)),
    ];

    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        final currentKey = currentMonthKey(now);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Text(
                  'Choisir un mois',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: months.length,
                  itemBuilder: (context, i) {
                    final key = months[i];
                    final selected = key == currentSelected;
                    final isCurrent = key == currentKey;
                    return ListTile(
                      leading: Icon(
                        selected ? Icons.check_circle_rounded : Icons.calendar_month_outlined,
                        color: selected ? scheme.primary : scheme.onSurfaceVariant,
                      ),
                      title: Text(
                        formatMonthKeyLabel(key),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                          color: selected ? scheme.primary : scheme.onSurface,
                        ),
                      ),
                      trailing: isCurrent
                          ? Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: scheme.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Ce mois',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.primary,
                                ),
                              ),
                            )
                          : null,
                      onTap: () => Navigator.pop(sheetContext, key),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );

    if (picked != null && picked != currentSelected) {
      ref.read(selectedBudgetMonthProvider.notifier).setMonth(picked);
      onChanged?.call(picked);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final selectedMonth = ref.watch(selectedBudgetMonthProvider);
    final isCurrentMonth = selectedMonth == currentMonthKey();
    final monthLabel = formatMonthKeyLabel(selectedMonth);

    return Row(
      children: [
        Expanded(
          child: Container(
            height: 44,
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: scheme.outline),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mois précédent',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    ref.read(selectedBudgetMonthProvider.notifier).shift(-1);
                    onChanged?.call(ref.read(selectedBudgetMonthProvider));
                  },
                  icon: Icon(Icons.chevron_left_rounded, color: scheme.onSurface),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => _pickMonth(context, ref, selectedMonth),
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_month_outlined,
                            size: 16,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              monthLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Mois suivant',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    ref.read(selectedBudgetMonthProvider.notifier).shift(1);
                    onChanged?.call(ref.read(selectedBudgetMonthProvider));
                  },
                  icon: Icon(Icons.chevron_right_rounded, color: scheme.onSurface),
                ),
              ],
            ),
          ),
        ),
        if (!isCurrentMonth) ...[
          const SizedBox(width: 8),
          ActionChip(
            label: const Text('Ce mois'),
            onPressed: () {
              ref.read(selectedBudgetMonthProvider.notifier).resetToCurrent();
              onChanged?.call(ref.read(selectedBudgetMonthProvider));
            },
          ),
        ],
      ],
    );
  }
}
