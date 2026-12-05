/// Rôle d'un collaborateur dans l'espace entreprise.
class CollaboratorRole {
  const CollaboratorRole({
    required this.id,
    required this.name,
    required this.permissions,
  });

  final String id;
  final String name;
  final List<String> permissions;

  factory CollaboratorRole.fromJson(Map<String, dynamic> json) =>
      CollaboratorRole(
        id: json['id'] as String,
        name: json['name'] as String,
        permissions:
            (json['permissions'] as List<dynamic>?)
                ?.map((e) => e as String)
                .toList() ??
            [],
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'permissions': permissions,
  };
}

/// Modèle représentant un collaborateur dans l'espace entreprise.
class EnterpriseCollaborator {
  const EnterpriseCollaborator({
    required this.id,
    required this.name,
    required this.email,
    required this.permissions,
    required this.status,
    required this.invitedAt,
    this.expiresAt,
    this.profileName,
    this.inviterName,
  });

  final String id;
  final String name;
  final String email;
  final List<CollaboratorPermission> permissions;
  final CollaboratorStatus status;
  final DateTime invitedAt;
  final DateTime? expiresAt;
  final String? profileName;
  final String? inviterName;

  factory EnterpriseCollaborator.fromJson(Map<String, dynamic> json) =>
      EnterpriseCollaborator(
        id: json['id'] as String,
        name: json['name'] as String,
        email: json['email'] as String,
        profileName: json['profileName'] as String?,
        inviterName: json['inviterName'] as String?,
        permissions:
            ((json['permissions'] as List<dynamic>?) ??
                    (json['permission'] == null
                        ? const []
                        : [json['permission']]))
                .map(
                  (value) => CollaboratorPermission.values.firstWhere(
                    (p) => p.wireValue == value,
                    orElse: () => CollaboratorPermission.viewFinances,
                  ),
                )
                .toSet()
                .toList(),
        status: CollaboratorStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => CollaboratorStatus.pending,
        ),
        invitedAt: DateTime.parse(json['invitedAt'] as String),
        expiresAt: json['expiresAt'] == null
            ? null
            : DateTime.tryParse(json['expiresAt'] as String),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'permissions': permissions.map((p) => p.wireValue).toList(),
    'status': status.toString().split('.').last,
    'invitedAt': invitedAt.toIso8601String(),
  };
}

/// Statut d'un collaborateur.
enum CollaboratorStatus { pending, accepted, declined, revoked, expired }

/// Niveau de permission pour les collaborateurs.
enum CollaboratorPermission {
  viewFinances,
  addExpense,
  addIncome,
  createInvoice,
  viewTransactions,
  performOperations,
  viewReports,
  manageUsers;

  String get wireValue => name;

  static final Map<CollaboratorPermission, String> _englishMap = {
    CollaboratorPermission.viewFinances: 'View finances',
    CollaboratorPermission.addExpense: 'Add expense',
    CollaboratorPermission.addIncome: 'Add income',
    CollaboratorPermission.createInvoice: 'Create invoice',
    CollaboratorPermission.viewTransactions: 'View transactions',
    CollaboratorPermission.performOperations: 'Perform operations',
    CollaboratorPermission.viewReports: 'View reports',
    CollaboratorPermission.manageUsers: 'Manage users',
  };

  String get arabic => _arabicMap[this] ?? 'Finances';
  String get english => _englishMap[this] ?? 'View finances';

  static final Map<CollaboratorPermission, String> _arabicMap = {
    CollaboratorPermission.viewFinances: 'Finances',
    CollaboratorPermission.addExpense: 'Ajouter dépense',
    CollaboratorPermission.addIncome: 'Ajouter revenu',
    CollaboratorPermission.createInvoice: 'Créer facture',
    CollaboratorPermission.viewTransactions: 'Voir transactions',
    CollaboratorPermission.performOperations: 'Opérations',
    CollaboratorPermission.viewReports: 'Rapports',
    CollaboratorPermission.manageUsers: 'Gérer utilisateurs',
  };
}
