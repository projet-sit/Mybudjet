import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'enterprise_models.dart';

class EnterpriseReportService {
  EnterpriseReportService._();

  /// Génère un rapport financier PDF résumé pour l'entreprise.
  static Future<List<int>> buildFinanceReport({
    required EnterpriseProfile profile,
    required List<EnterpriseAccount> accounts,
    required List<EnterpriseTransaction> transactions,
    required FinanceSummary summary,
    required BuildContext context,
  }) async {
    final fontBytes = await rootBundle.load('assets/fonts/Inter.ttf');
    final embeddedFont = pw.Font.ttf(
      ByteDataView(
        Uint8List.view(fontBytes.buffer),
      ),
    );
    final theme = pw.ThemeData.withFont(base: embeddedFont);

    final currency =
        (profile.currency == 'XOF' || profile.currency == 'XAF')
            ? 'FCFA'
            : profile.currency;

    final reportPdf = pw.Document(theme: theme, compress: true);
    reportPdf.addPage(
      pw.MultiPage(
        theme: theme,
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          // En-tête
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(height: 20),
              pw.Text(
                'Rapport Financier - ${profile.name}',
                style: pw.TextStyle(
                  fontSize: 22,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey800,
                ),
              ),
              pw.Text(
                'Période : ${_formatPeriod(context)}',
                style: pw.TextStyle(fontSize: 11, color: PdfColors.grey600),
              ),
              pw.SizedBox(height: 15),
              pw.Divider(
                color: PdfColors.grey300,
                thickness: 1,
              ),
            ],
          ),
          // Résumé financier
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey50,
              borderRadius: const pw.BorderRadius.all(
                pw.Radius.circular(8),
              ),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Résumé Financier',
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey800,
                  ),
                ),
                pw.SizedBox(height: 8),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Solde', style: pw.TextStyle(fontSize: 9)),
                    pw.Text(
                      '${summary.balanceXof} ${currency}',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Revenus', style: pw.TextStyle(fontSize: 9)),
                    pw.Text(
                      '${summary.incomeXof} ${currency}',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Dépenses', style: pw.TextStyle(fontSize: 9)),
                    pw.Text(
                      '${summary.expenseXof} ${currency}',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Bénéfice net', style: pw.TextStyle(fontSize: 9)),
                    pw.Text(
                      '${summary.netXof} ${currency}',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Nb transactions', style: pw.TextStyle(fontSize: 9)),
                    pw.Text(
                      '${summary.transactionsCount}',
                      style: pw.TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Comptes
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey50,
              borderRadius: const pw.BorderRadius.all(
                pw.Radius.circular(8),
              ),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Comptes (${accounts.length})',
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey800,
                  ),
                ),
                pw.SizedBox(height: 8),
                ...accounts.map((account) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 4),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(account.name),
                      pw.Text(
                        '${account.balance} ${currency}',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                )),
              ],
            ),
          ),
          // Transactions récentes
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey50,
              borderRadius: const pw.BorderRadius.all(
                pw.Radius.circular(8),
              ),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Transactions récentes',
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey800,
                  ),
                ),
                pw.SizedBox(height: 8),
                ...take(5, transactions).map((tx) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 4),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        '${tx.type == 'income' ? '+' : '−'} ${tx.label}',
                        style: pw.TextStyle(fontSize: 9),
                      ),
                      pw.Text(
                        '${_formatMoney(tx.amountXof, currency)}',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                )),
              ],
            ),
          ),
          // Pied de page
          pw.Container(
            alignment: pw.Alignment.bottomCenter,
            padding: const pw.EdgeInsets.all(12),
            child: pw.Text(
              'Document généré avec My Budget Enterprise',
              style: pw.TextStyle(
                fontSize: 8,
                color: PdfColors.grey500,
              ),
            ),
          ),
        ],
      ),
    );

    return reportPdf.save();
  }

  /// Exporte les données financières en format CSV.
  static String exportFinanceCSV({
    required List<EnterpriseTransaction> transactions,
    required FinanceSummary summary,
  }) {
    final lines = <String>[];
    lines.add('Date,Type,Libellé,Catégorie,Montant (XOF)');
    for (final tx in transactions) {
      final date = tx.occurredOn.split('-').reversed.join('-');
      lines.add(
        '"$date",${tx.type},"${tx.label}",${tx.category},${tx.amountXof}',
      );
    }
    lines.add('');
    lines.add('Résumé,Revenus,${summary.incomeXof},Dépenses,${summary.expenseXof},Bénéfice net,${summary.netXof},Nb transactions,${summary.transactionsCount}');
    return lines.join('\n');
  }

  /// Formatte un montant en devise.
  static String _formatMoney(int amount, String currency) {
    final grouped = NumberFormat('#,##0', 'fr_FR').format(amount);
    return '$grouped $currency';
  }

  /// Format la période d'affichage.
  static String _formatPeriod(BuildContext context) {
    final dateFormat = DateFormat.yMMMMd(
            context.locale.languageCode == 'fr' ? 'fr_FR' : 'en_US',
          ).add_Y();
    return dateFormat.format(DateTime.now());
  }

  /// Prend les n premiers éléments d'une liste.
  static List<T> take<T>(int n, List<T> list) {
    return list.take(n).toList();
  }

  /// Sauvegarde le rapport financier généré dans un fichier temporaire.
  static Future<String> saveFinanceReport({
    required EnterpriseProfile profile,
    required List<EnterpriseAccount> accounts,
    required List<EnterpriseTransaction> transactions,
    required FinanceSummary summary,
    required BuildContext context,
  }) async {
    final bytes = await buildFinanceReport(
      profile: profile,
      accounts: accounts,
      transactions: transactions,
      summary: summary,
      context: context,
    );
    final directory = await getTemporaryDirectory();
    final filename =
        '${profile.name.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}_rapport.pdf';
    final file = File('${directory.path}${Platform.pathSeparator}$filename');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }
}