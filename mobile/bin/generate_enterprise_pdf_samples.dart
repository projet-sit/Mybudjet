import 'dart:io';

import 'package:mybudget/features/enterprise/enterprise_models.dart';
import 'package:mybudget/features/enterprise/enterprise_pdf_service.dart';

Future<void> main() async {
  final profile = EnterpriseProfile(
    name: 'Atelier Kora',
    address: 'Quartier Haie Vive, Cotonou, Bénin',
    phone: '+229 21 00 00 00',
    email: 'contact@atelier-kora.example',
    taxId: 'IFU 3202412345678',
    registrationId: 'RCCM RB/COT/24 A 12345',
    acceptedPayments: const [
      {'type': 'Mobile Money MTN', 'reference': '+229 97 00 00 00'},
      {'type': 'Virement', 'reference': 'Banque Exemple · 01234567890'},
    ],
    accentColor: '#176B5B',
    template: 'modern',
  );
  final font = await File('assets/fonts/Inter.ttf').readAsBytes();
  final directory = Directory('../output/pdf');
  await directory.create(recursive: true);

  final quote = _document(
    id: 'sample-quote',
    type: 'quote',
    number: 'DEV-2026-0001',
    status: 'draft',
    client: const {
      'name': 'Société Étoile',
      'address': 'Akpakpa, Cotonou · Côte d’Ivoire',
      'phone': '+229 90 00 00 00',
      'email': 'achats@etoile.example',
      'taxId': 'IFU 3202400011111',
    },
    lines: [
      _line(
        'Création de supports de communication',
        250000,
        4,
        discount: 50000,
      ),
    ],
    total: 950000,
    subtotal: 1000000,
    discount: 50000,
    tax: 0,
    issueDate: '2026-12-02',
    validUntil: '2026-12-31',
    settings: _settings(template: 'modern', taxBps: 0),
  );
  final paid = _document(
    id: 'sample-paid',
    type: 'invoice',
    number: 'FAC-2026-0001',
    status: 'paid',
    client: {
      'name': List.filled(18, 'Cabinet Horizon').join(' '),
      'address': 'Cadjehoun, Cotonou',
      'phone': '+229 96 10 20 30',
      'email': 'compta@horizon.example',
      'taxId': '',
    },
    lines: [_line('Accompagnement comptable mensuel', 500000, 2)],
    total: 1000000,
    subtotal: 1000000,
    discount: 0,
    tax: 0,
    paid: 1000000,
    dueDate: '2026-12-20',
    issueDate: '2026-12-02',
    settings: _settings(template: 'classic', taxBps: 0),
  );
  final overdueLines = List.generate(
    50,
    (i) => _line(
      'Prestation ${i + 1} — installation, livraison, mise en service et accompagnement sur site',
      25000,
      1,
    ),
  );
  final overdue = _document(
    id: 'sample-overdue',
    type: 'invoice',
    number: 'FAC-2026-0002',
    status: 'overdue',
    client: const {
      'name': 'Entreprise des Collines',
      'address': 'Bohicon, Bénin',
      'phone': '+229 95 22 11 00',
      'email': '',
      'taxId': '',
    },
    lines: overdueLines,
    total: 1250000,
    subtotal: 1250000,
    discount: 0,
    tax: 0,
    paid: 250000,
    dueDate: '2026-11-15',
    issueDate: '2026-10-15',
    settings: _settings(template: 'minimal', taxBps: 0),
  );

  for (final doc in [quote, paid, overdue]) {
    final bytes = await EnterprisePdfService.buildBytes(
      profile: profile,
      document: doc,
      fontBytes: font,
    );
    final name = switch (doc.id) {
      'sample-quote' => 'devis-exemple.pdf',
      'sample-paid' => 'facture-payee-exemple.pdf',
      _ => 'facture-en-retard-exemple.pdf',
    };
    await File('${directory.path}/$name').writeAsBytes(bytes, flush: true);
    stdout.writeln('$name (${bytes.length} bytes)');
  }
}

EnterpriseDocument _document({
  required String id,
  required String type,
  required String number,
  required String status,
  required Map<String, dynamic> client,
  required List<Map<String, dynamic>> lines,
  required int subtotal,
  required int discount,
  required int tax,
  required int total,
  required String issueDate,
  required Map<String, dynamic> settings,
  int paid = 0,
  String? dueDate,
  String? validUntil,
}) => EnterpriseDocument(
  id: id,
  documentType: type,
  number: number,
  status: status,
  issueDate: issueDate,
  dueDate: dueDate,
  validUntil: validUntil,
  client: client,
  lines: lines,
  settings: settings,
  subtotalXof: subtotal,
  discountsXof: discount,
  taxXof: tax,
  totalXof: total,
  paidXof: paid,
  balanceDueXof: total - paid,
);

Map<String, dynamic> _line(
  String description,
  int price,
  int quantity, {
  int discount = 0,
}) => {
  'id': description.hashCode.toString(),
  'description': description,
  'quantityMilli': quantity * 1000,
  'unitPriceXof': price,
  'discountXof': discount,
  'subtotalXof': price * quantity,
  'taxableXof': price * quantity - discount,
};

Map<String, dynamic> _settings({
  required String template,
  required int taxBps,
}) => {
  'notes': '',
  'terms': 'Paiement par Mobile Money ou virement. Merci pour votre confiance.',
  'legalNotice': '',
  'taxBps': taxBps,
  'template': template,
  'accentColor': '#176B5B',
  'language': 'fr',
  'currency': 'XOF',
  'acceptedPayments': const [
    {'type': 'Mobile Money MTN', 'reference': '+229 97 00 00 00'},
    {'type': 'Virement', 'reference': 'Banque Exemple · 01234567890'},
  ],
  'showBranding': true,
};
