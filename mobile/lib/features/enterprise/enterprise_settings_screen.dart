import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import 'enterprise_models.dart';
import 'enterprise_profile_screen.dart';
import 'enterprise_repository.dart';
import 'enterprise_report_service.dart';

class EnterpriseSettingsScreen extends StatefulWidget {
  const EnterpriseSettingsScreen({super.key});

  @override
  State<EnterpriseSettingsScreen> createState() =>
      _EnterpriseSettingsScreenState();
}

class _EnterpriseSettingsScreenState extends State<EnterpriseSettingsScreen> {
  bool _busy = false;
  bool get _english => Localizations.localeOf(context).languageCode == 'en';
  String tr(String fr, String en) => _english ? en : fr;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tr('Paramètres entreprise', 'Business settings')),
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.business_outlined),
                title: Text(
                  tr('Profil et facturation', 'Business profile and billing'),
                ),
                subtitle: Text(
                  tr(
                    'Coordonnées, logo, devise et moyens de paiement',
                    'Company details, logo, currency and payment methods',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _editProfile,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(tr('Devis et factures', 'Quotes and invoices')),
                subtitle: Text(
                  tr(
                    'Créer des documents, suivre les paiements',
                    'Create documents and track payments',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/enterprise'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(tr('Trésorerie', 'Treasury')),
                subtitle: Text(
                  tr(
                    'Comptes et transactions professionnels',
                    'Business accounts and transactions',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/enterprise/home'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.groups_outlined),
                title: Text(tr('Collaborateurs', 'Collaborators')),
                subtitle: Text(
                  tr(
                    'Inviter et gérer les accès',
                    'Invite people and manage access',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/enterprise/collaborators'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _exportPdf,
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: Text(tr('Exporter un rapport PDF', 'Export PDF report')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy ? null : _exportCsv,
          icon: const Icon(Icons.table_chart_outlined),
          label: Text(
            tr(
              'Exporter les transactions en CSV',
              'Export transactions as CSV',
            ),
          ),
        ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(Icons.manage_accounts_outlined),
            title: Text(tr('Compte et sécurité', 'Account and security')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/account/settings'),
          ),
        ),
      ],
    ),
  );

  Future<void> _editProfile() async {
    await Navigator.of(context).push<EnterpriseProfile>(
      MaterialPageRoute(builder: (_) => const EnterpriseProfileScreen()),
    );
  }

  Future<void> _exportPdf() async {
    setState(() => _busy = true);
    try {
      final profile = await EnterpriseRepository.instance.getProfile();
      if (profile == null) {
        throw StateError(
          'Configure le profil entreprise avant de créer un rapport.',
        );
      }
      final accounts = await EnterpriseRepository.instance.listAccounts();
      final transactions = await EnterpriseRepository.instance
          .listTransactions();
      final summary = await EnterpriseRepository.instance.summary();
      final path = await EnterpriseReportService.saveFinanceReport(
        profile: profile,
        accounts: accounts,
        transactions: transactions.transactions,
        summary: summary,
      );
      await Share.shareXFiles([
        XFile(path),
      ], subject: tr('Rapport financier', 'Financial report'));
    } catch (error) {
      if (mounted) _message(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportCsv() async {
    setState(() => _busy = true);
    try {
      final transactions = await EnterpriseRepository.instance
          .listTransactions();
      final summary = await EnterpriseRepository.instance.summary();
      final csv = EnterpriseReportService.exportFinanceCSV(
        transactions: transactions.transactions,
        summary: summary,
      );
      await Share.share(csv, subject: 'MyBudget Enterprise CSV');
    } catch (error) {
      if (mounted) _message(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));
}
