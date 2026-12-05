import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/services/api_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  dotenv.loadFromString(
    envString: 'API_BASE_URL=https://api.example.test/api/v1',
  );

  test(
    'reuses financial GET responses and invalidates them after a write',
    () async {
      final client = ApiClient.instance;
      final previousBaseUrl = client.dio.options.baseUrl;
      final previousAdapter = client.dio.httpClientAdapter;
      final adapter = _CountingAdapter();
      client.dio.options.baseUrl = 'https://api.example.test/api/v1';
      client.dio.httpClientAdapter = adapter;

      try {
        await client.dio.get('/wallets/test-wallet/dashboard');
        await client.dio.get('/wallets/test-wallet/dashboard');
        expect(adapter.requests, 1);

        await client.dio.post(
          '/wallets/test-wallet/transactions',
          data: {'amount': 100},
        );
        await client.dio.get('/wallets/test-wallet/dashboard');
        expect(adapter.requests, 3);
      } finally {
        client.dio.options.baseUrl = previousBaseUrl;
        client.dio.httpClientAdapter = previousAdapter;
      }
    },
  );
}

class _CountingAdapter implements HttpClientAdapter {
  int requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    return ResponseBody.fromString(
      jsonEncode({
        'success': true,
        'data': {'balance': 100},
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
