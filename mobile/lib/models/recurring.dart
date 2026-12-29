import 'transaction.dart';

class RecurringTransaction {
  const RecurringTransaction({
    required this.id,
    required this.walletId,
    required this.type,
    required this.amount,
    required this.category,
    this.description,
    required this.dayOfMonth,
    this.paymentMethod,
    this.lastAppliedMonth,
    this.active = true,
  });

  final String id;
  final String walletId;
  final String type; // 'expense' | 'income'
  final int amount;
  final String category;
  final String? description;
  final int dayOfMonth;
  final String? paymentMethod;
  final String? lastAppliedMonth;
  final bool active;

  bool isAppliedFor(String monthKey) => lastAppliedMonth == monthKey;
  bool get isIncome => type == 'income';

  factory RecurringTransaction.fromJson(Map<String, dynamic> json) {
    return RecurringTransaction(
      id: json['id'] as String,
      walletId: json['walletId'] as String,
      type: (json['type'] ?? 'expense') as String,
      amount: Transaction.asInt(json['amount']),
      category: (json['category'] ?? '') as String,
      description: json['description'] as String?,
      dayOfMonth: Transaction.asInt(json['dayOfMonth']),
      paymentMethod: json['paymentMethod'] as String?,
      lastAppliedMonth: json['lastAppliedMonth'] as String?,
      active: json['active'] != false,
    );
  }
}
