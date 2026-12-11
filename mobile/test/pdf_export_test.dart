import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:mybudget/models/transaction.dart';
import 'package:mybudget/services/transaction_pdf_export_service.dart';

Transaction _tx({
  required String id,
  required String type,
  int amount = 5000,
  String category = 'Alimentation',
  String? description,
}) =>
    Transaction(
      id: id,
      walletId: 'w1',
      type: type,
      amount: amount,
      category: category,
      description: description,
      date: '2026-11-14',
      time: '12:32',
    );

/// Décompresse les flux FlateDecode du PDF et reconstruit le texte lisible
/// à partir des fragments `[(mot)]TJ` écrits par la police Helvetica.
String _extractText(List<int> bytes) {
  final raw = latin1.decode(bytes);
  final out = StringBuffer();
  final stream = RegExp(r'stream\r?\n([\s\S]*?)\r?\nendstream');
  for (final m in stream.allMatches(raw)) {
    final chunk = latin1.encode(m.group(1)!);
    try {
      out.write(latin1.decode(ZLibDecoder().convert(chunk)));
    } catch (_) {
      out.write(m.group(1)!);
    }
    out.write('\n');
  }
  final fragment = RegExp(r'\[\((?:[^()\\]|\\.)*\)\]');
  return fragment
      .allMatches(out.toString())
      .map((m) {
        final inner = m.group(0)!;
        return inner
            .substring(2, inner.length - 2)
            .replaceAll(r'\(', '(')
            .replaceAll(r'\)', ')');
      })
      .join(' ');
}

List<Transaction> _sample() => [
      _tx(id: '1', type: 'expense', description: 'Courses'),
      _tx(id: '2', type: 'income', category: 'Salaire', description: 'Virement'),
      _tx(id: '3', type: 'savings_deposit', category: 'Épargne'),
    ];

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
    await initializeDateFormatting('en_US');
  });

  test('buildPdfBytes génère un PDF valide avec du contenu réel', () async {
    final bytes = await TransactionPdfExportService.buildPdfBytes(
      walletName: 'Mon budget',
      displayName: 'E2E Testeur',
      transactions: [
        _tx(id: '1', type: 'expense', description: 'Courses'),
        _tx(id: '2', type: 'income', category: 'Salaire', description: 'Virement'),
        _tx(id: '3', type: 'savings_deposit', category: 'Épargne'),
      ],
    );

    expect(bytes.length, greaterThan(1500), reason: 'un PDF avec contenu doit dépasser la taille d’en-tête');

    // Signature PDF (le contenu est compressé FlateDecode, on vérifie l’en-tête)
    final header = String.fromCharCodes(bytes.take(5));
    expect(header, '%PDF-');
  });

  test('buildPdfBytes génère un PDF valide même sans transaction', () async {
    final bytes = await TransactionPdfExportService.buildPdfBytes(
      walletName: 'Mon budget',
      transactions: const [],
    );
    final header = String.fromCharCodes(bytes.take(5));
    expect(header, '%PDF-');
    expect(bytes.length, greaterThan(800));
  });

  test('le PDF français garde les libellés et dates en français', () async {
    final text = _extractText(await TransactionPdfExportService.buildPdfBytes(
      walletName: 'Mon budget',
      displayName: 'E2E Testeur',
      transactions: _sample(),
    ));

    expect(text, contains('Relevé des opérations'));
    expect(text, contains('GÉNÉRÉ LE'));
    expect(text, contains('PORTEFEUILLE'));
    expect(text, contains('PÉRIODE 14/11/2026 au 14/11/2026'));
    expect(text, contains('Synthèse'));
    expect(text, contains('TOTAL DES REVENUS'));
    expect(text, contains('TOTAL DES DÉPENSES'));
    expect(text, contains('Détail des opérations'));
    expect(text, contains('Catégorie'));
    // Dates du tableau au format français + types et catégories non traduits.
    expect(text, contains('14/11/2026 Dépense Alimentation'));
    expect(text, contains('14/11/2026 Revenu Salaire'));
    // Aucun libellé anglais en français.
    expect(text, isNot(contains('Operations statement')));
    expect(text, isNot(contains('Transaction details')));
  });

  test('le PDF anglais localise libellés, dates, période et catégories', () async {
    final text = _extractText(await TransactionPdfExportService.buildPdfBytes(
      walletName: 'Mon budget',
      displayName: 'E2E Testeur',
      languageCode: 'en',
      transactions: _sample(),
    ));

    expect(text, contains('Operations statement'));
    expect(text, contains('GENERATED ON'));
    expect(text, contains('WALLET Mon budget'));
    expect(text, contains('ACCOUNT E2E Testeur'));
    expect(text, contains('CURRENCY CFA Franc (FCFA)'));
    // Séparateur de période « au » → « to », dates au format américain.
    expect(text, contains('PERIOD Nov 14, 2026 to Nov 14, 2026'));
    expect(text, contains('TRANSACTIONS 3'));
    expect(text, contains('Summary'));
    expect(text, contains('TOTAL INCOME'));
    expect(text, contains('TOTAL EXPENSES'));
    expect(text, contains('BALANCE'));
    expect(text, contains('Transaction details'));
    expect(text, contains('Category'));
    expect(text, contains('Amount'));
    // Dates du tableau + types et catégories traduits.
    expect(text, contains('Nov 14, 2026 Expense Food'));
    expect(text, contains('Nov 14, 2026 Income Salary'));
    expect(text, contains('Nov 14, 2026 Savings Savings'));
    // Aucun libellé français en anglais.
    expect(text, isNot(contains('Relevé des opérations')));
    expect(text, isNot(contains('Détail des opérations')));
    expect(text, isNot(contains('Total des revenus')));
    expect(text, isNot(contains('14/11/2026')));
  });

  test('le PDF anglais localise aussi le relevé vide', () async {
    final text = _extractText(await TransactionPdfExportService.buildPdfBytes(
      walletName: 'Mon budget',
      languageCode: 'en',
      transactions: const [],
    ));

    expect(text, contains('Operations statement'));
    expect(text, contains('No transactions recorded.'));
    expect(text, contains('All transactions'));
    expect(text, isNot(contains('Aucune opération')));
  });
}
