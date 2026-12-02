import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'enterprise_models.dart';

class EnterprisePdfService {
  EnterprisePdfService._();

  static Future<List<int>> buildBytes({
    required EnterpriseProfile profile,
    required EnterpriseDocument document,
    required List<int> fontBytes,
  }) async {
    final frozen = document.snapshot;
    final company =
        frozen?['company'] as Map<String, dynamic>? ?? profile.toJson();
    final client =
        frozen?['client'] as Map<String, dynamic>? ?? document.client;
    final lines = ((frozen?['lines'] as List<dynamic>?) ?? document.lines);
    final settings =
        frozen?['settings'] as Map<String, dynamic>? ?? document.settings;
    final totals =
        frozen?['totals'] as Map<String, dynamic>? ??
        {
          'subtotalXof': document.subtotalXof,
          'discountsXof': document.discountsXof,
          'taxXof': document.taxXof,
          'totalXof': document.totalXof,
        };
    final lang = (settings['language'] as String? ?? profile.language) == 'en';
    final template = settings['template'] as String? ?? profile.template;
    final accent = template == 'classic'
        ? PdfColors.black
        : _pdfColor(settings['accentColor'] as String? ?? profile.accentColor);
    final embeddedFont = ByteData.sublistView(Uint8List.fromList(fontBytes));
    final baseFont = pw.Font.ttf(embeddedFont);
    final theme = pw.ThemeData.withFont(base: baseFont, bold: baseFont);
    final documentPdf = pw.Document(theme: theme, compress: true);
    final isQuote = document.documentType == 'quote';
    final pageMargin = const pw.EdgeInsets.fromLTRB(
      42.5,
      42.5,
      42.5,
      45,
    ); // 15 mm
    final title = _translate(
      lang,
      isQuote ? 'DEVIS' : 'FACTURE',
      'QUOTE',
      'INVOICE',
    );
    final statusText = _status(lang, document.status);
    final statusColor = _statusColor(document.status);
    final logo = _loadLogo(company['logoData'] as String?);
    final currency =
        (settings['currency'] as String? ?? profile.currency) == 'XAF'
        ? 'FCFA (XAF)'
        : 'FCFA';
    final lineHeader = [
      _translate(lang, 'Désignation', 'Désignation', 'Description'),
      _translate(lang, 'Qté', 'Qté', 'Qty'),
      _translate(lang, 'Prix unit.', 'Prix unit.', 'Unit price'),
      _translate(lang, 'Remise', 'Remise', 'Discount'),
      'TVA',
      _translate(lang, 'Total', 'Total', 'Total'),
    ];

    documentPdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: pageMargin,
          theme: theme,
          buildBackground:
              document.status == 'draft' || document.status == 'cancelled'
              ? (context) => pw.FullPage(
                  ignoreMargins: true,
                  child: pw.Center(
                    child: pw.Transform.rotate(
                      angle: -0.55,
                      child: pw.Opacity(
                        opacity: .12,
                        child: pw.Text(
                          document.status == 'draft'
                              ? _translate(
                                  lang,
                                  'BROUILLON',
                                  'BROUILLON',
                                  'DRAFT',
                                )
                              : _translate(
                                  lang,
                                  'ANNULÉE',
                                  'ANNULÉE',
                                  'CANCELLED',
                                ),
                          style: pw.TextStyle(
                            fontSize: 18,
                            fontWeight: pw.FontWeight.bold,
                            color: document.status == 'draft'
                                ? PdfColors.grey600
                                : PdfColors.red700,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        ),
        maxPages: 100,
        header: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 7),
          decoration: pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: accent, width: 1.3)),
          ),
          child: pw.Row(
            children: [
              if (logo != null)
                pw.Container(
                  width: 25,
                  height: 25,
                  margin: const pw.EdgeInsets.only(right: 8),
                  child: pw.Image(logo, fit: pw.BoxFit.contain),
                ),
              pw.Expanded(
                child: pw.Text(
                  company['name'] as String? ?? 'My Budget',
                  style: pw.TextStyle(
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                    color: accent,
                  ),
                  maxLines: 1,
                ),
              ),
              pw.Text(document.number, style: const pw.TextStyle(fontSize: 8)),
            ],
          ),
        ),
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 7),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey400, width: .5),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              if ((settings['showBranding'] as bool? ?? true))
                pw.Text(
                  'Document généré avec My Budget',
                  style: const pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey700,
                  ),
                )
              else
                pw.SizedBox(),
              pw.Text(
                '${_translate(lang, 'Page', 'Page', 'Page')} ${context.pageNumber} / ${context.pagesCount}',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey700,
                ),
              ),
            ],
          ),
        ),
        build: (context) => [
          pw.SizedBox(height: 12),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: _companyBlock(company, logo, accent)),
              pw.SizedBox(width: 18),
              pw.SizedBox(
                width: 175,
                child: _documentTitle(
                  title,
                  document,
                  lang,
                  statusText,
                  statusColor,
                  accent,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 19),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: _partyBlock(
                  _translate(lang, 'FACTURÉ À', 'FACTURÉ À', 'BILL TO'),
                  client,
                ),
              ),
              pw.SizedBox(width: 22),
              pw.Expanded(child: _metaBlock(document, lang)),
            ],
          ),
          pw.SizedBox(height: 20),
          pw.Table(
            columnWidths: const {
              0: pw.FlexColumnWidth(3.4),
              1: pw.FixedColumnWidth(38),
              2: pw.FixedColumnWidth(75),
              3: pw.FixedColumnWidth(58),
              4: pw.FixedColumnWidth(39),
              5: pw.FixedColumnWidth(79),
            },
            border: pw.TableBorder(
              bottom: pw.BorderSide(color: accent, width: 1),
            ),
            children: [
              pw.TableRow(
                repeat: true,
                decoration: pw.BoxDecoration(
                  color: template == 'minimal' ? null : _tint(accent, .10),
                ),
                children: [
                  for (var i = 0; i < lineHeader.length; i++)
                    _cell(lineHeader[i], bold: true, right: i > 0, fontSize: 8),
                ],
              ),
              for (var i = 0; i < lines.length; i++)
                _lineRow(
                  Map<String, dynamic>.from(lines[i] as Map),
                  index: i,
                  template: template,
                  lang: lang,
                  taxBps: _asInt(settings['taxBps']),
                ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.SizedBox(
              width: 255,
              child: _totals(totals, document, currency, lang, accent),
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Text(
            _amountSentence(
              _asInt(totals['totalXof']),
              lang,
              currency,
              isQuote,
            ),
            style: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
              color: accent,
            ),
          ),
          if ((document.documentType == 'invoice') && document.paidXof > 0) ...[
            pw.SizedBox(height: 4),
            _metaLine(
              lang ? 'Already paid' : 'Déjà payé',
              _formatMoney(document.paidXof, currency, lang),
            ),
            _metaLine(
              lang ? 'Balance due' : 'Reste à payer',
              _formatMoney(document.balanceDueXof, currency, lang),
              bold: true,
            ),
          ],
          if (_nonEmpty(settings['acceptedPayments'])) ...[
            pw.SizedBox(height: 15),
            _section(lang ? 'PAYMENT METHODS' : 'MODES DE PAIEMENT', accent),
            pw.SizedBox(height: 4),
            pw.Text(
              _paymentList(settings['acceptedPayments'], lang),
              style: const pw.TextStyle(fontSize: 8),
            ),
          ],
          if (_nonEmpty(settings['terms'])) ...[
            pw.SizedBox(height: 12),
            _section(lang ? 'TERMS' : 'CONDITIONS', accent),
            pw.SizedBox(height: 4),
            pw.Text(
              settings['terms'] as String,
              style: const pw.TextStyle(fontSize: 8, lineSpacing: 2),
            ),
          ],
          if (_nonEmpty(settings['notes'])) ...[
            pw.SizedBox(height: 10),
            _section(lang ? 'NOTES' : 'NOTES', accent),
            pw.SizedBox(height: 4),
            pw.Text(
              settings['notes'] as String,
              style: const pw.TextStyle(fontSize: 8, lineSpacing: 2),
            ),
          ],
          if (_nonEmpty(settings['legalNotice'])) ...[
            pw.SizedBox(height: 10),
            pw.Text(
              settings['legalNotice'] as String,
              style: const pw.TextStyle(
                fontSize: 8,
                color: PdfColors.grey700,
                lineSpacing: 2,
              ),
            ),
          ],
          if (isQuote) ...[
            pw.SizedBox(height: 25),
            pw.Row(
              children: [
                pw.Expanded(
                  child: _signatureBox(
                    lang ? 'ACCEPTED BY' : 'BON POUR ACCORD',
                    lang ? 'Name and signature' : 'Nom et signature',
                  ),
                ),
                pw.SizedBox(width: 18),
                pw.Expanded(
                  child: _signatureBox(
                    lang ? 'DATE' : 'DATE',
                    lang ? 'Date' : 'Date',
                  ),
                ),
              ],
            ),
          ],
          if (document.status == 'cancelled')
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 14),
              child: pw.Center(
                child: pw.Text(
                  lang ? 'CANCELLED' : 'ANNULÉE',
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.red400,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    return documentPdf.save();
  }

  static Future<String> saveFile({
    required EnterpriseProfile profile,
    required EnterpriseDocument document,
    required List<int> fontBytes,
  }) async {
    final bytes = await buildBytes(
      profile: profile,
      document: document,
      fontBytes: fontBytes,
    );
    final directory = Directory.systemTemp;
    final filename =
        '${document.number.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.pdf';
    final file = File('${directory.path}${Platform.pathSeparator}$filename');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static String amountInWords(
    int amount, {
    required bool english,
    required bool isQuote,
  }) => _amountSentence(amount, english, 'FCFA', isQuote);

  static pw.Widget _companyBlock(
    Map<String, dynamic> company,
    pw.MemoryImage? logo,
    PdfColor accent,
  ) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      if (logo != null)
        pw.Container(
          width: 45,
          height: 35,
          margin: const pw.EdgeInsets.only(bottom: 7),
          child: pw.Image(logo, fit: pw.BoxFit.contain),
        ),
      pw.Text(
        company['name'] as String? ?? '',
        style: pw.TextStyle(
          fontSize: 10,
          fontWeight: pw.FontWeight.bold,
          color: accent,
        ),
      ),
      if (_nonEmpty(company['address']))
        pw.Text(
          company['address'] as String,
          style: const pw.TextStyle(fontSize: 8, lineSpacing: 2),
        ),
      if (_nonEmpty(company['phone']))
        pw.Text(
          company['phone'] as String,
          style: const pw.TextStyle(fontSize: 8),
        ),
      if (_nonEmpty(company['email']))
        pw.Text(
          company['email'] as String,
          style: const pw.TextStyle(fontSize: 8),
        ),
      if (_nonEmpty(company['taxId']))
        pw.Text(
          'IFU : ${company['taxId']}',
          style: const pw.TextStyle(fontSize: 8),
        ),
      if (_nonEmpty(company['registrationId']))
        pw.Text(
          'RCCM : ${company['registrationId']}',
          style: const pw.TextStyle(fontSize: 8),
        ),
    ],
  );

  static pw.Widget _documentTitle(
    String title,
    EnterpriseDocument doc,
    bool lang,
    String status,
    PdfColor statusColor,
    PdfColor accent,
  ) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.end,
    children: [
      pw.Text(
        title,
        textAlign: pw.TextAlign.right,
        style: pw.TextStyle(
          fontSize: 18,
          fontWeight: pw.FontWeight.bold,
          color: accent,
        ),
      ),
      pw.SizedBox(height: 3),
      pw.Text(
        doc.number,
        style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
      ),
      pw.SizedBox(height: 6),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: statusColor, width: .8),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
        ),
        child: pw.Text(
          status,
          style: pw.TextStyle(
            fontSize: 8,
            fontWeight: pw.FontWeight.bold,
            color: statusColor,
          ),
        ),
      ),
      if (doc.documentType == 'quote' && doc.validUntil != null)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 5),
          child: pw.Text(
            '${lang ? 'Valid until' : 'Valide jusqu’au'} ${_date(doc.validUntil!, lang)}',
            style: const pw.TextStyle(fontSize: 8),
          ),
        ),
    ],
  );

  static pw.Widget _partyBlock(String title, Map<String, dynamic> party) =>
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _section(title, PdfColors.grey800),
          pw.SizedBox(height: 5),
          pw.Text(
            party['name'] as String? ?? '',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
          if (_nonEmpty(party['address']))
            pw.Text(
              party['address'] as String,
              style: const pw.TextStyle(fontSize: 8, lineSpacing: 2),
            ),
          if (_nonEmpty(party['phone']))
            pw.Text(
              party['phone'] as String,
              style: const pw.TextStyle(fontSize: 8),
            ),
          if (_nonEmpty(party['email']))
            pw.Text(
              party['email'] as String,
              style: const pw.TextStyle(fontSize: 8),
            ),
          if (_nonEmpty(party['taxId']))
            pw.Text(
              'IFU : ${party['taxId']}',
              style: const pw.TextStyle(fontSize: 8),
            ),
        ],
      );

  static pw.Widget _metaBlock(EnterpriseDocument document, bool lang) =>
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _metaLine(
            lang ? 'Issue date' : 'Date d’émission',
            _date(document.issueDate, lang),
          ),
          if (document.dueDate != null)
            _metaLine(
              lang ? 'Due date' : 'Échéance',
              _date(document.dueDate!, lang),
            ),
          if (document.validUntil != null)
            _metaLine(
              lang ? 'Valid until' : 'Validité',
              _date(document.validUntil!, lang),
            ),
        ],
      );

  static pw.TableRow _lineRow(
    Map<String, dynamic> line, {
    required int index,
    required String template,
    required bool lang,
    required int taxBps,
  }) {
    final quantity = _asInt(line['quantityMilli']);
    final discount = _asInt(line['discountXof']);
    final taxable = _asInt(line['taxableXof']);
    final tax = (taxable * taxBps / 10000).round();
    final total = taxable + tax;
    final qty =
        '${quantity ~/ 1000}${quantity % 1000 == 0 ? '' : '.${(quantity % 1000).toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '')}'}';
    final bg = template == 'minimal' || index.isOdd == false
        ? null
        : PdfColors.grey100;
    return pw.TableRow(
      children: [
        _cell(line['description'] as String? ?? '', fill: bg, fontSize: 8),
        _cell(qty, fill: bg, right: true, fontSize: 8),
        _cell(
          _formatMoney(_asInt(line['unitPriceXof']), 'FCFA', lang),
          fill: bg,
          right: true,
          fontSize: 8,
        ),
        _cell(
          discount == 0 ? '—' : _formatMoney(discount, 'FCFA', lang),
          fill: bg,
          right: true,
          fontSize: 8,
        ),
        _cell(
          taxBps == 0
              ? '—'
              : '${(taxBps / 100).toStringAsFixed(taxBps % 100 == 0 ? 0 : 2)}%',
          fill: bg,
          right: true,
          fontSize: 8,
        ),
        _cell(
          _formatMoney(total, 'FCFA', lang),
          fill: bg,
          right: true,
          fontSize: 8,
        ),
      ],
    );
  }

  static pw.Widget _totals(
    Map<String, dynamic> totals,
    EnterpriseDocument doc,
    String currency,
    bool lang,
    PdfColor accent,
  ) => pw.Column(
    children: [
      _totalLine(
        lang ? 'Subtotal' : 'Sous-total',
        _formatMoney(_asInt(totals['subtotalXof']), currency, lang),
      ),
      if (_asInt(totals['discountsXof']) > 0)
        _totalLine(
          lang ? 'Discounts' : 'Remises',
          '- ${_formatMoney(_asInt(totals['discountsXof']), currency, lang)}',
        ),
      if (_asInt(totals['taxXof']) > 0)
        _totalLine(
          lang ? 'VAT' : 'TVA',
          _formatMoney(_asInt(totals['taxXof']), currency, lang),
        ),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 5),
        decoration: pw.BoxDecoration(
          color: _tint(accent, .10),
          border: pw.Border(
            top: pw.BorderSide(color: accent, width: 1),
            bottom: pw.BorderSide(color: accent, width: 1),
          ),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              lang ? 'TOTAL' : 'TOTAL TTC',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              _formatMoney(_asInt(totals['totalXof']), currency, lang),
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  static pw.Widget _totalLine(String label, String amount) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 8)),
        pw.Text(amount, style: const pw.TextStyle(fontSize: 8)),
      ],
    ),
  );
  static pw.Widget _metaLine(String label, String value, {bool bold = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 8,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 8,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ],
        ),
      );
  static pw.Widget _cell(
    String value, {
    bool bold = false,
    bool right = false,
    PdfColor? fill,
    double fontSize = 8,
  }) => pw.Container(
    color: fill,
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
    child: pw.Text(
      value,
      textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
      style: pw.TextStyle(
        fontSize: fontSize,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
    ),
  );
  static pw.Widget _section(String title, PdfColor accent) => pw.Text(
    title,
    style: pw.TextStyle(
      fontSize: 8,
      fontWeight: pw.FontWeight.bold,
      color: accent,
      letterSpacing: .5,
    ),
  );
  static pw.Widget _signatureBox(String title, String subtitle) => pw.Container(
    height: 65,
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: PdfColors.grey500, width: .6),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          title,
          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          subtitle,
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ],
    ),
  );

  static String _formatMoney(int amount, String currency, bool lang) {
    final grouped = NumberFormat(
      '#,##0',
      lang ? 'en_US' : 'fr_FR',
    ).format(amount).replaceAll(',', lang ? ',' : ' ');
    return '$grouped $currency';
  }

  static String _date(String value, bool lang) {
    final date = DateTime.tryParse(value);
    if (date == null) return value;
    return DateFormat(
      lang ? 'MMM d, y' : 'dd/MM/yyyy',
      lang ? 'en_US' : 'fr_FR',
    ).format(date);
  }

  static String _translate(bool english, String french, String _, String en) =>
      english ? en : french;
  static int _asInt(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  static bool _nonEmpty(dynamic value) =>
      value is String && value.trim().isNotEmpty;
  static PdfColor _pdfColor(String hex) {
    try {
      final value = int.parse(hex.replaceFirst('#', ''), radix: 16);
      return PdfColor(
        ((value >> 16) & 255) / 255,
        ((value >> 8) & 255) / 255,
        (value & 255) / 255,
      );
    } catch (_) {
      return PdfColors.teal800;
    }
  }

  static PdfColor _tint(PdfColor c, double alpha) => PdfColor(
    c.red + (1 - c.red) * (1 - alpha),
    c.green + (1 - c.green) * (1 - alpha),
    c.blue + (1 - c.blue) * (1 - alpha),
  );
  static PdfColor _statusColor(String status) => switch (status) {
    'paid' => PdfColors.green700,
    'overdue' => PdfColors.red700,
    'cancelled' => PdfColors.red700,
    'draft' => PdfColors.grey600,
    _ => PdfColors.blueGrey700,
  };
  static String _status(bool english, String status) => switch (status) {
    'paid' => english ? 'PAID' : 'PAYÉE',
    'overdue' => english ? 'OVERDUE' : 'EN RETARD',
    'cancelled' => english ? 'CANCELLED' : 'ANNULÉE',
    'draft' => english ? 'DRAFT' : 'BROUILLON',
    _ => english ? 'SENT' : 'ENVOYÉE',
  };
  static pw.MemoryImage? _loadLogo(String? data) {
    if (data == null || !data.contains(',')) return null;
    try {
      return pw.MemoryImage(
        base64Decode(data.substring(data.indexOf(',') + 1)),
      );
    } catch (_) {
      return null;
    }
  }

  static String _paymentList(dynamic value, bool english) {
    if (value is! List) return '';
    return value
        .whereType<Map>()
        .map(
          (p) => [
            p['type'],
            p['operator'],
            p['reference'],
          ].where((v) => v != null && '$v'.trim().isNotEmpty).join(' — '),
        )
        .where((s) => s.isNotEmpty)
        .join(' · ');
  }

  static String _amountSentence(
    int amount,
    bool english,
    String currency,
    bool isQuote,
  ) {
    final words = english ? _englishNumber(amount) : _frenchNumber(amount);
    if (english) return 'Amount in words: $words CFA francs.';
    return '${isQuote ? 'Arrêté' : 'Arrêtée'} ${isQuote ? 'le présent devis' : 'la présente facture'} à la somme de $words francs CFA.';
  }

  static String _frenchNumber(int value) {
    if (value == 0) return 'zéro';
    if (value < 0 || value > 999999999999) return '$value';
    const small = [
      '',
      'un',
      'deux',
      'trois',
      'quatre',
      'cinq',
      'six',
      'sept',
      'huit',
      'neuf',
      'dix',
      'onze',
      'douze',
      'treize',
      'quatorze',
      'quinze',
      'seize',
    ];
    String under100(int n) {
      if (n < 17) return small[n];
      if (n < 20) return 'dix-${small[n - 10]}';
      final tens = n ~/ 10;
      final unit = n % 10;
      if (tens == 7) {
        return 'soixante${unit == 1 ? ' et ' : '-'}${unit == 1 ? 'onze' : under100(10 + unit)}';
      }
      if (tens == 9) {
        return 'quatre-vingt-${under100(10 + unit)}';
      }
      final names = {
        2: 'vingt',
        3: 'trente',
        4: 'quarante',
        5: 'cinquante',
        6: 'soixante',
        8: 'quatre-vingt',
      };
      final base = names[tens]!;
      if (unit == 0) return base;
      if (unit == 1 && tens < 7) return '$base et un';
      return '$base-${small[unit]}';
    }

    String under1000(int n) {
      if (n < 100) return under100(n);
      final hundreds = n ~/ 100;
      final rest = n % 100;
      final prefix = hundreds == 1 ? 'cent' : '${small[hundreds]} cent';
      return rest == 0
          ? (hundreds > 1 ? '${prefix}s' : prefix)
          : '$prefix ${under100(rest)}';
    }

    final groups = <String>[];
    var n = value;
    final milliards = n ~/ 1000000000;
    n %= 1000000000;
    final millions = n ~/ 1000000;
    n %= 1000000;
    final milliers = n ~/ 1000;
    n %= 1000;
    if (milliards > 0) {
      groups.add('${under1000(milliards)} milliard${milliards > 1 ? 's' : ''}');
    }
    if (millions > 0) {
      groups.add('${under1000(millions)} million${millions > 1 ? 's' : ''}');
    }
    if (milliers > 0) {
      groups.add(milliers == 1 ? 'mille' : '${under1000(milliers)} mille');
    }
    if (n > 0) {
      groups.add(under1000(n));
    }
    return groups.join(' ');
  }

  static String _englishNumber(int n) {
    if (n == 0) return 'zero';
    const units = [
      '',
      'one',
      'two',
      'three',
      'four',
      'five',
      'six',
      'seven',
      'eight',
      'nine',
      'ten',
      'eleven',
      'twelve',
      'thirteen',
      'fourteen',
      'fifteen',
      'sixteen',
      'seventeen',
      'eighteen',
      'nineteen',
    ];
    const tens = [
      '',
      '',
      'twenty',
      'thirty',
      'forty',
      'fifty',
      'sixty',
      'seventy',
      'eighty',
      'ninety',
    ];
    String under1000(int x) {
      final out = <String>[];
      if (x >= 100) {
        out.add('${units[x ~/ 100]} hundred');
        x %= 100;
      }
      if (x >= 20) {
        final u = x % 10;
        out.add('${tens[x ~/ 10]}${u == 0 ? '' : '-${units[u]}'}');
      } else if (x > 0) {
        out.add(units[x]);
      }
      return out.join(' ');
    }

    final names = ['trillion', 'billion', 'million', 'thousand', ''];
    final divisors = [1000000000000, 1000000000, 1000000, 1000, 1];
    final parts = <String>[];
    var remaining = n;
    for (var i = 0; i < divisors.length; i++) {
      final group = remaining ~/ divisors[i];
      remaining %= divisors[i];
      if (group > 0) {
        parts.add(
          '${under1000(group)}${names[i].isEmpty ? '' : ' ${names[i]}'}',
        );
      }
    }
    return parts.join(' ');
  }
}
