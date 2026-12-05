import 'package:flutter/material.dart';

import 'collaborator_models.dart';
import 'collaborator_repository.dart';

class EnterpriseCollaboratorsScreen extends StatefulWidget {
  const EnterpriseCollaboratorsScreen({super.key});

  @override
  State<EnterpriseCollaboratorsScreen> createState() =>
      _EnterpriseCollaboratorsScreenState();
}

class _EnterpriseCollaboratorsScreenState
    extends State<EnterpriseCollaboratorsScreen> {
  final _repository = CollaboratorRepository.instance;
  late Future<List<EnterpriseCollaborator>> _items;
  bool _busy = false;
  bool get _en => Localizations.localeOf(context).languageCode == 'en';
  String tr(String fr, String en) => _en ? en : fr;

  @override
  void initState() {
    super.initState();
    _items = _repository.listCollaborators();
  }

  void _reload() => setState(() => _items = _repository.listCollaborators());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Collaborateurs', 'Collaborators'))),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _busy ? null : _invite,
      icon: const Icon(Icons.person_add_alt_1),
      label: Text(tr('Inviter', 'Invite')),
    ),
    body: FutureBuilder<List<EnterpriseCollaborator>>(
      future: _items,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) return _error(snapshot.error.toString());
        final items = snapshot.data ?? [];
        if (items.isEmpty) {
          return Center(
            child: Text(
              tr(
                'Aucun collaborateur pour le moment.',
                'No collaborators yet.',
              ),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      item.name.isEmpty ? '?' : item.name[0].toUpperCase(),
                    ),
                  ),
                  title: Text(item.name),
                  subtitle: Text(
                    '${item.email}\n${_status(item.status)} • ${item.permissions.map(_permissionName).join(', ')}',
                  ),
                  isThreeLine: true,
                  trailing: item.status == CollaboratorStatus.accepted
                      ? PopupMenuButton<String>(
                          onSelected: (action) => action == 'edit'
                              ? _editPermissions(item)
                              : _revoke(item),
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(
                                tr('Modifier les accès', 'Edit permissions'),
                              ),
                            ),
                            PopupMenuItem(
                              value: 'revoke',
                              child: Text(tr('Révoquer', 'Revoke')),
                            ),
                          ],
                        )
                      : IconButton(
                          tooltip: tr(
                            'Renvoyer l’invitation',
                            'Resend invitation',
                          ),
                          icon: const Icon(Icons.refresh),
                          onPressed: () => _invite(prefill: item),
                        ),
                ),
              );
            },
          ),
        );
      },
    ),
  );

  Widget _error(String error) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tr(
              'Impossible de charger les collaborateurs.',
              'Could not load collaborators.',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            error,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          TextButton(onPressed: _reload, child: Text(tr('Réessayer', 'Retry'))),
        ],
      ),
    ),
  );

  String _status(CollaboratorStatus value) => switch (value) {
    CollaboratorStatus.pending => tr(
      'Invitation en attente',
      'Invitation pending',
    ),
    CollaboratorStatus.accepted => tr('Actif', 'Active'),
    CollaboratorStatus.declined => tr('Refusée', 'Declined'),
    CollaboratorStatus.revoked => tr('Révoquée', 'Revoked'),
    CollaboratorStatus.expired => tr('Expirée', 'Expired'),
  };

  String _permissionName(CollaboratorPermission value) => switch (value) {
    CollaboratorPermission.viewFinances => tr(
      'Voir les finances',
      'View finances',
    ),
    CollaboratorPermission.addExpense => tr(
      'Ajouter des dépenses',
      'Add expenses',
    ),
    CollaboratorPermission.addIncome => tr('Ajouter des revenus', 'Add income'),
    CollaboratorPermission.createInvoice => tr(
      'Gérer les factures',
      'Manage invoices',
    ),
    CollaboratorPermission.viewTransactions => tr(
      'Voir les opérations',
      'View transactions',
    ),
    CollaboratorPermission.performOperations => tr(
      'Modifier les opérations',
      'Edit transactions',
    ),
    CollaboratorPermission.viewReports => tr(
      'Voir les rapports',
      'View reports',
    ),
    CollaboratorPermission.manageUsers => tr(
      'Gérer les collaborateurs',
      'Manage collaborators',
    ),
  };

  Future<void> _invite({EnterpriseCollaborator? prefill}) async {
    final name = TextEditingController(text: prefill?.name ?? '');
    final email = TextEditingController(text: prefill?.email ?? '');
    final selected = <CollaboratorPermission>{
      ...(prefill?.permissions ?? [CollaboratorPermission.viewFinances]),
    };
    final result =
        await showDialog<(String, String, List<CollaboratorPermission>)>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: Text(
                tr('Inviter un collaborateur', 'Invite a collaborator'),
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: name,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: tr('Nom', 'Name'),
                        ),
                      ),
                      TextField(
                        controller: email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: tr('Adresse e-mail', 'Email address'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          tr('Autorisations', 'Permissions'),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      ...CollaboratorPermission.values.map(
                        (permission) => CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: selected.contains(permission),
                          title: Text(_permissionName(permission)),
                          onChanged: (value) => setDialogState(() {
                            value == true
                                ? selected.add(permission)
                                : selected.remove(permission);
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(tr('Annuler', 'Cancel')),
                ),
                FilledButton(
                  onPressed: () {
                    if (name.text.trim().isEmpty ||
                        email.text.trim().isEmpty ||
                        selected.isEmpty) {
                      return;
                    }
                    Navigator.pop(dialogContext, (
                      name.text.trim(),
                      email.text.trim(),
                      selected.toList(),
                    ));
                  },
                  child: Text(tr('Envoyer', 'Send')),
                ),
              ],
            ),
          ),
        );
    if (result == null || !mounted) {
      name.dispose();
      email.dispose();
      return;
    }
    setState(() => _busy = true);
    try {
      await _repository.inviteCollaborator(
        name: result.$1,
        email: result.$2,
        permissions: result.$3,
      );
      _message(
        tr('Invitation envoyée par e-mail.', 'Invitation sent by email.'),
      );
      _reload();
    } catch (error) {
      _message(error.toString());
    } finally {
      name.dispose();
      email.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editPermissions(EnterpriseCollaborator item) async {
    final selected = <CollaboratorPermission>{...item.permissions};
    final result = await showDialog<List<CollaboratorPermission>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(tr('Autorisations', 'Permissions')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: CollaboratorPermission.values
                    .map(
                      (permission) => CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: selected.contains(permission),
                        title: Text(_permissionName(permission)),
                        onChanged: (value) => setDialogState(() {
                          if (value == true) {
                            selected.add(permission);
                          } else {
                            selected.remove(permission);
                          }
                        }),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('Annuler', 'Cancel')),
            ),
            FilledButton(
              onPressed: selected.isEmpty
                  ? null
                  : () => Navigator.pop(dialogContext, selected.toList()),
              child: Text(tr('Enregistrer', 'Save')),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    try {
      await _repository.updateCollaboratorPermissions(
        collaboratorId: item.id,
        permissions: result,
      );
      _message(tr('Autorisations mises à jour.', 'Permissions updated.'));
      _reload();
    } catch (error) {
      _message(error.toString());
    }
  }

  Future<void> _revoke(EnterpriseCollaborator item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Révoquer cet accès ?', 'Revoke this access?')),
        content: Text(
          tr(
            'Cette personne ne pourra plus accéder à l’espace entreprise.',
            'This person will lose access to the business space.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Annuler', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Révoquer', 'Revoke')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _repository.revokeCollaborator(item.id);
      _message(tr('Accès révoqué.', 'Access revoked.'));
      _reload();
    } catch (error) {
      _message(error.toString());
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}
