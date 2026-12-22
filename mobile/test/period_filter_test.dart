import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:mybudget/l10n/app_localizations.dart';
import 'package:mybudget/providers/period_filter_provider.dart';
import 'package:mybudget/widgets/period_selector_bar.dart';

void main() {
  test('monthly periods follow civil months including leap February', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final periods = container.read(periodFilterProvider.notifier);

    periods.selectMonth(2024, 2);
    var state = container.read(periodFilterProvider);
    expect(state.startIso, '2024-02-01');
    expect(state.endIso, '2024-02-29');
    expect(state.periodTypeApi, 'monthly');
    expect(state.labelFor('en'), 'February 2024');
    expect(state.containsDate('2024-02-01'), isTrue);
    expect(state.containsDate('2024-02-29'), isTrue);
    expect(state.containsDate('2024-03-01'), isFalse);
    expect(state.containsDate('invalid'), isFalse);

    periods.nextPeriod();
    state = container.read(periodFilterProvider);
    expect(state.startIso, '2024-03-01');
    expect(state.endIso, '2024-03-31');
  });

  test('period identity and persisted selection include year and month', () {
    final november = PeriodFilterState.fromStorageValue('monthly|2026-11-01')!;
    expect(november.startIso, '2026-11-01');
    expect(november.endIso, '2026-11-30');
    expect(november.toStorageValue(), 'monthly|2026-11-01');

    final december = PeriodFilterNotifier(november);
    final container = ProviderContainer(
      overrides: [periodFilterProvider.overrideWith(() => december)],
    );
    addTearDown(container.dispose);
    container.read(periodFilterProvider.notifier).nextPeriod();
    expect(container.read(periodFilterProvider).startIso, '2026-12-01');
    container.read(periodFilterProvider.notifier).nextPeriod();
    final january = container.read(periodFilterProvider);
    expect(january.startIso, '2027-01-01');
    expect(january.endIso, '2027-01-31');
    expect(
      PeriodFilterState.fromStorageValue(january.toStorageValue())!.startIso,
      '2027-01-01',
    );
  });

  test('weekly periods start Monday and end Sunday', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final periods = container.read(periodFilterProvider.notifier);

    periods.selectMonth(2026, 12);
    periods.setMode(PeriodMode.weekly);
    final state = container.read(periodFilterProvider);
    expect(state.startDate.weekday, DateTime.monday);
    expect(state.endDate.weekday, DateTime.sunday);
    expect(state.endDate.difference(state.startDate).inDays, 6);
    expect(state.periodTypeApi, 'weekly');
    expect(state.containsDate(state.startIso), isTrue);
    expect(state.containsDate(state.endIso), isTrue);
    expect(
      state.containsDate(
        state.endDate.add(const Duration(days: 1)).toIso8601String(),
      ),
      isFalse,
    );
  });

  testWidgets('period selector follows the selected app language', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: const [Locale('fr'), Locale('en')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(body: PeriodSelectorBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Week'), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);
    expect(find.text('Personnalisé'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('forward arrow advances from current month to future months', (
    tester,
  ) async {
    final dec2026 = PeriodFilterState(
      mode: PeriodMode.monthly,
      anchorDate: DateTime(2026, 12, 22),
    );
    final container = ProviderContainer(
      overrides: [
        periodFilterProvider.overrideWith(() => PeriodFilterNotifier(dec2026)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('fr'),
          supportedLocales: [Locale('fr'), Locale('en')],
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(body: PeriodSelectorBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Décembre 2026'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();

    expect(container.read(periodFilterProvider).startIso, '2027-01-01');
    expect(container.read(periodFilterProvider).endIso, '2027-01-31');
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('month calendar sheet allows jumping to a chosen year and month', (
    tester,
  ) async {
    final dec2026 = PeriodFilterState(
      mode: PeriodMode.monthly,
      anchorDate: DateTime(2026, 12, 1),
    );
    final container = ProviderContainer(
      overrides: [
        periodFilterProvider.overrideWith(() => PeriodFilterNotifier(dec2026)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('fr'),
          supportedLocales: [Locale('fr'), Locale('en')],
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(body: PeriodSelectorBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Décembre 2026'));
    await tester.pumpAndSettle();
    expect(find.text('2026'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right_rounded).last);
    await tester.pumpAndSettle();
    expect(find.text('2027'), findsOneWidget);

    await tester.tap(find.text('Févr.'));
    await tester.pumpAndSettle();

    expect(container.read(periodFilterProvider).startIso, '2027-02-01');
    expect(container.read(periodFilterProvider).endIso, '2027-02-28');
    expect(tester.takeException(), isNull);
  });
}
