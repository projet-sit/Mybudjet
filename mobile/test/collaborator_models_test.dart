import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/features/enterprise/collaborator_models.dart';

void main() {
  test(
    'collaborator model reads the permission array and stable API values',
    () {
      final collaborator = EnterpriseCollaborator.fromJson({
        'id': '00000000-0000-4000-8000-000000000001',
        'name': 'Awa',
        'email': 'awa@example.test',
        'permissions': ['viewFinances', 'manageUsers'],
        'status': 'accepted',
        'invitedAt': '2026-12-01T00:00:00.000Z',
        'profileName': 'Atelier Awa',
        'inviterName': 'Ulrich',
      });

      expect(collaborator.permissions, [
        CollaboratorPermission.viewFinances,
        CollaboratorPermission.manageUsers,
      ]);
      expect(collaborator.status, CollaboratorStatus.accepted);
      expect(collaborator.profileName, 'Atelier Awa');
      expect(collaborator.inviterName, 'Ulrich');
      expect(collaborator.toJson()['permissions'], [
        'viewFinances',
        'manageUsers',
      ]);
    },
  );

  test('legacy single-permission payload remains readable', () {
    final collaborator = EnterpriseCollaborator.fromJson({
      'id': '00000000-0000-4000-8000-000000000002',
      'name': 'Awa',
      'email': 'awa@example.test',
      'permission': 'addExpense',
      'status': 'pending',
      'invitedAt': '2026-12-01T00:00:00.000Z',
    });
    expect(collaborator.permissions, [CollaboratorPermission.addExpense]);
  });
}
