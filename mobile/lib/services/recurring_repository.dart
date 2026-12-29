import 'package:dio/dio.dart';

import '../models/recurring.dart';
import 'api_client.dart';

class RecurringRepository {
  RecurringRepository._internal();

  static final RecurringRepository instance = RecurringRepository._internal();

  final Dio _dio = ApiClient.instance.dio;

  Future<({List<RecurringTransaction> items, String currentMonth})> list(String walletId) async {
    final res = await _dio.get('/wallets/$walletId/recurring');
    final data = res.data['data'] as Map<String, dynamic>;
    return (
      items: (data['recurring'] as List)
          .map((r) => RecurringTransaction.fromJson(r as Map<String, dynamic>))
          .toList(),
      currentMonth: (data['currentMonth'] ?? '') as String,
    );
  }

  Future<RecurringTransaction> create(
    String walletId, {
    required String type,
    required int amount,
    required String category,
    String? description,
    required int dayOfMonth,
    String? paymentMethod,
  }) async {
    final res = await _dio.post('/wallets/$walletId/recurring', data: {
      'type': type,
      'amount': amount,
      'category': category,
      if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
      'dayOfMonth': dayOfMonth,
      if (type == 'expense') 'paymentMethod': paymentMethod ?? 'Espèces',
    });
    return RecurringTransaction.fromJson(res.data['data']['recurring'] as Map<String, dynamic>);
  }

  Future<void> remove(String walletId, String id) async {
    await _dio.delete('/wallets/$walletId/recurring/$id');
  }

  Future<void> applyForCurrentMonth(String walletId, String id) async {
    await _dio.post('/wallets/$walletId/recurring/$id/apply');
  }
}
