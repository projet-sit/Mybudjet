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
}
