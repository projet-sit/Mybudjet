class FinancialNotification {
  const FinancialNotification({
    required this.id,
    required this.walletId,
    required this.budgetId,
    required this.periodType,
    required this.periodStart,
    required this.periodEnd,
    required this.threshold,
    required this.severity,
    required this.title,
    required this.message,
    required this.createdAt,
    this.readAt,
  });

  final String id;
  final String walletId;
  final String budgetId;
  final String periodType;
  final String periodStart;
  final String periodEnd;
  final int threshold;
  final String severity;
  final String title;
  final String message;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get isRead => readAt != null;

  factory FinancialNotification.fromJson(Map<String, dynamic> json) =>
      FinancialNotification(
        id: json['id'] as String,
        walletId: json['walletId'] as String,
        budgetId: json['budgetId'] as String,
        periodType: json['periodType'] as String,
        periodStart: json['periodStart'] as String,
        periodEnd: json['periodEnd'] as String,
        threshold: (json['threshold'] as num).toInt(),
        severity: json['severity'] as String,
        title: json['title'] as String,
        message: json['message'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
        readAt: json['readAt'] == null
            ? null
            : DateTime.parse(json['readAt'] as String).toLocal(),
      );

  FinancialNotification copyWith({DateTime? readAt}) => FinancialNotification(
    id: id,
    walletId: walletId,
    budgetId: budgetId,
    periodType: periodType,
    periodStart: periodStart,
    periodEnd: periodEnd,
    threshold: threshold,
    severity: severity,
    title: title,
    message: message,
    createdAt: createdAt,
    readAt: readAt ?? this.readAt,
  );
}

class NotificationInbox {
  const NotificationInbox({this.items = const [], this.unreadCount = 0});

  final List<FinancialNotification> items;
  final int unreadCount;

  factory NotificationInbox.fromJson(Map<String, dynamic> json) =>
      NotificationInbox(
        items: (json['notifications'] as List)
            .map(
              (item) =>
                  FinancialNotification.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
        unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      );
}
