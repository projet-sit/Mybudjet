import '../../services/api_client.dart';

/// Offre d'abonnement proposée par le serveur.
class SubscriptionPlan {
  const SubscriptionPlan({
    required this.id,
    required this.name,
    required this.description,
    required this.priceXof,
    required this.billingPeriod,
    required this.features,
  });

  final String id;
  final String name;
  final String description;
  final int priceXof;
  final String billingPeriod;
  final List<String> features;

  bool get isYearly => billingPeriod == 'yearly';
  bool get isFree => priceXof == 0;

  factory SubscriptionPlan.fromJson(Map<String, dynamic> json) =>
      SubscriptionPlan(
        id: json['id'] as String,
        name: json['name'] as String? ?? 'Offre',
        description: json['description'] as String? ?? '',
        priceXof: (json['priceXof'] as num?)?.toInt() ?? 0,
        billingPeriod: json['billingPeriod'] as String? ?? 'monthly',
        features: ((json['features'] as List<dynamic>?) ?? const [])
            .map((e) => '$e')
            .toList(),
      );
}

/// Paiement d'abonnement (tentative réelle côté passerelle).
class SubscriptionPayment {
  const SubscriptionPayment({
    required this.id,
    required this.status,
    required this.amountXof,
    required this.currency,
    required this.checkoutUrl,
    required this.description,
    required this.createdAt,
    required this.paidAt,
    required this.providerStatus,
  });

  final String id;
  final String status;
  final int amountXof;
  final String currency;
  final String? checkoutUrl;
  final String description;
  final String? createdAt;
  final String? paidAt;
  final String? providerStatus;

  bool get isPaid => status == 'paid';
  bool get isPending => status == 'pending';

  factory SubscriptionPayment.fromJson(Map<String, dynamic> json) =>
      SubscriptionPayment(
        id: json['id'] as String,
        status: json['status'] as String? ?? 'pending',
        amountXof: (json['amountXof'] as num?)?.toInt() ?? 0,
        currency: json['currency'] as String? ?? 'XOF',
        checkoutUrl: json['checkoutUrl'] as String?,
        description: json['description'] as String? ?? '',
        createdAt: json['createdAt'] as String?,
        paidAt: json['paidAt'] as String?,
        providerStatus: json['providerStatus'] as String?,
      );
}

/// État complet de l'abonnement (essai, offre active, échéance).
class SubscriptionStatus {
  const SubscriptionStatus({
    required this.state,
    required this.allowed,
    required this.trialDaysLeft,
    required this.trialEndsAt,
    required this.planName,
    required this.endsAt,
  });

  /// 'trial' | 'subscribed' | 'expired' | 'none'
  final String state;
  final bool allowed;
  final int trialDaysLeft;
  final String? trialEndsAt;
  final String? planName;
  final String? endsAt;

  bool get isTrial => state == 'trial';
  bool get isSubscribed => state == 'subscribed';
  bool get isExpired => state == 'expired';

  factory SubscriptionStatus.fromJson(Map<String, dynamic> json) {
    final trial = json['trial'] as Map<String, dynamic>?;
    final plan = json['plan'] as Map<String, dynamic>?;
    final subscription = json['subscription'] as Map<String, dynamic>?;
    return SubscriptionStatus(
      state: json['state'] as String? ?? 'none',
      allowed: json['allowed'] == true,
      trialDaysLeft: (trial?['daysLeft'] as num?)?.toInt() ?? 0,
      trialEndsAt: trial?['endsAt'] as String?,
      planName: plan?['name'] as String?,
      endsAt: subscription?['endsAt'] as String?,
    );
  }
}

/// Appels API d'abonnement (SasPay côté serveur, jamais côté mobile).
class SubscriptionRepository {
  SubscriptionRepository._();
  static final instance = SubscriptionRepository._();

  final _dio = ApiClient.instance.dio;
  static const _base = '/subscription';

  Future<SubscriptionStatus> status() async {
    final response = await _dio.get('$_base/status');
    return SubscriptionStatus.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  Future<List<SubscriptionPlan>> plans() async {
    final response = await _dio.get('$_base/plans/active');
    final list = response.data['data']['plans'] as List<dynamic>? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(SubscriptionPlan.fromJson)
        .toList();
  }

  /// Crée une session de checkout SasPay. Aucun abonnement n'est activé ici :
  /// seul le serveur active après vérification du paiement.
  Future<SubscriptionPayment> checkout(String planId) async {
    final response = await _dio.post('$_base/$planId');
    final data = response.data['data'] as Map<String, dynamic>;
    return SubscriptionPayment.fromJson(
      data['payment'] as Map<String, dynamic>,
    );
  }

  Future<List<SubscriptionPayment>> payments({int limit = 20}) async {
    final response = await _dio.get(
      '$_base/payments',
      queryParameters: {'limit': limit},
    );
    final list = response.data['data']['payments'] as List<dynamic>? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(SubscriptionPayment.fromJson)
        .toList();
  }

  /// Relit l'état réel du paiement (le serveur interroge SasPay et active
  /// l'abonnement si le paiement est confirmé).
  Future<SubscriptionPayment> payment(String id) async {
    final response = await _dio.get('$_base/payments/$id');
    return SubscriptionPayment.fromJson(
      response.data['data']['payment'] as Map<String, dynamic>,
    );
  }
}
