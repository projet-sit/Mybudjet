import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import '../services/api_client.dart';
import '../services/cache_service.dart';
import 'period_filter_provider.dart';
import 'wallet_provider.dart';

class PeriodBudgetItem {
  const PeriodBudgetItem({
    required this.id,
    required this.category,
    required this.limitAmount,
    required this.spent,
    required this.remaining,
    required this.percent,
    required this.periodType,
    required this.isRecurring,
  });

  final String id;
  final String category;
  final int limitAmount;
  final int spent;
  final int remaining;
  final int percent;
  final String periodType;
  final bool isRecurring;

  factory PeriodBudgetItem.fromJson(Map<String, dynamic> json) {
    return PeriodBudgetItem(
      id: (json['id'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      limitAmount: (json['limitAmount'] as num?)?.toInt() ?? 0,
      spent: (json['spent'] as num?)?.toInt() ?? 0,
      remaining: (json['remaining'] as num?)?.toInt() ?? 0,
      percent: (json['percent'] as num?)?.toInt() ?? 0,
      periodType: (json['periodType'] ?? 'monthly').toString(),
      isRecurring: json['isRecurring'] == true,
    );
  }
}

class PeriodSummaryData {
  const PeriodSummaryData({
    required this.dateFrom,
    required this.dateTo,
    required this.periodType,
    required this.totalIncome,
    required this.totalExpense,
    required this.balance,
    required this.totalBudget,
    required this.budgetSpent,
    required this.budgetRemaining,
    required this.budgetPercent,
    required this.transactionCount,
    required this.budgets,
  });

  final String dateFrom;
  final String dateTo;
  final String periodType;
  final int totalIncome;
  final int totalExpense;
  final int balance;
  final int totalBudget;
  final int budgetSpent;
  final int budgetRemaining;
  final int budgetPercent;
  final int transactionCount;
  final List<PeriodBudgetItem> budgets;

  factory PeriodSummaryData.fromJson(Map<String, dynamic> json) {
    final rawBudgets = (json['budgets'] as List?) ?? const [];
    return PeriodSummaryData(
      dateFrom: (json['dateFrom'] ?? '').toString(),
      dateTo: (json['dateTo'] ?? '').toString(),
      periodType: (json['periodType'] ?? 'monthly').toString(),
      totalIncome: (json['totalIncome'] as num?)?.toInt() ?? 0,
      totalExpense: (json['totalExpense'] as num?)?.toInt() ?? 0,
      balance: (json['balance'] as num?)?.toInt() ?? 0,
      totalBudget: (json['totalBudget'] as num?)?.toInt() ?? 0,
      budgetSpent: (json['budgetSpent'] as num?)?.toInt() ?? 0,
      budgetRemaining: (json['budgetRemaining'] as num?)?.toInt() ?? 0,
      budgetPercent: (json['budgetPercent'] as num?)?.toInt() ?? 0,
      transactionCount: (json['transactionCount'] as num?)?.toInt() ?? 0,
      budgets: rawBudgets
          .whereType<Map<String, dynamic>>()
          .map(PeriodBudgetItem.fromJson)
          .toList(),
    );
  }
}

final periodSummaryProvider = FutureProvider<PeriodSummaryData?>((ref) async {
  final wallet = ref.watch(walletControllerProvider).value;
  if (wallet == null) return null;
  final period = ref.watch(periodFilterProvider);

  try {
    final res = await ApiClient.instance.dio.get(
      '/wallets/${wallet.id}/budgets/summary',
      queryParameters: {
        'periodType': period.periodTypeApi,
        'dateFrom': period.startIso,
        'dateTo': period.endIso,
      },
    );
    final data = Map<String, dynamic>.from(
      (res.data as Map<String, dynamic>)['data'] as Map,
    );
    await CacheService.instance.savePeriodSummary(
      wallet.id,
      periodType: period.periodTypeApi,
      dateFrom: period.startIso,
      dateTo: period.endIso,
      summary: data,
    );
    return PeriodSummaryData.fromJson(data);
  } on DioException catch (error) {
    final status = error.response?.statusCode;
    if (status != null && status < 500) rethrow;
    final cached = await CacheService.instance.loadPeriodSummary(
      wallet.id,
      periodType: period.periodTypeApi,
      dateFrom: period.startIso,
      dateTo: period.endIso,
    );
    if (cached != null) return PeriodSummaryData.fromJson(cached);
    rethrow;
  }
});
