import '../../../services/api_client.dart';
import 'collaborator_models.dart';

class CollaboratorRepository {
  CollaboratorRepository._();
  static final instance = CollaboratorRepository._();

  final _dio = ApiClient.instance.dio;
  static const _base = '/enterprise/collaborators';

  /// Liste tous les collaborateurs de l'espace entreprise.
  Future<List<EnterpriseCollaborator>> listCollaborators() async {
    final response = await _dio.get(_base);
    final data = response.data['data'] as Map<String, dynamic>;
    final list = data['collaborators'] as List<dynamic>;
    return list
        .map(
          (item) =>
              EnterpriseCollaborator.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  /// Invite un nouveau collaborateur.
  Future<EnterpriseCollaborator> inviteCollaborator({
    required String name,
    required String email,
    required List<CollaboratorPermission> permissions,
  }) async {
    final response = await _dio.post(
      _base,
      data: {
        'name': name,
        'email': email,
        'permissions': permissions.map((p) => p.wireValue).toList(),
      },
    );
    return EnterpriseCollaborator.fromJson(
      response.data['data']['collaborator'] as Map<String, dynamic>,
    );
  }

  /// Accepte une invitation de collaborateur.
  Future<List<EnterpriseCollaborator>> myInvitations() async {
    final response = await _dio.get('/enterprise/invitations');
    final list = response.data['data']['invitations'] as List<dynamic>;
    return list
        .map(
          (item) =>
              EnterpriseCollaborator.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<EnterpriseCollaborator> acceptInvitation(String id) async {
    final response = await _dio.post('/enterprise/invitations/$id/accept');
    return EnterpriseCollaborator.fromJson(
      response.data['data']['invitation'] as Map<String, dynamic>,
    );
  }

  Future<EnterpriseCollaborator> declineInvitation(String id) async {
    final response = await _dio.post('/enterprise/invitations/$id/decline');
    return EnterpriseCollaborator.fromJson(
      response.data['data']['invitation'] as Map<String, dynamic>,
    );
  }

  /// Révoque un collaborateur.
  Future<void> revokeCollaborator(String collaboratorId) async {
    await _dio.delete('$_base/$collaboratorId');
  }

  /// Met à jour les permissions d'un collaborateur.
  Future<EnterpriseCollaborator> updateCollaboratorPermissions({
    required String collaboratorId,
    required List<CollaboratorPermission> permissions,
  }) async {
    final response = await _dio.patch(
      '$_base/$collaboratorId/permissions',
      data: {'permissions': permissions.map((e) => e.wireValue).toList()},
    );
    return EnterpriseCollaborator.fromJson(
      response.data['data']['collaborator'] as Map<String, dynamic>,
    );
  }
}
