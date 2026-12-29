import 'package:dio/dio.dart';

import '../models/goal.dart';
import 'api_client.dart';

class GoalRepository {
  GoalRepository._internal();

  static final GoalRepository instance = GoalRepository._internal();

  final Dio _dio = ApiClient.instance.dio;

  Future<List<SavingsGoal>> list(String walletId) async {
    final res = await _dio.get('/wallets/$walletId/goals');
    return (res.data['data']['goals'] as List)
        .map((g) => SavingsGoal.fromJson(g as Map<String, dynamic>))
        .toList();
  }

  Future<SavingsGoal> create(
    String walletId, {
    required String name,
    required int targetAmount,
    String? deadline,
  }) async {
    final res = await _dio.post('/wallets/$walletId/goals', data: {
      'name': name,
      'targetAmount': targetAmount,
      if (deadline != null && deadline.isNotEmpty) 'deadline': deadline,
    });
    return SavingsGoal.fromJson(res.data['data']['goal'] as Map<String, dynamic>);
  }

  Future<SavingsGoal> update(
    String walletId,
    String goalId, {
    String? name,
    int? targetAmount,
    String? deadline,
  }) async {
    final res = await _dio.patch('/wallets/$walletId/goals/$goalId', data: {
      'name': ?name,
      'targetAmount': ?targetAmount,
      'deadline': ?deadline,
    });
    return SavingsGoal.fromJson(res.data['data']['goal'] as Map<String, dynamic>);
  }

  Future<void> remove(String walletId, String goalId) async {
    await _dio.delete('/wallets/$walletId/goals/$goalId');
  }

  Future<void> contribute(String walletId, String goalId, int amount) async {
    await _dio.post('/wallets/$walletId/goals/$goalId/contribute', data: {'amount': amount});
  }

  Future<void> withdraw(String walletId, String goalId, int amount) async {
    await _dio.post('/wallets/$walletId/goals/$goalId/withdraw', data: {'amount': amount});
  }
}
