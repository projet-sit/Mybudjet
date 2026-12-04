import '../../../services/api_client.dart';
import 'enterprise_models.dart';

class EnterpriseRepository {
  EnterpriseRepository._();
  static final instance = EnterpriseRepository._();

  final _dio = ApiClient.instance.dio;
  static const _base = '/enterprise';

  Future<EnterpriseProfile?> getProfile() async {
    final response = await _dio.get('$_base/profile');
    final data = response.data['data'] as Map<String, dynamic>;
    final profile = data['profile'];
    return profile == null
        ? null
        : EnterpriseProfile.fromJson(profile as Map<String, dynamic>);
  }

  Future<EnterpriseProfile> saveProfile(EnterpriseProfile profile) async {
    final response = await _dio.put('$_base/profile', data: profile.toJson());
    return EnterpriseProfile.fromJson(
      response.data['data']['profile'] as Map<String, dynamic>,
    );
  }

  Future<List<EnterpriseDocument>> listDocuments() async {
    final response = await _dio.get('$_base/documents');
    return (response.data['data']['documents'] as List<dynamic>)
        .map(
          (item) => EnterpriseDocument.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<EnterpriseDocument> getDocument(String id) async {
    final response = await _dio.get('$_base/documents/$id');
    return EnterpriseDocument.fromJson(
      response.data['data']['document'] as Map<String, dynamic>,
    );
  }

  Future<EnterpriseDocument> createDocument(Map<String, dynamic> body) async {
    final response = await _dio.post('$_base/documents', data: body);
    return EnterpriseDocument.fromJson(
      response.data['data']['document'] as Map<String, dynamic>,
    );
  }

  Future<EnterpriseDocument> updateDraft(
    String id,
    Map<String, dynamic> body,
  ) async {
    final response = await _dio.patch('$_base/documents/$id', data: body);
    return EnterpriseDocument.fromJson(
      response.data['data']['document'] as Map<String, dynamic>,
    );
  }

  Future<EnterpriseDocument> send(String id) async {
    final response = await _dio.post('$_base/documents/$id/send');
    return EnterpriseDocument.fromJson(
      response.data['data']['document'] as Map<String, dynamic>,
    );
  }

  Future<EnterpriseDocument> addPayment(String id, int amountXof) async {
    final response = await _dio.post(
      '$_base/documents/$id/payments',
      data: {'amountXof': amountXof},
    );
    return EnterpriseDocument.fromJson(
      response.data['data']['document'] as Map<String, dynamic>,
    );
  }

  Future<EnterpriseDocument> cancel(String id) async {
    final response = await _dio.post('$_base/documents/$id/cancel');
    return EnterpriseDocument.fromJson(
      response.data['data']['document'] as Map<String, dynamic>,
    );
  }

  // ------------------------------------------------------------- financier

  Future<List<EnterpriseAccount>> listAccounts() async {
    final response = await _dio.get('$_base/accounts');
    return (response.data['data']['accounts'] as List<dynamic>)
        .map(
          (item) => EnterpriseAccount.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<EnterpriseAccount> createAccount({
    required String name,
    int initialAmount = 0,
  }) async {
    final response = await _dio.post(
      '$_base/accounts',
      data: {'name': name, 'initialAmount': initialAmount},
    );
    return EnterpriseAccount.fromJson(
      response.data['data']['account'] as Map<String, dynamic>,
    );
  }

  Future<void> deleteAccount(String id) async {
    await _dio.delete('$_base/accounts/$id');
  }

  /// Liste paginée + agrégats (`count`, `incomeXof`, `expenseXof`) renvoyés
  /// par le serveur pour les transactions filtrées.
  Future<
    ({
      List<EnterpriseTransaction> transactions,
      int count,
      int incomeXof,
      int expenseXof,
    })
  >
  listTransactions({String? type, String? accountId}) async {
    final response = await _dio.get(
      '$_base/transactions',
      queryParameters: {
        if (type != null && type.isNotEmpty) 'type': type,
        if (accountId != null && accountId.isNotEmpty) 'accountId': accountId,
      },
    );
    final data = response.data['data'] as Map<String, dynamic>;
    final summary = data['summary'] as Map<String, dynamic>? ?? const {};
    return (
      transactions: (data['transactions'] as List<dynamic>)
          .map(
            (item) =>
                EnterpriseTransaction.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      count: (summary['count'] as num?)?.toInt() ?? 0,
      incomeXof: (summary['incomeXof'] as num?)?.toInt() ?? 0,
      expenseXof: (summary['expenseXof'] as num?)?.toInt() ?? 0,
    );
  }

  Future<EnterpriseTransaction> createTransaction({
    required String accountId,
    required String type,
    required int amount,
    required String label,
    String category = '',
    String? occurredOn,
  }) async {
    final response = await _dio.post(
      '$_base/transactions',
      data: {
        'accountId': accountId,
        'type': type,
        'amount': amount,
        'label': label,
        if (category.isNotEmpty) 'category': category,
        if (occurredOn != null && occurredOn.isNotEmpty)
          'occurredOn': occurredOn,
      },
    );
    return EnterpriseTransaction.fromJson(
      response.data['data']['transaction'] as Map<String, dynamic>,
    );
  }

  Future<void> deleteTransaction(String id) async {
    await _dio.delete('$_base/transactions/$id');
  }

  Future<FinanceSummary> summary() async {
    final response = await _dio.get('$_base/finance/summary');
    return FinanceSummary.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }
}
