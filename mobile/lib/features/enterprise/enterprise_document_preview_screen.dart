import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import 'enterprise_models.dart';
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

  /// --- Partage / PDF ---
  Future<void> _share() async {
    setState(() => _working = true);
    try {
      final font = await rootBundle.load('assets/fonts/Inter.ttf');
      final path = await EnterprisePdfService.saveFile(
        profile: widget.profile,
        document: _document,
        fontBytes: font.buffer.asUint8List(),
      );
      await Share.shareXFiles(
        [XFile(path)],
        subject: _document.number,
        text: _document.number,
      );
    } catch (_) {
      if (mounted) {
        _message(
          tr('Impossible de préparer le PDF.', 'Could not prepare the PDF.'),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// Générer et exporter un rapport financier PDF
  Future<void> _generateReport() async {
    setState(() => _working = true);
    try {
      final font = await rootBundle.load('assets/fonts/Inter.ttf');
      final bytes = await EnterpriseReportService.buildFinanceReport(
        profile: widget.profile,
        accounts: await EnterpriseRepository.instance.listAccounts(),
        transactions: await EnterpriseRepository.instance
            .listTransactions()
            .then((t) => t.transactions),
        summary: await EnterpriseRepository.instance.summary(),
        context: context,
      );
      final path = await EnterpriseReportService.saveFinanceReport(
        profile: widget.profile,
        document: _document,
        context: context,
      );
      await Share.shareXFiles(
        [XFile(path)],
        subject:
            tr('Rapport financier', 'Financial report') - _document.number,
        text:
            tr('Rapport financier', 'Financial report') - _document.number,
      );
    } catch (_) {
      if (mounted) {
        _message(
          tr('Impossible de générer le rapport.', 'Could not generate report.'),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// Exporter les données en CSV
  Future<void> _exportCSV() async {
    setState(() => _working = true);
    try {
      final transactions = await EnterpriseRepository.instance
          .listTransactions()
          .then((t) => t.transactions);
      final csv = EnterpriseReportService.exportFinanceCSV(
        transactions: transactions,
        summary: await EnterpriseRepository.instance.summary(),
      );
      await Share.share(
        csv,
        filename: '${_document.number}_rapport.csv',
      );
    } catch (_) {
      if (mounted) {
        _message(
          tr('Impossible d\\'exporter le CSV.', 'Could not export CSV.'),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// --- Actions document ---
  Future<void> _send() async {
    final ok = await _confirm(
      tr('Envoyer ce document ?', 'Issue this document?'),
      tr(
        'Après envoi, les coordonnées, les lignes et les calculs sont figés.',
        'After issuing, the details, items and calculations are locked.',
      ),
    );
    if (!ok) return;
    await _mutate(
      () async => _document = await EnterpriseRepository.instance.send(_document.id),
    );
  }

  Future<void> _pay() async {
    final controller = TextEditingController(
      text: '${_document.balanceDueXof}',
    );
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Enregistrer un paiement', 'Record a payment')),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: tr('Montant reçu (FCFA)', 'Amount received (FCFA)'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Annuler', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              int.tryParse(controller.text.replaceAll(' ', '')),
            ),
            child: Text(tr('Enregistrer', 'Save')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await _mutate(
      () async => _document = await EnterpriseRepository.instance.addPayment(
        _document.id,
        value,
      ),
    );
  }

  Future<void> _cancel() async {
    if (!await _confirm(
      tr('Annuler cette facture ?', 'Cancel this invoice?'),
      tr(
        'Elle restera dans l\\'historique avec le filigrane ANNULÉE.',
        'It will remain in history with a CANCELLED watermark.',
      ),
    )) {
      return;
    }
    await _mutate(
      () async => _document = await EnterpriseRepository.instance.cancel(_document.id),
    );
  }

  Future<void> _mutate(Future<void> Function() operation) async {
    setState(() => _working = true);
    try {
      await operation();
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            'Action impossible. Réessaie.',
            'Action failed. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<bool> _confirm(String title, String message) async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Retour', 'Back')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Confirmer', 'Confirm')),
          ],
        ],
      ),
    ) ?? false;
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// --- Rapports ---
  Widget _buildReportActions() {
    return Row(
      children: [
        Tooltip(
          message: tr('Générer un rapport PDF financier'),
          child: FilledButton.icon(
            onPressed: _working ? null : _generateReport,
            icon: const Icon(Icons.bar_chart_outlined),
            label: Text(tr('Rapport financier', 'Financial report')),
          ),
        ),
        Tooltip(
          message: tr('Exporter en CSV'),
          child: FilledButton.icon(
            onPressed: _working ? null : _exportCSV,
            icon: const Icon(Icons.grid_3x3_outlined),
            label: Text(tr('Exporter CSV', 'Export CSV')),
          ),
        ),
      ],
    );
  }

  /// --- Build ---
  @override
  Widget build(BuildContext context) {
    final lang = _english;
    final accent = _parseColor(widget.profile.accentColor);
    final isQuote = _document.documentType == 'quote';
    return Scaffold(
      appBar: AppBar(
        title: Text(_document.number),
        actions: [
          IconButton(
            onPressed: _working ? null : _share,
            tooltip: tr('Partager le PDF', 'Share PDF'),
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Informations document
          Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.profile.name,
                              style: TextStyle(
                                color: accent,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (widget.profile.address.isNotEmpty)
                              Text(widget.profile.address),
                            if (widget.profile.phone.isNotEmpty)
                              Text(widget.profile.phone),
                            if (widget.profile.email.isNotEmpty)
                              Text(widget.profile.email),
                            if (widget.profile.taxId.isNotEmpty)
                              Text('IFU ${widget.profile.taxId}'),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            isQuote
                                ? tr('DEVIS', 'QUOTE')
                                : tr('FACTURE', 'INVOICE'),
                            style: TextStyle(
                              color: accent,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            _document.number,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          _StatusLabel(status: _document.status, english: lang),
                        ],
                      ),
                    ],
                  ),
                  const Divider(height: 30),
                  Text(
                    tr('CLIENT', 'BILL TO'),
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    _document.client['name'] as String? ?? '',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if ((_document.client['address'] as String? ?? '').isNotEmpty)
                    Text(_document.client['address'] as String),
                  if ((_document.client['phone'] as String? ?? '').isNotEmpty)
                    Text(_document.client['phone'] as String),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _meta(
                          tr('Émission', 'Issued'),
                          _date(_document.issueDate, lang),
                        ),
                      ),
                      Expanded(
                        child: _meta(
                          isQuote
                              ? tr('Validité', 'Valid until')
                              : tr('Échéance', 'Due date'),
                          _date(
                            isQuote ? _document.validUntil : _document.dueDate,
                            lang,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  _lineHead(accent, lang),
                  ..._document.lines.map((line) => _linePreview(line, accent)),
                  const Divider(height: 24),
                  _amount(
                    tr('Sous-total', 'Subtotal'),
                    _money(_document.subtotalXof, lang),
                  ),
                  if (_document.discountsXof > 0)
                    _amount(
                      tr('Remises', 'Discounts'),
                      '- ${_money(_document.discountsXof, lang)}',
                    ),
                  if (_document.taxXof > 0)
                    _amount('TVA', _money(_document.taxXof, lang)),
                  _amount(
                    tr('TOTAL TTC', 'TOTAL'),
                    _money(_document.totalXof, lang),
                    bold: true,
                    color: accent,
                  ),
                  if (!isQuote && _document.paidXof > 0) ...[
                    _amount(
                      tr('Déjà payé', 'Already paid'),
                      _money(_document.paidXof, lang),
                    ),
                    _amount(
                      tr('Reste à payer', 'Balance due'),
                      _money(_document.balanceDueXof, lang),
                      bold: true,
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    EnterprisePdfService.amountInWords(
                      _document.totalXof,
                      english: lang,
                      isQuote: isQuote,
                    ),
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if ((_document.settings['acceptedPayments'] as List<dynamic>?
                              ? []
                          : []).isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      tr('MODES DE PAIEMENT', 'PAYMENT METHODS'),
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      (_document.settings['acceptedPayments'] as List<dynamic>)
                          .map(
                            (p) =>
                                '${p['type']} ${p['reference'] ?? ''}'.trim(),
                          )
                          .join(' · '),
                    ),
                  ],
                  if ((_document.settings['terms'] as String? ?? '')
                      .isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      tr('CONDITIONS', 'TERMS'),
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(_document.settings['terms'] as String),
                  ],
                  if ((_document.settings['notes'] as String? ?? '')
                      .isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      tr('NOTES', 'NOTES'),
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(_document.settings['notes'] as String),
                  ],
                  if (isQuote) ...[
                    const SizedBox(height: 30),
                    Container(
                      height: 75,
                      decoration: BoxDecoration(
                        border: Border(color: Colors.grey),
                      ),
                      padding: const EdgeInsets.all(8),
                      alignment: Alignment.bottomLeft,
                      child: Text(
                        tr(
                          'BON POUR ACCORD — Nom, date et signature',
                          'ACCEPTED — Name, date and signature',
                        ),
                      ),
                    ),
                  ],
                  if (_document.status == 'cancelled') ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Center(
                        child: Text(
                          tr('ANNULÉE', 'CANCELLED'),
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Center(
                    child: Text(
                      tr(
                        'Document généré avec My Budget',
                        'Document generated with My Budget',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_working) const LinearProgressIndicator(),
          // Actions : partage, rapport, CSV
          _buildReportActions(),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _working ? null : _share,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(
              tr('Générer et partager le PDF', 'Generate and share PDF'),
            ),
          ),
          if (_document.status == 'draft')
            OutlinedButton(
              onPressed: _working ? null : _send,
              child: Text(
                tr(
                  'Envoyer et verrouiller le document',
                  'Issue and lock document',
                ),
              ),
            ),
          if (!isQuote &&
              ['sent', 'overdue'].contains(_document.status)) ...[
            OutlinedButton(
              onPressed: _working ? null : _pay,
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

  Widget _meta(String label, String? value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label.toUpperCase(),
        style: const TextStyle(fontSize: 10, color: Colors.grey),
      ),
      Text(value ?? '—', style: const TextStyle(fontWeight: FontWeight.w600)),
    ],
  );
  Widget _lineHead(Color color, bool english) => Container(
    color: color.withValues(alpha: .10),
    padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 5),
    child: Row(
      children: [
        Expanded(
          flex: 5,
          child: Text(
            english ? 'DESCRIPTION' : 'DÉSIGNATION',
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
          ),
        ),
        Expanded(
          child: Text(
            english ? 'QTY' : 'QTÉ',
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
          ),
        ),
        Expanded(
          child: Text(
            english ? 'TOTAL' : 'TOTAL',
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
  Widget _linePreview(Map<String, dynamic> line, Color accent) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 5),
    child: Row(
      children: [
        Expanded(flex: 5, child: Text(line['description'] as String? ?? '')),
        Expanded(
          child: Text(
            _quantity(line['quantityMilli']),
            textAlign: TextAlign.right,
          ),
        ),
        Expanded(
          child: Text(
            _money(_num(line['taxableXof']), _english),
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
  Widget _amount(
    String label,
    String value, {
    bool bold = false,
    Color? color,
  }) => Padding(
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
          value,
          style: TextStyle(
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            color: color,
          ),
        ),
      ],
    ),
  );
  String _date(String value, bool english) {
    if (value == null) return '—';
    final date = DateTime.tryParse(value);
    return date == null
        ? value
        : DateFormat(
            english ? 'MMM d, y' : 'dd/MM/yyyy',
            english ? 'en_US' : 'fr_FR',
          ).format(date);
  }

  String _money(int amount, bool english) =>
      '${amount.toString().replaceAllMapped(RegExp(r'\\B(?=(\\d{3})+(?!\\d))'), (_) => english ? ',' : ' ')} FCFA';
  int _num(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  String _quantity(dynamic value) {
    final n = _num(value);
    return '${n ~/ 1000}${n % 1000 == 0 ? '' : '.${(n % 1000).toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '')}'}';
  }

  Color _parseColor(String value) => Color(
    int.tryParse('FF${value.replaceFirst('#', '')}', radix: 16) ?? 0xff176b5b,
  );
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.status, required this.english});
  final String status;
  final bool english;
  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'paid' => (english ? 'PAID' : 'PAYÉE', Colors.green),
      'overdue' => (english ? 'OVERDUE' : 'EN RETARD', Colors.red),
      'cancelled' => (english ? 'CANCELLED' : 'ANNULÉE', Colors.red),
      'draft' => (english ? 'DRAFT' : 'BROUILLON', Colors.grey),
      _ => (english ? 'SENT' : 'ENVOYÉE', Colors.blueGrey),
    };
    return Container(
      margin: const EdgeInsets.only(top: 7),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}