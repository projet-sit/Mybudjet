import 'package:flutter/material.dart';

import 'enterprise_document_editor_screen.dart';
import 'enterprise_document_preview_screen.dart';
import 'enterprise_models.dart';
import 'enterprise_profile_screen.dart';
import 'enterprise_repository.dart';

class EnterpriseDocumentsScreen extends StatefulWidget {
  const EnterpriseDocumentsScreen({super.key});

  @override
  State<EnterpriseDocumentsScreen> createState() =>
      _EnterpriseDocumentsScreenState();
}

class _EnterpriseDocumentsScreenState extends State<EnterpriseDocumentsScreen> {
  EnterpriseProfile? _profile;
  List<EnterpriseDocument> _documents = [];
  bool _loading = true;
  bool get _english => Localizations.localeOf(context).languageCode == 'en';
  String tr(String fr, String en) => _english ? en : fr;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final profile = await EnterpriseRepository.instance.getProfile();
      final documents = profile == null
          ? <EnterpriseDocument>[]
          : await EnterpriseRepository.instance.listDocuments();
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _documents = documents;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _profileEditor() async {
    final result = await Navigator.of(context).push<EnterpriseProfile>(
      MaterialPageRoute(builder: (_) => const EnterpriseProfileScreen()),
    );
    if (result != null) await _load();
  }

  Future<void> _create(String type) async {
    final profile = _profile;
    if (profile == null) {
      await _profileEditor();
      return;
    }
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EnterpriseDocumentEditorScreen(
          documentType: type,
          profile: profile,
        ),
      ),
    );
    if (created == true || mounted) await _load();
  }

  Future<void> _open(EnterpriseDocument document) async {
    final profile = _profile;
    if (profile == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EnterpriseDocumentPreviewScreen(
          document: document,
          profile: profile,
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Espace Entreprise', 'Business documents')),
        actions: [
          IconButton(
            onPressed: _profileEditor,
            tooltip: tr('Profil entreprise', 'Business profile'),
            icon: const Icon(Icons.business_outlined),
          ),
        ],
      ),
      floatingActionButton: _profile == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _newDocumentMenu(),
              icon: const Icon(Icons.add),
              label: Text(tr('Nouveau document', 'New document')),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _profile == null
          ? _setup(scheme)
          : RefreshIndicator(
              onRefresh: _load,
              child: _documents.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 90),
                        Icon(
                          Icons.description_outlined,
                          size: 52,
                          color: scheme.primary,
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: Text(
                            tr(
                              'Aucun devis ou facture',
                              'No quotes or invoices yet',
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: Text(
                            tr(
                              'Crée ton premier document professionnel.',
                              'Create your first business document.',
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                      itemCount: _documents.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) =>
                          _documentTile(_documents[index], scheme),
                    ),
            ),
    );
  }

  Widget _setup(ColorScheme scheme) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.business_center_outlined, size: 54, color: scheme.primary),
          const SizedBox(height: 16),
          Text(
            tr('Prépare tes devis et factures', 'Create quotes and invoices'),
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            tr(
              'Ajoute les coordonnées de ton entreprise pour personnaliser tes documents.',
              'Add your business details to personalize your documents.',
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _profileEditor,
            icon: const Icon(Icons.settings_outlined),
            label: Text(
              tr('Configurer mon entreprise', 'Set up business profile'),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _documentTile(EnterpriseDocument doc, ColorScheme scheme) {
    final color = switch (doc.status) {
      'paid' => Colors.green,
      'overdue' || 'cancelled' => scheme.error,
      'draft' => scheme.outline,
      _ => scheme.primary,
    };
    final isQuote = doc.documentType == 'quote';
    return Card(
      child: ListTile(
        onTap: () => _open(doc),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: .12),
          child: Icon(
            isQuote
                ? Icons.request_quote_outlined
                : Icons.receipt_long_outlined,
            color: color,
          ),
        ),
        title: Text(
          '${doc.number} · ${doc.client['name'] ?? ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${tr(isQuote ? 'Devis' : 'Facture', isQuote ? 'Quote' : 'Invoice')} · ${doc.status.toUpperCase()} · ${doc.issueDate}',
        ),
        trailing: Text(
          '${doc.totalXof.toString()} FCFA',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Future<void> _newDocumentMenu() async {
    final type = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.request_quote_outlined),
              title: Text(tr('Créer un devis', 'Create a quote')),
              onTap: () => Navigator.pop(context, 'quote'),
            ),
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(tr('Créer une facture', 'Create an invoice')),
              onTap: () => Navigator.pop(context, 'invoice'),
            ),
          ],
        ),
      ),
    );
    if (type != null) await _create(type);
  }
}
