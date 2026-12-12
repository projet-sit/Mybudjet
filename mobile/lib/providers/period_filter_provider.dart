import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
        return DateTime(
          anchorDate.year,
          anchorDate.month,
          anchorDate.day - diff,
        );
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

  String toStorageValue() => '${mode.name}|${_iso(anchorDate)}';

  static PeriodFilterState? fromStorageValue(String? value) {
    if (value == null) return null;
    final parts = value.split('|');
    if (parts.length != 2 || parts[1].length != 10) return null;
    final mode = PeriodMode.values.where((item) => item.name == parts[0]);
    final anchor = DateTime.tryParse(parts[1]);
    if (mode.isEmpty || anchor == null) return null;
    return PeriodFilterState(
      mode: mode.first,
      anchorDate: DateTime(anchor.year, anchor.month, anchor.day),
    );
  }

  bool containsDate(String isoDate) {
    if (isoDate.length < 10) return false;
    final date = isoDate.substring(0, 10);
    return date.compareTo(startIso) >= 0 && date.compareTo(endIso) <= 0;
  }

  String get periodTypeApi => switch (mode) {
    PeriodMode.weekly => 'weekly',
    PeriodMode.monthly => 'monthly',
  };

  bool get isCurrentPeriod {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return !today.isBefore(startDate) && !today.isAfter(endDate);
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
  PeriodFilterNotifier([this._initial]);

  static const storageKey = 'selected_period_v1';
  final PeriodFilterState? _initial;
  Future<void> _writeQueue = Future<void>.value();

  @override
  PeriodFilterState build() {
    if (_initial case final initial?) return initial;
    final now = DateTime.now();
    return PeriodFilterState(
      mode: PeriodMode.monthly,
      anchorDate: DateTime(now.year, now.month, now.day),
    );
  }

  void setMode(PeriodMode mode) {
    state = state.copyWith(mode: mode);
    _persist();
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
        _persist();
      case PeriodMode.weekly:
        state = state.copyWith(anchorDate: _shiftCalendarDays(-7));
        _persist();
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
        _persist();
      case PeriodMode.weekly:
        state = state.copyWith(anchorDate: _shiftCalendarDays(7));
        _persist();
    }
  }

  void goToToday() {
    final now = DateTime.now();
    state = state.copyWith(anchorDate: DateTime(now.year, now.month, now.day));
    _persist();
  }

  void selectMonth(int year, int month) {
    state = state.copyWith(
      mode: PeriodMode.monthly,
      anchorDate: DateTime(year, month, 1),
    );
    _persist();
  }

  DateTime _shiftCalendarDays(int days) => DateTime(
    state.anchorDate.year,
    state.anchorDate.month,
    state.anchorDate.day + days,
  );

  void _persist() {
    final value = state.toStorageValue();
    _writeQueue = _writeQueue
        .then((_) async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(storageKey, value);
        })
        .catchError((_) {});
  }
}

final periodFilterProvider =
    NotifierProvider<PeriodFilterNotifier, PeriodFilterState>(
      PeriodFilterNotifier.new,
    );
