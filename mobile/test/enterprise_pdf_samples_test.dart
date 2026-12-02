import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import '../bin/generate_enterprise_pdf_samples.dart' as samples;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'génère trois PDF exemples compacts, dont un document multipage',
    () async {
      await initializeDateFormatting();
      await samples.main();
      final directory = Directory('../output/pdf');
      final expected = {
        'devis-exemple.pdf': 1,
        'facture-payee-exemple.pdf': 1,
        'facture-en-retard-exemple.pdf': 2,
      };

      for (final entry in expected.entries) {
        final file = File(
          '${directory.path}${Platform.pathSeparator}${entry.key}',
        );
        expect(await file.exists(), isTrue, reason: entry.key);
        final bytes = await file.readAsBytes();
        expect(bytes.length, lessThan(500 * 1024), reason: entry.key);
        expect(latin1.decode(bytes.take(4).toList()), '%PDF');
        final source = latin1.decode(bytes, allowInvalid: true);
        final pageCount = RegExp(r'/Type\s*/Page\b').allMatches(source).length;
        expect(pageCount, greaterThanOrEqualTo(entry.value), reason: entry.key);
      }
    },
  );
}
