import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/core/utils/money.dart';
import 'package:mybudget/services/currency_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'all requested currencies are available and XOF stays the default',
    () async {
      expect(supportedCurrencies, [
        'XOF',
        'XAF',
        'USD',
        'EUR',
        'GBP',
        'NGN',
        'GHS',
        'MAD',
        'CAD',
      ]);
      expect(CurrencyService.instance.current, 'XOF');
    },
  );

  test(
    'amounts convert from and back to the XOF base without mutating storage',
    () {
      for (final code in supportedCurrencies) {
        final displayed = CurrencyService.convertFromXof(655957, code);
        final storedAgain = CurrencyService.convertToXof(displayed, code);
        expect(storedAgain, closeTo(655957, 1), reason: code);
      }
    },
  );

  test('XOF and XAF display without fractional units', () {
    expect(formatMoney(1000, currency: 'XOF'), '1 000 FCFA');
    expect(formatMoney(1000, currency: 'XAF'), '1 000 FCFA');
  });

  test('XOF and XAF inputs use whole units', () {
    expect(usesWholeCurrencyUnits('XOF'), isTrue);
    expect(usesWholeCurrencyUnits('XAF'), isTrue);
    expect(usesWholeCurrencyUnits('EUR'), isFalse);
  });

  test('EUR keeps the fixed XOF parity', () {
    expect(CurrencyService.perXofFor('EUR'), CurrencyService.eurPerXof);
    expect(CurrencyService.xofPerUnit('EUR'), closeTo(655.957, 0.001));
    expect(CurrencyService.perXofFor('XOF'), 1);
    expect(CurrencyService.perXofFor('XAF'), 1);
  });
}
