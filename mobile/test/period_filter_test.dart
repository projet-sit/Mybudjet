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

    periods.nextPeriod();
    state = container.read(periodFilterProvider);
    expect(state.startIso, '2024-03-01');
    expect(state.endIso, '2024-03-31');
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
}
