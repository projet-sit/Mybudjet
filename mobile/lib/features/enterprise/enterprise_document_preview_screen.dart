import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import 'enterprise_models.dart';
import 'enterprise_pdf_service.dart';
import 'enterprise_repository.dart';
import 'enterprise_report_service.dart';

class EnterpriseDocumentPreviewScreen extends StatefulWidget {
  const EnterpriseDocumentPreviewScreen({
    super.key,
    required this.document,
    required this.profile,
  });
  final EnterpriseDocument document;
  final EnterpriseProfile profile;

  @override
  State<EnterpriseDocumentPreviewScreen> createState() =>
      _EnterpriseDocumentPreviewScreenState();
}

class _EnterpriseDocumentPreviewScreenState
    extends State<EnterpriseDocumentPreviewScreen> {
  late EnterpriseDocument _document = widget.document;
  bool _working = false;
  bool get _english => widget.profile.language == 'en';
  String tr(String fr, String en) => _english ? en : fr;
  String money(int amount) =>
      '${NumberFormat('#,##0', _english ? 'en_US' : 'fr_FR').format(amount)} ${widget.profile.currency}';

  @override
  Widget build(BuildContext context) {
    final accent = _color(widget.profile.accentColor);
    final isQuote = _document.documentType == 'quote';
    return Scaffold(
      appBar: AppBar(
        title: Text(_document.number),
        actions: [
          IconButton(
            onPressed: _working ? null : _sharePdf,
            tooltip: tr('Partager PDF', 'Share PDF'),
            icon: const Icon(Icons.share_outlined),
          ),
          PopupMenuButton<String>(
            onSelected: (value) =>
                value == 'pdf' ? _exportReportPdf() : _exportCsv(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'pdf',
                child: Text(
                  tr('Rapport financier PDF', 'Financial report PDF'),
                ),
              ),
              PopupMenuItem(
                value: 'csv',
                child: Text(
                  tr(
                    'Exporter les transactions CSV',
                    'Export transactions CSV',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.profile.name,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (widget.profile.address.isNotEmpty)
                    Text(widget.profile.address),
                  if (widget.profile.phone.isNotEmpty)
                    Text(widget.profile.phone),
                  if (widget.profile.email.isNotEmpty)
                    Text(widget.profile.email),
                  const Divider(height: 28),
                  Text(
                    tr(
                      isQuote ? 'DEVIS' : 'FACTURE',
                      isQuote ? 'QUOTE' : 'INVOICE',
                    ),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${_document.number} · ${_document.status.toUpperCase()}',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    tr('Client', 'Client'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(_document.client['name'] as String? ?? '—'),
                  if ((_document.client['address'] as String? ?? '').isNotEmpty)
                    Text(_document.client['address'] as String),
                  const SizedBox(height: 12),
                  Text('${tr('Émis le', 'Issued')}: ${_document.issueDate}'),
                  if (_document.dueDate != null)
                    Text('${tr('Échéance', 'Due date')}: ${_document.dueDate}'),
                  const Divider(height: 28),
                  for (final line in _document.lines)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(line['description'] as String? ?? ''),
                      subtitle: Text('x${line['quantityMilli'] ?? 1000}'),
                      trailing: Text(money(_int(line['taxableXof']))),
                    ),
                  const Divider(height: 20),
                  _amount(tr('Sous-total', 'Subtotal'), _document.subtotalXof),
                  if (_document.discountsXof > 0)
                    _amount(
                      tr('Remises', 'Discounts'),
                      -_document.discountsXof,
                    ),
                  if (_document.taxXof > 0) _amount('TVA', _document.taxXof),
                  _amount(tr('Total', 'Total'), _document.totalXof, bold: true),
                  if (!isQuote && _document.paidXof > 0)
                    _amount(tr('Déjà payé', 'Paid'), _document.paidXof),
                  if (!isQuote && _document.balanceDueXof > 0)
                    _amount(
                      tr('Reste à payer', 'Balance due'),
                      _document.balanceDueXof,
                      bold: true,
                    ),
                ],
              ),
            ),
          ),
          if (_working) const LinearProgressIndicator(),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _working ? null : _sharePdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(
              tr('Générer et partager le PDF', 'Generate and share PDF'),
            ),
          ),
          if (_document.status == 'draft')
            OutlinedButton(
              onPressed: _working ? null : _send,
              child: Text(tr('Émettre et verrouiller', 'Issue and lock')),
            ),
          if (!isQuote && ['sent', 'overdue'].contains(_document.status)) ...[
            OutlinedButton(
              onPressed: _working ? null : _recordPayment,
              child: Text(tr('Enregistrer un paiement', 'Record payment')),
            ),
            TextButton(
              onPressed: _working ? null : _cancel,
              child: Text(tr('Annuler la facture', 'Cancel invoice')),
            ),
          ],
        ],
      ),
    );
  }

  Widget _amount(String label, int amount, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        Text(
          money(amount),
          style: TextStyle(
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    ),
  );

  Future<void> _sharePdf() async {
    await _work(() async {
      final font = await rootBundle.load('assets/fonts/Inter.ttf');
      final path = await EnterprisePdfService.saveFile(
        profile: widget.profile,
        document: _document,
        fontBytes: font.buffer.asUint8List(),
      );
      await Share.shareXFiles([XFile(path)], subject: _document.number);
    });
  }

  Future<void> _exportReportPdf() async {
    await _work(() async {
      final accounts = await EnterpriseRepository.instance.listAccounts();
      final result = await EnterpriseRepository.instance.listTransactions();
      final summary = await EnterpriseRepository.instance.summary();
      final path = await EnterpriseReportService.saveFinanceReport(
        profile: widget.profile,
        accounts: accounts,
        transactions: result.transactions,
        summary: summary,
      );
      await Share.shareXFiles([
        XFile(path),
      ], subject: tr('Rapport financier', 'Financial report'));
    });
  }

  Future<void> _exportCsv() async {
    await _work(() async {
      final result = await EnterpriseRepository.instance.listTransactions();
      final summary = await EnterpriseRepository.instance.summary();
      final csv = EnterpriseReportService.exportFinanceCSV(
        transactions: result.transactions,
        summary: summary,
      );
      await Share.share(csv, subject: 'MyBudget Enterprise CSV');
    });
  }

  Future<void> _send() async {
    if (!await _confirm(tr('Émettre ce document ?', 'Issue this document?'))) {
      return;
    }
    await _work(
      () async =>
          _document = await EnterpriseRepository.instance.send(_document.id),
    );
  }

  Future<void> _recordPayment() async {
    final controller = TextEditingController(
      text: '${_document.balanceDueXof}',
    );
    final amount = await showDialog<int>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(tr('Enregistrer un paiement', 'Record a payment')),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: tr('Montant reçu (XOF)', 'Amount received (XOF)'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(tr('Annuler', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialog,
              int.tryParse(controller.text.replaceAll(RegExp(r'\s'), '')),
            ),
            child: Text(tr('Enregistrer', 'Save')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (amount == null || amount <= 0 || amount > _document.balanceDueXof) {
      return;
    }
    await _work(
      () async => _document = await EnterpriseRepository.instance.addPayment(
        _document.id,
        amount,
      ),
    );
  }

  Future<void> _cancel() async {
    if (!await _confirm(
      tr('Annuler cette facture ?', 'Cancel this invoice?'),
    )) {
      return;
    }
    await _work(
      () async =>
          _document = await EnterpriseRepository.instance.cancel(_document.id),
    );
  }

  Future<bool> _confirm(String title) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Text(
            tr(
              'Cette action sera enregistrée dans le document.',
              'This action will be saved to the document.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(tr('Retour', 'Back')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(tr('Confirmer', 'Confirm')),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _work(Future<void> Function() action) async {
    setState(() => _working = true);
    try {
      await action();
    } catch (error) {
      if (mounted) _message(error.toString());
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));
  int _int(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  Color _color(String value) {
    final hex = value.replaceFirst('#', '');
    final parsed = int.tryParse(hex, radix: 16);
    return Color(0xFF000000 | (parsed ?? 0x176B5B));
  }
}
