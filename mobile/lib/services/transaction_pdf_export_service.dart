import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/utils/money.dart';
import '../models/transaction.dart';
import '../services/data_repository.dart';
import '../services/outbox.dart';

/// Export PDF moderne aux couleurs de MyBudget :
/// - exporte UNIQUEMENT les opérations de la période active (après une
///   réinitialisation à 0, les anciennes opérations n'apparaissent plus) ;
/// - police Inter embarquée pour un rendu propre ;
/// - mise en page A4 portrait sans colonne vide « Description » ni
///   colonne obsolète « Mode de paiement ».
class TransactionPdfExportService {
  TransactionPdfExportService._();

  static const _brand = PdfColor.fromInt(0xFF0284C7);
  static const _brandDark = PdfColor.fromInt(0xFF0369A1);
  static const _brandSoft = PdfColor.fromInt(0xFFE0F2FE);
  static const _surfaceTint = PdfColor.fromInt(0xFFF2FAFF);
  static const _ink = PdfColor.fromInt(0xFF0B3552);
  static const _muted = PdfColor.fromInt(0xFF5B7C94);
  static const _line = PdfColor.fromInt(0xFFD7E6F0);
  static const _income = PdfColor.fromInt(0xFF059669);
  static const _incomeSoft = PdfColor.fromInt(0xFFECFDF5);
  static const _expense = PdfColor.fromInt(0xFFE11D48);
  static const _expenseSoft = PdfColor.fromInt(0xFFFFF1F2);
  static const _savings = PdfColor.fromInt(0xFF0369A1);
  static const _savingsSoft = PdfColor.fromInt(0xFFF0F9FF);

