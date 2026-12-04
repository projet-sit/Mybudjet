class EnterpriseProfile {
  const EnterpriseProfile({
    required this.name,
    this.address = '',
    this.phone = '',
    this.email = '',
    this.taxId = '',
    this.registrationId = '',
    this.logoData,
    this.sector = '',
    this.countryCode = '',
    this.companySize = '',
    this.template = 'modern',
    this.accentColor = '#176B5B',
    this.language = 'fr',
    this.currency = 'XOF',
    this.acceptedPayments = const [],
    this.subscriptionStatus,
    this.trial,
  });

  final String name;
  final String address;
  final String phone;
  final String email;
  final String taxId;
  final String registrationId;
  final String? logoData;
  final String sector;
  final String countryCode;
  final String companySize;
  final String template;
  final String accentColor;
  final String language;
  final String currency;
  final List<Map<String, dynamic>> acceptedPayments;
  final String? subscriptionStatus;

  /// Essai gratuit : `{startedAt, endsAt, daysLeft, active}` ou null.
  final Map<String, dynamic>? trial;

  factory EnterpriseProfile.fromJson(Map<String, dynamic> json) =>
      EnterpriseProfile(
        name: json['name'] as String? ?? '',
        address: json['address'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        email: json['email'] as String? ?? '',
        taxId: json['taxId'] as String? ?? '',
        registrationId: json['registrationId'] as String? ?? '',
        logoData: json['logoData'] as String?,
        sector: json['sector'] as String? ?? '',
        countryCode: json['countryCode'] as String? ?? '',
        companySize: json['companySize'] as String? ?? '',
        template: json['template'] as String? ?? 'modern',
        accentColor: json['accentColor'] as String? ?? '#176B5B',
        language: json['language'] as String? ?? 'fr',
        currency: json['currency'] as String? ?? 'XOF',
        acceptedPayments: (json['acceptedPayments'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .toList(),
        subscriptionStatus: json['subscriptionStatus'] as String?,
        trial: json['trial'] as Map<String, dynamic>?,
      );

  Map<String, dynamic> toJson() => {
    'name': name,
    'address': address,
    'phone': phone,
    'email': email,
    'taxId': taxId,
    'registrationId': registrationId,
    if (logoData != null) 'logoData': logoData,
    'sector': sector,
    'countryCode': countryCode,
    'companySize': companySize,
    'template': template,
    'accentColor': accentColor,
    'language': language,
    'currency': currency,
    'acceptedPayments': acceptedPayments,
  };
}

class EnterpriseDocument {
  const EnterpriseDocument({
    required this.id,
    required this.documentType,
    required this.number,
    required this.status,
    required this.issueDate,
    this.dueDate,
    this.validUntil,
    required this.client,
    required this.lines,
    required this.settings,
    required this.subtotalXof,
    required this.discountsXof,
    required this.taxXof,
    required this.totalXof,
    required this.paidXof,
    required this.balanceDueXof,
    this.snapshot,
  });

  final String id;
  final String documentType;
  final String number;
  final String status;
  final String issueDate;
  final String? dueDate;
  final String? validUntil;
  final Map<String, dynamic> client;
  final List<Map<String, dynamic>> lines;
  final Map<String, dynamic> settings;
  final int subtotalXof;
  final int discountsXof;
  final int taxXof;
  final int totalXof;
  final int paidXof;
  final int balanceDueXof;
  final Map<String, dynamic>? snapshot;

  factory EnterpriseDocument.fromJson(Map<String, dynamic> json) {
    final totals = json['totals'] as Map<String, dynamic>? ?? const {};
    return EnterpriseDocument(
      id: json['id'] as String,
      documentType: json['documentType'] as String,
      number: json['number'] as String,
      status: json['status'] as String,
      issueDate: json['issueDate'] as String,
      dueDate: json['dueDate'] as String?,
      validUntil: json['validUntil'] as String?,
      client: (json['client'] as Map<String, dynamic>? ?? const {}),
      lines: ((json['lines'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList(),
      settings: (json['settings'] as Map<String, dynamic>? ?? const {}),
      subtotalXof: _int(totals['subtotalXof']),
      discountsXof: _int(totals['discountsXof']),
      taxXof: _int(totals['taxXof']),
      totalXof: _int(totals['totalXof']),
      paidXof: _int(totals['paidXof']),
      balanceDueXof: _int(totals['balanceDueXof']),
      snapshot: json['snapshot'] as Map<String, dynamic>?,
    );
  }

  static int _int(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;
}

int _financeInt(dynamic value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;

/// Compte professionnel de l'espace entreprise (caisse, banque, mobile money).
/// Les montants sont des entiers XOF (jamais de flottants).
class EnterpriseAccount {
  const EnterpriseAccount({
    required this.id,
    required this.name,
    required this.initialAmount,
    required this.balance,
  });

  final String id;
  final String name;
  final int initialAmount;
  final int balance;

  factory EnterpriseAccount.fromJson(Map<String, dynamic> json) =>
      EnterpriseAccount(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        initialAmount: _financeInt(json['initialAmount']),
        balance: _financeInt(json['balance']),
      );
}

/// Transaction pro (revenu ou dépense) rattachée à un compte.
class EnterpriseTransaction {
  const EnterpriseTransaction({
    required this.id,
    required this.accountId,
    required this.type,
    required this.amountXof,
    required this.label,
    required this.category,
    required this.occurredOn,
    this.documentId,
  });

  final String id;
  final String accountId;

  /// 'income' ou 'expense'.
  final String type;
  final int amountXof;
  final String label;
  final String category;

  /// Date AAAA-MM-JJ.
  final String occurredOn;
  final String? documentId;

  bool get isIncome => type == 'income';

  factory EnterpriseTransaction.fromJson(Map<String, dynamic> json) =>
      EnterpriseTransaction(
        id: json['id'] as String,
        accountId: json['accountId'] as String? ?? '',
        type: json['type'] as String? ?? 'expense',
        amountXof: _financeInt(json['amountXof']),
        label: json['label'] as String? ?? '',
        category: json['category'] as String? ?? '',
        occurredOn: json['occurredOn'] as String? ?? '',
        documentId: json['documentId'] as String?,
      );
}

/// Résumé financier global de l'espace entreprise.
class FinanceSummary {
  const FinanceSummary({
    required this.accountsCount,
    required this.balanceXof,
    required this.incomeXof,
    required this.expenseXof,
    required this.netXof,
    required this.transactionsCount,
  });

  final int accountsCount;
  final int balanceXof;
  final int incomeXof;
  final int expenseXof;
  final int netXof;
  final int transactionsCount;

  factory FinanceSummary.fromJson(Map<String, dynamic> json) => FinanceSummary(
    accountsCount: _financeInt(json['accountsCount']),
    balanceXof: _financeInt(json['balanceXof']),
    incomeXof: _financeInt(json['incomeXof']),
    expenseXof: _financeInt(json['expenseXof']),
    netXof: _financeInt(json['netXof']),
    transactionsCount: _financeInt(json['transactionsCount']),
  );
}
