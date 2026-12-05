import 'transaction.dart';

/// Objectif d'épargne (nom, cible, montant déjà épargné, échéance).
class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.walletId,
    required this.name,
    required this.targetAmount,
    required this.savedAmount,
    this.deadline,
    this.status = 'active',
  });

  final String id;
  final String walletId;
  final String name;
  final int targetAmount;
  final int savedAmount;
  final String? deadline; // YYYY-MM-DD
  final String status;

  int get remaining => (targetAmount - savedAmount).clamp(0, targetAmount);
  bool get isCompleted => savedAmount >= targetAmount || status == 'completed';
  int get percent =>
      targetAmount <= 0 ? 0 : ((savedAmount / targetAmount) * 100).round();

  factory SavingsGoal.fromJson(Map<String, dynamic> json) {
    return SavingsGoal(
      id: json['id'] as String,
      walletId: (json['walletId'] ?? '') as String,
      name: (json['name'] ?? '') as String,
      targetAmount: Transaction.asInt(json['targetAmount']),
      savedAmount: Transaction.asInt(json['savedAmount']),
      deadline: json['deadline'] as String?,
      status: (json['status'] ?? 'active') as String,
    );
  }
}

/// Opération récurrente / programmée (salaire, loyer, abonnement…).
class RecurringOperation {
  const RecurringOperation({
    required this.id,
    required this.walletId,
    required this.type,
    required this.amount,
    required this.category,
    required this.frequency,
    required this.nextRunDate,
    this.categoryId,
    this.description,
    this.paymentMethod,
    this.endDate,
    this.autoCreate = false,
    this.lastRunDate,
    this.active = true,
    this.due = false,
  });

  final String id;
  final String walletId;
  final String type; // expense | income
  final int amount;
  final String category;
  final String? categoryId;
  final String? description;
  final String? paymentMethod;
  final String frequency; // daily | weekly | monthly | yearly
  final String nextRunDate; // YYYY-MM-DD
  final String? endDate;
  final bool autoCreate;
  final String? lastRunDate;
  final bool active;
  final bool due;

  bool get isExpense => type == 'expense';

  static String frequencyLabel(String frequency) {
    switch (frequency) {
      case 'daily':
        return 'Chaque jour';
      case 'weekly':
        return 'Chaque semaine';
      case 'yearly':
        return 'Chaque année';
      default:
        return 'Chaque mois';
    }
  }

  factory RecurringOperation.fromJson(Map<String, dynamic> json) {
    return RecurringOperation(
      id: json['id'] as String,
      walletId: (json['walletId'] ?? '') as String,
      type: (json['type'] ?? 'expense') as String,
      amount: Transaction.asInt(json['amount']),
      category: (json['category'] ?? '') as String,
      categoryId: json['categoryId'] as String?,
      description: json['description'] as String?,
      paymentMethod: json['paymentMethod'] as String?,
      frequency: (json['frequency'] ?? 'monthly') as String,
      nextRunDate: (json['nextRunDate'] ?? '') as String,
      endDate: json['endDate'] as String?,
      autoCreate: json['autoCreate'] == true,
      lastRunDate: json['lastRunDate'] as String?,
      active: json['active'] != false,
      due: json['due'] == true,
    );
  }
}
