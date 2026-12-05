import 'package:dio/dio.dart';

import '../models/personal_finance.dart';
import '../models/wallet.dart';
import 'api_client.dart';

/// Comptes multiples, transferts, objectifs d'épargne et opérations
/// récurrentes. Toutes les réponses viennent du backend — aucune donnée
/// inventée, aucune estimation présentée comme réelle.
class PersonalFinanceRepository {
  PersonalFinanceRepository._internal();

  static final PersonalFinanceRepository instance =
      PersonalFinanceRepository._internal();

  final Dio _dio = ApiClient.instance.dio;

  // ------------------------------------------------------------------ Comptes

  Future<List<Wallet>> wallets() async {
    final response = await _dio.get('/wallets');
    return (response.data['data']['wallets'] as List)
        .map((w) => Wallet.fromJson(w as Map<String, dynamic>))
        .toList();
  }

  /// Transfert atomique entre deux comptes (paire liée, jamais un revenu ni
  /// une dépense). `transferId` rend le rejeu idempotent.
  Future<void> transfer({
    required String fromWalletId,
    required String toWalletId,
    required int amount,
    required String date,
    required String time,
    String? description,
    String? transferId,
  }) async {
    await _dio.post(
      '/wallets/$fromWalletId/transfers',
      data: {
        'toWalletId': toWalletId,
        'amount': amount,
        'date': date,
        'time': time,
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'transferId': ?transferId,
      },
    );
  }

  Future<void> deleteTransfer(String walletId, String transactionId) async {
    await _dio.delete('/wallets/$walletId/transfers/$transactionId');
  }

  // --------------------------------------------------------------- Objectifs

  Future<List<SavingsGoal>> goals(String walletId) async {
    final response = await _dio.get('/wallets/$walletId/goals');
    return (response.data['data']['goals'] as List)
        .map((g) => SavingsGoal.fromJson(g as Map<String, dynamic>))
        .toList();
  }

  Future<SavingsGoal> createGoal(
    String walletId, {
    required String name,
    required int targetAmount,
    String? deadline,
  }) async {
    final response = await _dio.post(
      '/wallets/$walletId/goals',
      data: {
        'name': name,
        'targetAmount': targetAmount,
        'deadline': ?deadline,
      },
    );
    return SavingsGoal.fromJson(
      response.data['data']['goal'] as Map<String, dynamic>,
    );
  }

  Future<void> deleteGoal(String walletId, String goalId) async {
    await _dio.delete('/wallets/$walletId/goals/$goalId');
  }

  Future<({SavingsGoal goal, Wallet wallet})> contributeToGoal(
    String walletId,
    String goalId,
    int amount,
  ) async {
    final response = await _dio.post(
      '/wallets/$walletId/goals/$goalId/contribute',
      data: {'amount': amount},
    );
    final data = response.data['data'] as Map<String, dynamic>;
    return (
      goal: SavingsGoal.fromJson(data['goal'] as Map<String, dynamic>),
      wallet: Wallet.fromJson(data['wallet'] as Map<String, dynamic>),
    );
  }

  Future<({SavingsGoal goal, Wallet wallet})> withdrawFromGoal(
    String walletId,
    String goalId,
    int amount,
  ) async {
    final response = await _dio.post(
      '/wallets/$walletId/goals/$goalId/withdraw',
      data: {'amount': amount},
    );
    final data = response.data['data'] as Map<String, dynamic>;
    return (
      goal: SavingsGoal.fromJson(data['goal'] as Map<String, dynamic>),
      wallet: Wallet.fromJson(data['wallet'] as Map<String, dynamic>),
    );
  }

  // ------------------------------------------------------------- Récurrents

  Future<List<RecurringOperation>> recurring(String walletId) async {
    final response = await _dio.get('/wallets/$walletId/recurring');
    return (response.data['data']['operations'] as List)
        .map((o) => RecurringOperation.fromJson(o as Map<String, dynamic>))
        .toList();
  }

  Future<RecurringOperation> createRecurring(
    String walletId, {
    required String type,
    required int amount,
    required String category,
    String? categoryId,
    String? description,
    String? paymentMethod,
    required String frequency,
    required String nextRunDate,
    String? endDate,
  }) async {
    final response = await _dio.post(
      '/wallets/$walletId/recurring',
      data: {
        'type': type,
        'amount': amount,
        'category': category,
        'categoryId': ?categoryId,
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'paymentMethod': ?paymentMethod,
        'frequency': frequency,
        'nextRunDate': nextRunDate,
        'endDate': ?endDate,
      },
    );
    return RecurringOperation.fromJson(
      response.data['data']['operation'] as Map<String, dynamic>,
    );
  }

  Future<void> deleteRecurring(String walletId, String operationId) async {
    await _dio.delete('/wallets/$walletId/recurring/$operationId');
  }

  /// Crée l'opération réelle correspondant à l'échéance — après confirmation.
  Future<void> runRecurring(
    String walletId,
    String operationId, {
    required String date,
  }) async {
    await _dio.post(
      '/wallets/$walletId/recurring/$operationId/run',
      data: {'date': date},
    );
  }
}