  static Future<String> export({
    required String walletId,
    required String walletName,
    required int initialAmount,
    String? displayName,
  }) async {
    final transactions = <Transaction>[];
    var page = 1;

    while (true) {
      // Pas de 'all': '1' -> uniquement la période active (post-réinitialisation).
      final result = await TransactionRepository.instance.list(
        walletId,
        query: {
          'page': '$page',
          'limit': '100',
          'sortBy': 'date',
          'sortDir': 'asc',
        },
      );
      transactions.addAll(result.transactions);
      if (page >= result.pages || result.transactions.isEmpty) break;
      page++;
    }

    final activeTransactions = await Outbox.instance.applyOverlay(transactions);
    activeTransactions.sort((a, b) {
      final cmp = a.date.compareTo(b.date);
      return cmp != 0 ? cmp : a.time.compareTo(b.time);
    });

    final bytes = await buildPdfBytes(
      walletName: walletName,
      initialAmount: initialAmount,
      transactions: activeTransactions,
      displayName: displayName,
    );
    final directory = await getApplicationDocumentsDirectory();
    final timestamp = DateFormat('yyyyMMdd-HHmmss').format(DateTime.now());
    final file = File('${directory.path}/mybudget-releve-$timestamp.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static Future<pw.Font?> _loadInterFont() async {
    try {
      final data = await rootBundle.load('assets/fonts/Inter.ttf');
      return pw.Font.ttf(data);
    } catch (_) {
      return null;
    }
  }

  static Future<List<int>> buildPdfBytes({
    required String walletName,
    required int initialAmount,
    required List<Transaction> transactions,
    String? displayName,
  }) async {
    final font = await _loadInterFont();
    final theme = font != null
        ? pw.ThemeData.withFont(base: font, bold: font, italic: font, boldItalic: font)
        : pw.ThemeData.base();

    final document = pw.Document(
      title: 'Relevé MyBudget - $walletName',
      author: 'MyBudget',
      theme: theme,
    );

    final expenses = transactions
        .where((t) => t.isExpense)
        .fold<int>(0, (sum, t) => sum + t.amount);
    final incomes = transactions
        .where((t) => t.isIncome)
        .fold<int>(0, (sum, t) => sum + t.amount);
    final savingsNet = transactions.where((t) => t.isSavings).fold<int>(
          0,
          (sum, t) => sum + (t.type == 'savings_deposit' ? t.amount : -t.amount),
        );
    final netBalance = initialAmount + incomes - expenses;
    final generatedAt = DateFormat('dd/MM/yyyy à HH:mm').format(DateTime.now());

    // Regroupement des dépenses par catégorie (top 6)
    final catTotals = <String, int>{};
    for (final tx in transactions.where((t) => t.isExpense)) {
      catTotals[tx.category] = (catTotals[tx.category] ?? 0) + tx.amount;
    }
    final sortedCats = catTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 32),
        header: (context) => context.pageNumber == 1
            ? pw.SizedBox.shrink()
            : pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 12),
                padding: const pw.EdgeInsets.only(bottom: 6),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.7)),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'MYBUDGET — Relevé financier',
                      style: pw.TextStyle(
                        color: _brandDark,
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      walletName,
                      style: const pw.TextStyle(color: _muted, fontSize: 8.5),
                    ),
                  ],
                ),
              ),
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 10),
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Document généré par MyBudget le $generatedAt',
                style: const pw.TextStyle(color: _muted, fontSize: 7.5),
              ),
              pw.Text(
                'Page ${context.pageNumber} / ${context.pagesCount}',
                style: pw.TextStyle(
                  color: _ink,
                  fontSize: 7.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        build: (context) => [
          // En-tête principal dégradé / bandeau bleu MyBudget
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            decoration: pw.BoxDecoration(
              gradient: const pw.LinearGradient(
                begin: pw.Alignment.topLeft,
                end: pw.Alignment.bottomRight,
                colors: [_brand, _brandDark],
              ),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(14)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: pw.BoxDecoration(
                          color: PdfColor(1, 1, 1, 0.2),
                          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(999)),
                        ),
                        child: pw.Text(
                          'MYBUDGET',
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 8,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 8),
                      pw.Text(
                        'Relevé des opérations',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 20,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        displayName != null && displayName.trim().isNotEmpty
                            ? '$walletName  •  ${displayName.trim()}'
                            : walletName,
                        style: const pw.TextStyle(
                          color: PdfColor(1, 1, 1, 0.85),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Généré le',
                      style: const pw.TextStyle(
                        color: PdfColor(1, 1, 1, 0.72),
                        fontSize: 8,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      generatedAt,
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Text(
                      '${transactions.length} opération${transactions.length > 1 ? 's' : ''}',
                      style: const pw.TextStyle(
                        color: PdfColor(1, 1, 1, 0.9),
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          pw.SizedBox(height: 16),

          // Cartes KPI
          pw.Row(
            children: [
              _kpiCard('Solde initial', formatXof(initialAmount), _ink, _surfaceTint),
              pw.SizedBox(width: 8),
              _kpiCard('Revenus', '+ ${formatXof(incomes)}', _income, _incomeSoft),
              pw.SizedBox(width: 8),
              _kpiCard('Dépenses', '− ${formatXof(expenses)}', _expense, _expenseSoft),
              pw.SizedBox(width: 8),
              _kpiCard(
                'Solde calculé',
                formatXof(netBalance),
                netBalance >= 0 ? _brandDark : _expense,
                netBalance >= 0 ? _brandSoft : _expenseSoft,
              ),
            ],
          ),

          if (savingsNet != 0) ...[
            pw.SizedBox(height: 8),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: pw.BoxDecoration(
                color: _savingsSoft,
                border: pw.Border.all(color: _line, width: 0.6),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Mouvements nets d’épargne sur la période',
                    style: const pw.TextStyle(color: _muted, fontSize: 8.5),
                  ),
                  pw.Text(
                    formatXof(savingsNet),
                    style: pw.TextStyle(
                      color: _savings,
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Répartition des dépenses par catégorie
          if (sortedCats.isNotEmpty && expenses > 0) ...[
            pw.SizedBox(height: 18),
            _sectionTitle('Répartition des dépenses'),
            pw.SizedBox(height: 8),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.white,
                border: pw.Border.all(color: _line, width: 0.7),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
              ),
              child: pw.Column(
                children: [
                  for (var i = 0; i < sortedCats.take(6).length; i++) ...[
                    if (i > 0) pw.SizedBox(height: 7),
                    _categoryBar(
                      sortedCats[i].key,
                      sortedCats[i].value,
                      expenses,
                    ),
                  ],
                ],
              ),
            ),
          ],

          pw.SizedBox(height: 18),
          _sectionTitle('Détail des opérations'),
          pw.SizedBox(height: 8),

          if (transactions.isEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(
                color: _surfaceTint,
                border: pw.Border.all(color: _line, width: 0.7),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
              ),
              child: pw.Text(
                'Aucune opération enregistrée sur la période en cours.',
                style: const pw.TextStyle(color: _muted, fontSize: 10),
              ),
            )
          else ...[
            _buildTransactionTable(transactions),
            pw.SizedBox(height: 10),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: pw.BoxDecoration(
                color: _brandSoft,
                border: pw.Border.all(color: _brand, width: 0.6),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'TOTAL DE LA PÉRIODE (${transactions.length} opération${transactions.length > 1 ? 's' : ''})',
                    style: pw.TextStyle(
                      color: _brandDark,
                      fontSize: 8.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Row(
                    children: [
                      pw.Text(
                        '+ ${formatXof(incomes)}',
                        style: pw.TextStyle(
                          color: _income,
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(width: 12),
                      pw.Text(
                        '− ${formatXof(expenses)}',
                        style: pw.TextStyle(
                          color: _expense,
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    return document.save();
  }

  static pw.Widget _sectionTitle(String title) => pw.Row(
        children: [
          pw.Container(
            width: 4,
            height: 14,
            decoration: const pw.BoxDecoration(
              color: _brand,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(2)),
            ),
          ),
          pw.SizedBox(width: 7),
          pw.Text(
            title,
            style: pw.TextStyle(
              color: _ink,
              fontSize: 11.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      );

  static pw.Widget _kpiCard(
    String label,
    String value,
    PdfColor valueColor,
    PdfColor bg,
  ) =>
      pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: pw.BoxDecoration(
            color: bg,
            border: pw.Border.all(color: _line, width: 0.6),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(label, style: const pw.TextStyle(fontSize: 7.5, color: _muted)),
              pw.SizedBox(height: 4),
              pw.FittedBox(
                fit: pw.BoxFit.scaleDown,
                alignment: pw.Alignment.centerLeft,
                child: pw.Text(
                  value,
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: valueColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  static pw.Widget _categoryBar(String category, int amount, int totalExpenses) {
    final ratio = totalExpenses > 0 ? (amount / totalExpenses).clamp(0.0, 1.0) : 0.0;
    final pct = (ratio * 100).round();
    return pw.Row(
      children: [
        pw.SizedBox(
          width: 110,
          child: pw.Text(
            category,
            style: pw.TextStyle(fontSize: 8.5, color: _ink, fontWeight: pw.FontWeight.bold),
            maxLines: 1,
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: pw.LayoutBuilder(
            builder: (context, constraints) {
              final maxW = constraints?.maxWidth ?? 200;
              return pw.Stack(
                children: [
                  pw.Container(
                    height: 7,
                    width: maxW,
                    decoration: const pw.BoxDecoration(
                      color: _brandSoft,
                      borderRadius: pw.BorderRadius.all(pw.Radius.circular(999)),
                    ),
                  ),
                  pw.Container(
                    height: 7,
                    width: (maxW * ratio).clamp(ratio > 0 ? 4.0 : 0.0, maxW),
                    decoration: const pw.BoxDecoration(
                      color: _brand,
                      borderRadius: pw.BorderRadius.all(pw.Radius.circular(999)),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        pw.SizedBox(width: 10),
        pw.SizedBox(
          width: 102,
          child: pw.Text(
            '${formatXof(amount, withCurrency: false)} FCFA ($pct%)',
            textAlign: pw.TextAlign.right,
            style: const pw.TextStyle(fontSize: 8, color: _muted),
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildTransactionTable(List<Transaction> transactions) {
    return pw.Table(
      columnWidths: const {
        0: pw.FixedColumnWidth(84),
        1: pw.FixedColumnWidth(66),
        2: pw.FlexColumnWidth(1),
        3: pw.FixedColumnWidth(104),
      },
      border: pw.TableBorder(
        horizontalInside: const pw.BorderSide(color: _line, width: 0.5),
        top: const pw.BorderSide(color: _brandDark, width: 0.8),
        bottom: const pw.BorderSide(color: _line, width: 0.8),
        left: const pw.BorderSide(color: _line, width: 0.6),
        right: const pw.BorderSide(color: _line, width: 0.6),
      ),
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _brandDark),
          children: [
            _headerCell('Date'),
            _headerCell('Type'),
            _headerCell('Opération'),
            _headerCell('Montant', align: pw.TextAlign.right),
          ],
        ),
        for (var i = 0; i < transactions.length; i++) _dataRow(transactions[i], i.isOdd),
      ],
    );
  }

  static pw.Widget _headerCell(
    String label, {
    pw.TextAlign align = pw.TextAlign.left,
  }) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: pw.Text(
          label,
          textAlign: align,
          style: pw.TextStyle(
            color: PdfColors.white,
            fontSize: 8.5,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      );

  static pw.TableRow _dataRow(Transaction tx, bool zebra) {
    final isExpense = tx.isExpense;
    final isIncome = tx.isIncome;
    final typeLabel = tx.isSavings
        ? 'Épargne'
        : (isExpense ? 'Dépense' : 'Revenu');
    final typeBg = tx.isSavings
        ? _savingsSoft
        : (isExpense ? _expenseSoft : _incomeSoft);
    final typeFg = tx.isSavings
        ? _savings
        : (isExpense ? _expense : _income);
    final sign = tx.isSavings ? '' : (isExpense ? '− ' : '+ ');
    final desc = tx.description?.trim() ?? '';
    final showDetail = desc.isNotEmpty && desc.toLowerCase() != tx.category.toLowerCase();

    return pw.TableRow(
      decoration: pw.BoxDecoration(
        color: zebra ? _surfaceTint : PdfColors.white,
      ),
      verticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                formatDateFr(tx.date),
                style: pw.TextStyle(
                  fontSize: 8.2,
                  color: _ink,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (tx.time.trim().isNotEmpty)
                pw.Text(
                  tx.time,
                  style: const pw.TextStyle(fontSize: 7.2, color: _muted),
                ),
            ],
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            alignment: pw.Alignment.center,
            decoration: pw.BoxDecoration(
              color: typeBg,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(999)),
            ),
            child: pw.Text(
              typeLabel,
              style: pw.TextStyle(
                fontSize: 7.2,
                color: typeFg,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                tx.category,
                style: pw.TextStyle(
                  fontSize: 8.6,
                  color: _ink,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (showDetail) ...[
                pw.SizedBox(height: 1.5),
                pw.Text(
                  desc,
                  style: const pw.TextStyle(fontSize: 7.8, color: _muted),
                ),
              ],
            ],
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: pw.Text(
            '$sign${formatXof(tx.amount)}',
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(
              fontSize: 8.6,
              color: isIncome ? _income : (isExpense ? _expense : _ink),
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}
