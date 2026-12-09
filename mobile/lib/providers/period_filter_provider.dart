import 'package:flutter_riverpod/flutter_riverpod.dart';

enum PeriodMode { weekly, monthly }

class PeriodFilterState {
  const PeriodFilterState({required this.mode, required this.anchorDate});

  final PeriodMode mode;
  final DateTime anchorDate;

  DateTime get startDate {
    switch (mode) {
      case PeriodMode.monthly:
        return DateTime(anchorDate.year, anchorDate.month, 1);
      case PeriodMode.weekly:
        final diff = anchorDate.weekday - DateTime.monday;
        final d = anchorDate.subtract(Duration(days: diff));
        return DateTime(d.year, d.month, d.day);
    }
  }

  DateTime get endDate {
    switch (mode) {
      case PeriodMode.monthly:
        return DateTime(anchorDate.year, anchorDate.month + 1, 0);
      case PeriodMode.weekly:
        final s = startDate;
        return DateTime(s.year, s.month, s.day + 6);
    }
  }

  String get startIso => _iso(startDate);
  String get endIso => _iso(endDate);

  String get periodTypeApi => switch (mode) {
    PeriodMode.weekly => 'weekly',
    PeriodMode.monthly => 'monthly',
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

  String labelFor(String languageCode) {
    final isEnglish = languageCode == 'en';
    const frenchMonths = [
      'janvier',
      'février',
      'mars',
      'avril',
      'mai',
      'juin',
      'juillet',
      'août',
      'septembre',
      'octobre',
      'novembre',
      'décembre',
    ];
    const englishMonths = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    const frenchShortMonths = [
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
    const englishShortMonths = [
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
    final months = isEnglish ? englishMonths : frenchMonths;
    final shortMonths = isEnglish ? englishShortMonths : frenchShortMonths;
    if (mode == PeriodMode.monthly) {
      final name = months[anchorDate.month - 1];
      return '${isEnglish ? name : '${name[0].toUpperCase()}${name.substring(1)}'} ${anchorDate.year}';
    }
    final start = startDate;
    final end = endDate;
    final first = '${start.day} ${shortMonths[start.month - 1]}';
    final last = '${end.day} ${shortMonths[end.month - 1]}';
    return '$first – $last ${end.year}';
  }

  PeriodFilterState copyWith({PeriodMode? mode, DateTime? anchorDate}) {
    return PeriodFilterState(
      mode: mode ?? this.mode,
      anchorDate: anchorDate ?? this.anchorDate,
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
    );
  }

  void setMode(PeriodMode mode) {
    state = state.copyWith(mode: mode);
  }

  void previousPeriod() {
    switch (state.mode) {
      case PeriodMode.monthly:
        state = state.copyWith(
          anchorDate: DateTime(
            state.anchorDate.year,
            state.anchorDate.month - 1,
            1,
          ),
        );
      case PeriodMode.weekly:
        state = state.copyWith(
          anchorDate: state.anchorDate.subtract(const Duration(days: 7)),
        );
    }
  }

  void nextPeriod() {
    switch (state.mode) {
      case PeriodMode.monthly:
        state = state.copyWith(
          anchorDate: DateTime(
            state.anchorDate.year,
            state.anchorDate.month + 1,
            1,
          ),
        );
      case PeriodMode.weekly:
        state = state.copyWith(
          anchorDate: state.anchorDate.add(const Duration(days: 7)),
        );
    }
  }

  void goToToday() {
    final now = DateTime.now();
    state = state.copyWith(anchorDate: DateTime(now.year, now.month, now.day));
  }

  void selectMonth(int year, int month) {
    state = state.copyWith(
      mode: PeriodMode.monthly,
      anchorDate: DateTime(year, month, 1),
    );
  }
}

final periodFilterProvider =
    NotifierProvider<PeriodFilterNotifier, PeriodFilterState>(
      PeriodFilterNotifier.new,
    );
