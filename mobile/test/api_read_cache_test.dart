import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/services/api_read_cache.dart';

void main() {
  group('ApiReadCache', () {
    test('reuses a value until its TTL expires', () {
      var now = DateTime(2026, 12, 3);
      final cache = ApiReadCache(
        ttl: const Duration(seconds: 10),
        clock: () => now,
      );
      final response = {
        'data': {'balance': 12000},
      };

      cache.write('/wallets/1/dashboard', response);
      expect(cache.read('/wallets/1/dashboard'), same(response));

      now = now.add(const Duration(seconds: 10));
      expect(cache.read('/wallets/1/dashboard'), isNull);
    });

    test('keeps query variants separate and can invalidate all entries', () {
      final cache = ApiReadCache();
      cache.write('/wallets/1/transactions?page=1', 'first page');
      cache.write('/wallets/1/transactions?page=2', 'second page');

      expect(cache.read('/wallets/1/transactions?page=1'), 'first page');
      expect(cache.read('/wallets/1/transactions?page=2'), 'second page');

      cache.clear();
      expect(cache.length, 0);
    });

    test('evicts the least recently used entry at capacity', () {
      final cache = ApiReadCache(maxEntries: 2);
      cache.write('a', 1);
      cache.write('b', 2);
      expect(cache.read('a'), 1);
      cache.write('c', 3);

      expect(cache.read('a'), 1);
      expect(cache.read('b'), isNull);
      expect(cache.read('c'), 3);
    });
  });
}
