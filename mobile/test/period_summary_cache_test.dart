import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/services/cache_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('period summaries are cached by wallet and exact date range', () async {
    SharedPreferences.setMockInitialValues({});
    const summary = <String, dynamic>{
      'dateFrom': '2026-11-01',
      'dateTo': '2026-11-30',
      'periodType': 'monthly',
      'totalBudget': 50000,
      'budgetSpent': 12000,
    };

    await CacheService.instance.savePeriodSummary(
      'wallet-1',
      periodType: 'monthly',
      dateFrom: '2026-11-01',
      dateTo: '2026-11-30',
      summary: summary,
    );

    expect(
      await CacheService.instance.loadPeriodSummary(
        'wallet-1',
        periodType: 'monthly',
        dateFrom: '2026-11-01',
        dateTo: '2026-11-30',
      ),
      summary,
    );
    expect(
      await CacheService.instance.loadPeriodSummary(
        'wallet-1',
        periodType: 'monthly',
        dateFrom: '2026-12-01',
        dateTo: '2026-12-31',
      ),
      isNull,
    );
    expect(
      await CacheService.instance.loadPeriodSummary(
        'wallet-2',
        periodType: 'monthly',
        dateFrom: '2026-11-01',
        dateTo: '2026-11-30',
      ),
      isNull,
    );
  });
}
