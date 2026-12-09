import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:mybudget/models/wallet.dart';
import 'package:mybudget/providers/period_summary_provider.dart';
import 'package:mybudget/providers/wallet_provider.dart';
import 'package:mybudget/services/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestWalletController extends WalletController {
  @override
  Future<Wallet?> build() async => const Wallet(
    id: 'wallet-path-test',
    userId: 'user-test',
    name: 'Test',
    initialAmount: 10000,
    startDate: '2026-12-01',
    currency: 'XOF',
    balance: 10000,
  );
}

class _CaptureAdapter implements HttpClientAdapter {
  Uri? requestedUri;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestedUri = options.uri;
    return ResponseBody.fromString(
      jsonEncode({
        'success': true,
        'data': {
          'dateFrom': '2026-12-01',
          'dateTo': '2026-12-31',
          'periodType': 'monthly',
          'totalIncome': 0,
          'totalExpense': 0,
          'balance': 0,
          'totalBudget': 0,
          'budgetSpent': 0,
          'budgetRemaining': 0,
          'budgetPercent': 0,
          'transactionCount': 0,
          'budgets': [],
        },
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  dotenv.loadFromString(
    envString: 'API_BASE_URL=https://api.example.test/api/v1',
  );

  test('summary requests use the API base path exactly once', () async {
    SharedPreferences.setMockInitialValues({});
    final client = ApiClient.instance;
    final oldBaseUrl = client.dio.options.baseUrl;
    final oldAdapter = client.dio.httpClientAdapter;
    final adapter = _CaptureAdapter();
    client.dio.options.baseUrl = 'https://api.example.test/api/v1';
    client.dio.httpClientAdapter = adapter;
    client.setAccessToken(null);
    final container = ProviderContainer(
      overrides: [
        walletControllerProvider.overrideWith(() => _TestWalletController()),
      ],
    );

    try {
      await container.read(walletControllerProvider.future);
      await container.read(periodSummaryProvider.future);

      expect(
        adapter.requestedUri!.path,
        '/api/v1/wallets/wallet-path-test/budgets/summary',
      );
    } finally {
      container.dispose();
      client.dio.options.baseUrl = oldBaseUrl;
      client.dio.httpClientAdapter = oldAdapter;
    }
  });
}
