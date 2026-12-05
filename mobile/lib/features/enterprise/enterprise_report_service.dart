import 'dart:io';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'enterprise_models.dart';

class EnterpriseReportService {
  EnterpriseReportService._();

  static Future<List<int>> buildFinanceReport({
    required EnterpriseProfile profile,
    required List<EnterpriseAccount> accounts,
    required List<EnterpriseTransaction> transactions,
    required FinanceSummary summary,
  }) async {
    final fontData = await rootBundle.load('assets/fonts/Inter.ttf');
    final font = pw.Font.ttf(fontData);
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: font, bold: font),
      compress: true,
    );
    final currency = profile.currency;
    final money = NumberFormat(
      '#,##0',
      profile.language == 'en' ? 'en_US' : 'fr_FR',
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (_) => [
          pw.Text(
            profile.name,
            style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            profile.language == 'en' ? 'Financial report' : 'Rapport financier',
            style: const pw.TextStyle(fontSize: 15),
          ),
          pw.Text(
            DateFormat.yMMMMd(
              profile.language == 'en' ? 'en_US' : 'fr_FR',
            ).format(DateTime.now()),
          ),
          pw.SizedBox(height: 18),
          pw.TableHelper.fromTextArray(
            headers: [
              profile.language == 'en' ? 'Metric' : 'Indicateur',
              profile.language == 'en' ? 'Value' : 'Montant',
            ],
            data: [
              [
                profile.language == 'en' ? 'Balance' : 'Solde',
                '${money.format(summary.balanceXof)} $currency',
              ],
              [
                profile.language == 'en' ? 'Income' : 'Revenus',
                '${money.format(summary.incomeXof)} $currency',
              ],
              [
                profile.language == 'en' ? 'Expenses' : 'Dépenses',
                '${money.format(summary.expenseXof)} $currency',
              ],
              [
                profile.language == 'en' ? 'Net' : 'Résultat net',
                '${money.format(summary.netXof)} $currency',
              ],
              [
                profile.language == 'en' ? 'Transactions' : 'Opérations',
                '${summary.transactionsCount}',
              ],
            ],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal800),
            cellPadding: const pw.EdgeInsets.all(7),
          ),
          pw.SizedBox(height: 20),
          pw.Text(
            profile.language == 'en' ? 'Accounts' : 'Comptes',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: [
              profile.language == 'en' ? 'Name' : 'Nom',
              profile.language == 'en' ? 'Balance' : 'Solde',
            ],
            data: accounts
                .map(
                  (account) => [
                    account.name,
                    '${money.format(account.balance)} $currency',
                  ],
                )
                .toList(),
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColors.blueGrey700,
            ),
            cellPadding: const pw.EdgeInsets.all(7),
          ),
          pw.SizedBox(height: 20),
          pw.Text(
            profile.language == 'en' ? 'Transactions' : 'Opérations',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: [
              profile.language == 'en' ? 'Date' : 'Date',
              profile.language == 'en' ? 'Type' : 'Type',
              profile.language == 'en' ? 'Description' : 'Libellé',
              profile.language == 'en' ? 'Amount' : 'Montant',
            ],
            data: transactions
                .map(
                  (transaction) => [
                    transaction.occurredOn,
                    transaction.type == 'income'
                        ? (profile.language == 'en' ? 'Income' : 'Revenu')
                        : (profile.language == 'en' ? 'Expense' : 'Dépense'),
                    transaction.label,
                    '${money.format(transaction.amountXof)} $currency',
                  ],
                )
                .toList(),
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColors.blueGrey700,
            ),
            cellPadding: const pw.EdgeInsets.all(6),
          ),
        ],
      ),
    );
    return pdf.save();
  }

  static String exportFinanceCSV({
    required List<EnterpriseTransaction> transactions,
    required FinanceSummary summary,
  }) {
    String escape(Object? value) {
      final text = '$value';
      return '"${text.replaceAll('"', '""')}"';
    }

    final rows = <List<Object?>>[
      ['Date', 'Type', 'Libellé', 'Catégorie', 'Montant XOF'],
      ...transactions.map(
        (tx) => [tx.occurredOn, tx.type, tx.label, tx.category, tx.amountXof],
      ),
      [],
      [
        'Résumé',
        'Revenus XOF',
        summary.incomeXof,
        'Dépenses XOF',
        summary.expenseXof,
        'Résultat net XOF',
        summary.netXof,
      ],
    ];
    return rows.map((row) => row.map(escape).join(';')).join('\r\n');
  }

  static Future<String> saveFinanceReport({
    required EnterpriseProfile profile,
    required List<EnterpriseAccount> accounts,
    required List<EnterpriseTransaction> transactions,
    required FinanceSummary summary,
  }) async {
    final bytes = await buildFinanceReport(
      profile: profile,
      accounts: accounts,
      transactions: transactions,
      summary: summary,
    );
    final name = profile.name.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final file = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}${name}_rapport.pdf',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }
}
