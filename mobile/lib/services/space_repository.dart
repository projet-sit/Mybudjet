import '../../../services/api_client.dart';

/// Espaces de l'utilisateur côté serveur : dernier espace utilisé,
/// état de l'espace entreprise (configuration, essai 14 jours).
class SpacesState {
  const SpacesState({required this.lastSpace, required this.spaces});

  final String? lastSpace;
  final List<Map<String, dynamic>> spaces;

  factory SpacesState.fromJson(Map<String, dynamic> json) => SpacesState(
    lastSpace: json['lastSpace'] as String?,
    spaces: (json['spaces'] as List<dynamic>? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList(),
  );

  Map<String, dynamic>? space(String type) {
    for (final space in spaces) {
      if (space['type'] == type) return space;
    }
    return null;
  }

  bool get isEnterpriseConfigured => space('enterprise')?['configured'] == true;
}

/// Appels API des espaces (personnel / entreprise).
class SpaceRepository {
  SpaceRepository._();
  static final instance = SpaceRepository._();

  final _dio = ApiClient.instance.dio;
  static const _base = '/spaces';

  Future<SpacesState> fetch() async {
    final response = await _dio.get(_base);
    return SpacesState.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  /// Persiste le choix d'espace côté serveur (retrouvé sur un nouvel appareil).
  Future<SpacesState> select(String space) async {
    final response = await _dio.post('$_base/select', data: {'space': space});
    return SpacesState.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }
}
