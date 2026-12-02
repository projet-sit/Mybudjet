import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'enterprise_models.dart';
import 'enterprise_repository.dart';
import 'enterprise_document_preview_screen.dart';

class EnterpriseDocumentEditorScreen extends StatefulWidget {
  const EnterpriseDocumentEditorScreen({
    super.key,
    required this.documentType,
    required this.profile,
  });
  final String documentType;
  final EnterpriseProfile profile;

  @override
  State<EnterpriseDocumentEditorScreen> createState() =>
      _EnterpriseDocumentEditorScreenState();
}

class _EnterpriseDocumentEditorScreenState
    extends State<EnterpriseDocumentEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _clientName = TextEditingController();
  final _clientAddress = TextEditingController();
  final _clientPhone = TextEditingController();
  final _clientEmail = TextEditingController();
  final _clientTax = TextEditingController();
  final _notes = TextEditingController();
  final _terms = TextEditingController();
  final _legal = TextEditingController();
  final _vat = TextEditingController(text: '0');
  final _issue = TextEditingController(
    text: DateFormat('yyyy-MM-dd').format(DateTime.now()),
  );
  late final TextEditingController _secondaryDate;
  final List<_LineFields> _lines = [_LineFields()];
  bool _saving = false;
  bool get _quote => widget.documentType == 'quote';
  bool get _english => widget.profile.language == 'en';
  String tr(String fr, String en) => _english ? en : fr;

  @override
  void initState() {
    super.initState();
    _secondaryDate = TextEditingController(
      text: DateFormat(
        'yyyy-MM-dd',
      ).format(DateTime.now().add(const Duration(days: 30))),
    );
  }

  @override
  void dispose() {
    for (final controller in [
      _clientName,
      _clientAddress,
      _clientPhone,
      _clientEmail,
      _clientTax,
      _notes,
      _terms,
      _legal,
      _vat,
      _issue,
      _secondaryDate,
    ]) {
      controller.dispose();
    }
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final body = <String, dynamic>{
      'documentType': widget.documentType,
      'issueDate': _issue.text.trim(),
      if (_quote)
        'validUntil': _secondaryDate.text.trim()
      else
        'dueDate': _secondaryDate.text.trim(),
      'client': {
        'name': _clientName.text.trim(),
        'address': _clientAddress.text.trim(),
        'phone': _clientPhone.text.trim(),
        'email': _clientEmail.text.trim(),
        'taxId': _clientTax.text.trim(),
      },
      'lines': [
        for (final line in _lines)
          {
            'description': line.description.text.trim(),
            'quantity': line.quantity.text.trim().replaceAll(',', '.'),
            'unitPrice':
                int.tryParse(line.unitPrice.text.replaceAll(' ', '')) ?? 0,
            'discount':
                int.tryParse(line.discount.text.replaceAll(' ', '')) ?? 0,
          },
      ],
      'taxBps': (int.tryParse(_vat.text) ?? 0) * 100,
      'notes': _notes.text.trim(),
      'terms': _terms.text.trim(),
      'legalNotice': _legal.text.trim(),
      'paymentTermsDays': 30,
    };
    try {
      final doc = await EnterpriseRepository.instance.createDocument(body);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => EnterpriseDocumentPreviewScreen(
            document: doc,
            profile: widget.profile,
          ),
        ),
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            'Création impossible. Vérifie les champs et réessaie.',
            'Could not create this document. Check the fields and try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String value) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(value)));

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _quote
              ? tr('Nouveau devis', 'New quote')
              : tr('Nouvelle facture', 'New invoice'),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              tr('Dates', 'Dates'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Row(
              children: [
                Expanded(
                  child: _input(
                    _issue,
                    tr(
                      'Date d’émission (AAAA-MM-JJ)',
                      'Issue date (YYYY-MM-DD)',
                    ),
                    required: true,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _input(
                    _secondaryDate,
                    _quote
                        ? tr('Valide jusqu’au', 'Valid until')
                        : tr('Échéance', 'Due date'),
                    required: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              tr('Client', 'Customer'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            _input(
              _clientName,
              tr('Nom du client *', 'Customer name *'),
              required: true,
            ),
            _input(_clientAddress, tr('Adresse', 'Address'), lines: 2),
            Row(
              children: [
                Expanded(child: _input(_clientPhone, tr('Téléphone', 'Phone'))),
                const SizedBox(width: 10),
                Expanded(child: _input(_clientEmail, 'E-mail')),
              ],
            ),
            _input(_clientTax, 'IFU'),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  tr('Lignes', 'Items'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                TextButton.icon(
                  onPressed: _lines.length >= 50
                      ? null
                      : () => setState(() => _lines.add(_LineFields())),
                  icon: const Icon(Icons.add),
                  label: Text(tr('Ajouter', 'Add')),
                ),
              ],
            ),
            ...List.generate(_lines.length, (i) => _lineCard(i, color)),
            const SizedBox(height: 12),
            _input(
              _vat,
              tr('TVA (%) — 0 à 100', 'VAT (%) — 0 to 100'),
              keyboard: TextInputType.number,
              required: true,
              validator: (value) {
                final parsed = int.tryParse(value ?? '');
                return parsed == null || parsed < 0 || parsed > 100
                    ? tr('Entre 0 et 100', 'Enter a value from 0 to 100')
                    : null;
              },
            ),
            _input(_terms, tr('Conditions', 'Terms'), lines: 3),
            _input(_notes, tr('Notes', 'Notes'), lines: 3),
            _input(_legal, tr('Mentions légales', 'Legal notice'), lines: 2),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined),
              label: Text(tr('Créer et prévisualiser', 'Create and preview')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lineCard(int index, ColorScheme scheme) {
    final line = _lines[index];
    return Card(
      color: scheme.surfaceContainerLow,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${tr('Ligne', 'Item')} ${index + 1}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (_lines.length > 1)
                  IconButton(
                    onPressed: () => setState(() {
                      _lines.removeAt(index).dispose();
                    }),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            _input(
              line.description,
              tr('Désignation *', 'Description *'),
              required: true,
              lines: 2,
            ),
            Row(
              children: [
                Expanded(
                  child: _input(
                    line.quantity,
                    tr('Quantité', 'Quantity'),
                    required: true,
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _input(
                    line.unitPrice,
                    tr('Prix unitaire FCFA', 'Unit price FCFA'),
                    required: true,
                    keyboard: TextInputType.number,
                  ),
                ),
              ],
            ),
            _input(
              line.discount,
              tr('Remise ligne (FCFA)', 'Item discount (FCFA)'),
              keyboard: TextInputType.number,
            ),
          ],
        ),
      ),
    );
  }

  Widget _input(
    TextEditingController controller,
    String label, {
    bool required = false,
    int lines = 1,
    TextInputType? keyboard,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: controller,
      maxLines: lines,
      keyboardType: keyboard,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator:
          validator ??
          (required
              ? (value) => value == null || value.trim().isEmpty
                    ? tr('Champ obligatoire', 'Required field')
                    : null
              : null),
    ),
  );
}

class _LineFields {
  final description = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final unitPrice = TextEditingController(text: '0');
  final discount = TextEditingController(text: '0');
  void dispose() {
    description.dispose();
    quantity.dispose();
    unitPrice.dispose();
    discount.dispose();
  }
}
