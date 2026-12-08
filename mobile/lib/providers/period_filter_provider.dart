import 'package:flutter_riverpod/flutter_riverpod.dart';

enum PeriodMode { weekly, monthly, custom }

class PeriodFilterState {
  const PeriodFilterState({
    required this.mode,
    required this.anchorDate,
    required this.customStart,
    required this.customEnd,
  });

  final PeriodMode mode;
  final DateTime anchorDate;
  final DateTime customStart;
  final DateTime customEnd;

  DateTime get startDate {
    switch (mode) {
      case PeriodMode.monthly:
        return DateTime(anchorDate.year, anchorDate.month, 1);
      case PeriodMode.weekly:
        final diff = anchorDate.weekday - DateTime.monday;
        final d = anchorDate.subtract(Duration(days: diff));
        return DateTime(d.year, d.month, d.day);
      case PeriodMode.custom:
        return DateTime(customStart.year, customStart.month, customStart.day);
    }
  }

  DateTime get endDate {
    switch (mode) {
      case PeriodMode.monthly:
        return DateTime(anchorDate.year, anchorDate.month + 1, 0);
      case PeriodMode.weekly:
        final s = startDate;
        return DateTime(s.year, s.month, s.day + 6);
      case PeriodMode.custom:
        return DateTime(customEnd.year, customEnd.month, customEnd.day);
    }
  }

  String get startIso => _iso(startDate);
  String get endIso => _iso(endDate);

  String get periodTypeApi => switch (mode) {
        PeriodMode.weekly => 'weekly',
        PeriodMode.monthly => 'monthly',
        PeriodMode.custom => 'custom',
      };

  bool get isCurrentPeriod {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return !today.isBefore(startDate) && !today.isAfter(endDate);
  }

  String get label {
    const months = [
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
    const shortMonths = [
      'janv.',
      'févr.',
      'mars',
      'avr.',
      'mai',
      'juin',
      'juil.',
      'août',
      'sept.',
      'oct.',
      'nov.',
      'déc.',
    ];

    switch (mode) {
      case PeriodMode.monthly:
        return '${months[anchorDate.month - 1]} ${anchorDate.year}';
      case PeriodMode.weekly:
      case PeriodMode.custom:
        final s = startDate;
        final e = endDate;
        if (s.year == e.year && s.month == e.month) {
          return '${s.day} au ${e.day} ${shortMonths[e.month - 1]} ${e.year}';
        }
        if (s.year == e.year) {
          return '${s.day} ${shortMonths[s.month - 1]} – ${e.day} ${shortMonths[e.month - 1]} ${e.year}';
        }
        return '${s.day} ${shortMonths[s.month - 1]} ${s.year} – ${e.day} ${shortMonths[e.month - 1]} ${e.year}';
    }
  }

  PeriodFilterState copyWith({
    PeriodMode? mode,
    DateTime? anchorDate,
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    return PeriodFilterState(
      mode: mode ?? this.mode,
      anchorDate: anchorDate ?? this.anchorDate,
      customStart: customStart ?? this.customStart,
      customEnd: customEnd ?? this.customEnd,
    );
  }

  static String _iso(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }
}

class PeriodFilterNotifier extends Notifier<PeriodFilterState> {
  @override
  PeriodFilterState build() {
    final now = DateTime.now();
    return PeriodFilterState(
      mode: PeriodMode.monthly,
      anchorDate: DateTime(now.year, now.month, now.day),
      customStart: DateTime(now.year, now.month, 1),
      customEnd: DateTime(now.year, now.month + 1, 0),
    );
  }

  void setMode(PeriodMode mode) {
    state = state.copyWith(mode: mode);
  }

  void previousPeriod() {
    switch (state.mode) {
      case PeriodMode.monthly:
        state = state.copyWith(
          anchorDate: DateTime(state.anchorDate.year, state.anchorDate.month - 1, 1),
        );
      case PeriodMode.weekly:
        state = state.copyWith(
          anchorDate: state.anchorDate.subtract(const Duration(days: 7)),
        );
      case PeriodMode.custom:
        final span = state.endDate.difference(state.startDate).inDays + 1;
        state = state.copyWith(
          customStart: state.startDate.subtract(Duration(days: span)),
          customEnd: state.endDate.subtract(Duration(days: span)),
        );
    }
  }

  void nextPeriod() {
    switch (state.mode) {
      case PeriodMode.monthly:
        state = state.copyWith(
          anchorDate: DateTime(state.anchorDate.year, state.anchorDate.month + 1, 1),
        );
      case PeriodMode.weekly:
        state = state.copyWith(
          anchorDate: state.anchorDate.add(const Duration(days: 7)),
        );
      case PeriodMode.custom:
        final span = state.endDate.difference(state.startDate).inDays + 1;
        state = state.copyWith(
          customStart: state.startDate.add(Duration(days: span)),
          customEnd: state.endDate.add(Duration(days: span)),
        );
    }
  }

  void goToToday() {
    final now = DateTime.now();
    state = state.copyWith(
      anchorDate: DateTime(now.year, now.month, now.day),
      customStart: DateTime(now.year, now.month, 1),
      customEnd: DateTime(now.year, now.month + 1, 0),
    );
  }

  void selectMonth(int year, int month) {
    state = state.copyWith(
      mode: PeriodMode.monthly,
      anchorDate: DateTime(year, month, 1),
    );
  }

  void setCustomRange(DateTime start, DateTime end) {
    final s = start.isBefore(end) ? start : end;
    final e = start.isBefore(end) ? end : start;
    state = state.copyWith(
      mode: PeriodMode.custom,
      customStart: s,
      customEnd: e,
    );
  }
}

final periodFilterProvider =
    NotifierProvider<PeriodFilterNotifier, PeriodFilterState>(
  PeriodFilterNotifier.new,
);
