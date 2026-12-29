import 'transaction.dart';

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
  final String status; // 'active' | 'completed'

  bool get isCompleted => status == 'completed' || savedAmount >= targetAmount;
  int get remaining => (targetAmount - savedAmount).clamp(0, targetAmount);
  double get progress => targetAmount > 0 ? (savedAmount / targetAmount).clamp(0.0, 1.0) : 0.0;
  int get percent => (progress * 100).round();

  factory SavingsGoal.fromJson(Map<String, dynamic> json) {
    return SavingsGoal(
      id: json['id'] as String,
      walletId: json['walletId'] as String,
      name: (json['name'] ?? '') as String,
      targetAmount: Transaction.asInt(json['targetAmount']),
      savedAmount: Transaction.asInt(json['savedAmount']),
      deadline: json['deadline'] as String?,
      status: (json['status'] ?? 'active') as String,
    );
  }
}
