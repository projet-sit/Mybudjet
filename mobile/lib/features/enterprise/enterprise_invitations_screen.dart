import 'package:flutter/material.dart';

import 'collaborator_models.dart';
import 'collaborator_repository.dart';

class EnterpriseInvitationsScreen extends StatefulWidget {
  const EnterpriseInvitationsScreen({super.key});

  @override
  State<EnterpriseInvitationsScreen> createState() =>
      _EnterpriseInvitationsScreenState();
}

class _EnterpriseInvitationsScreenState
    extends State<EnterpriseInvitationsScreen> {
  final _repository = CollaboratorRepository.instance;
  late Future<List<EnterpriseCollaborator>> _items;
  bool _busy = false;
  bool get _en => Localizations.localeOf(context).languageCode == 'en';
  String tr(String fr, String en) => _en ? en : fr;

  @override
  void initState() {
    super.initState();
    _items = _repository.myInvitations();
  }

  void _reload() => setState(() => _items = _repository.myInvitations());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Mes invitations', 'My invitations'))),
    body: FutureBuilder<List<EnterpriseCollaborator>>(
      future: _items,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr(
                    'Impossible de charger les invitations.',
                    'Could not load invitations.',
                  ),
                ),
                TextButton(
                  onPressed: _reload,
                  child: Text(tr('Réessayer', 'Retry')),
                ),
              ],
            ),
          );
        }
        final invitations = snapshot.data ?? [];
        if (invitations.isEmpty) {
          return Center(
            child: Text(
              tr('Aucune invitation en attente.', 'No pending invitations.'),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: invitations.length,
            itemBuilder: (context, index) {
              final invite = invitations[index];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.business_outlined),
                        title: Text(
                          invite.profileName ??
                              tr('Espace entreprise', 'Business space'),
                        ),
                        subtitle: Text(
                          '${tr('Invité(e) par', 'Invited by')} ${invite.inviterName ?? tr('un administrateur', 'an administrator')}\n${invite.permissions.join(', ')}',
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => _respond(invite, false),
                            child: Text(tr('Refuser', 'Decline')),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: _busy
                                ? null
                                : () => _respond(invite, true),
                            child: Text(tr('Accepter', 'Accept')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    ),
  );

  Future<void> _respond(EnterpriseCollaborator item, bool accept) async {
    setState(() => _busy = true);
    try {
      if (accept) {
        await _repository.acceptInvitation(item.id);
      } else {
        await _repository.declineInvitation(item.id);
      }
      if (accept && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Invitation acceptée. Choisis ensuite cet espace depuis le sélecteur.',
                'Invitation accepted. Select this space from the space switcher.',
              ),
            ),
          ),
        );
      }
      _reload();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
