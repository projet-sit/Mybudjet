import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../providers/space_provider.dart';
import 'enterprise_documents_screen.dart';
import 'enterprise_models.dart';
import 'enterprise_profile_screen.dart';
import 'enterprise_repository.dart';
import 'enterprise_treasury_screen.dart';

/// Coquille de l'espace entreprise : tableau de bord (essai, chiffre
/// d’affaires, documents), Trésorerie, onglet Factures et onglet Profil.
///
/// Séparée de l'espace personnel (`MainShell`) : mêmes données, isolation
/// stricte des écrans. On revient à l'espace personnel via le switcher du
/// profil.
class EnterpriseShellScreen extends ConsumerStatefulWidget {
  const EnterpriseShellScreen({super.key});

  @override
  ConsumerState<EnterpriseShellScreen> createState() =>
      _EnterpriseShellScreenState();
}

class _EnterpriseShellScreenState extends ConsumerState<EnterpriseShellScreen> {
  int _tab = 0;
  EnterpriseProfile? _profile;
  List<EnterpriseDocument> _documents = [];
  List<EnterpriseAccount> _accounts = [];
  FinanceSummary? _finance;
  bool _loading = true;

  /// Vrai quand le serveur refuse l'accès faute d'abonnement valide (essai
  /// terminé). Les données restent conservées : on propose simplement les
  /// offres, sans jamais supprimer ni masquer définitivement l'historique.
  bool _subscriptionRequired = false;

  bool get _english => Localizations.localeOf(context).languageCode == 'en';
  String tr(String fr, String en) => _english ? en : fr;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    EnterpriseProfile? profile;
    List<EnterpriseAccount> accounts = const [];
    try {
      profile = await EnterpriseRepository.instance.getProfile();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    var documents = <EnterpriseDocument>[];
    var subscriptionRequired = false;
    if (profile != null) {
      try {
        documents = await EnterpriseRepository.instance.listDocuments();
      } catch (error) {
        // 403 ENTERPRISE_SUBSCRIPTION_REQUIRED : l'essai est terminé. On
        // affiche les offres au lieu d'une erreur muette ; les données sont
        // intactes et redeviennent accessibles dès l'activation d'une offre.
        subscriptionRequired = _isSubscriptionRequired(error);
      }
      try {
        accounts = await EnterpriseRepository.instance.listAccounts();
      } catch (_) {
        // La trésorerie est consultable en lecture seule une fois l'essai
        // terminé ; un échec ici ne doit pas masquer le tableau de bord.
      }
      try {
        _finance = await EnterpriseRepository.instance.summary();
      } catch (_) {
        // Le résumé financier est consultable une fois l'essai terminé ;
        // l'absence de résumé ne doit pas masquer le tableau de bord.
      }
    }

    if (!mounted) return;
    setState(() {
      _profile = profile;
      _documents = documents;
      _accounts = accounts;
      _subscriptionRequired = subscriptionRequired;
      _loading = false;
    });
  }

  bool _isSubscriptionRequired(Object error) {
    if (error is! DioException) return false;
    if (error.response?.statusCode != 403) return false;
    final data = error.response?.data;
    if (data is! Map) return false;
    final payload = data['error'];
    return payload is Map &&
        payload['code'] == 'ENTERPRISE_SUBSCRIPTION_REQUIRED';
  }

  Future<void> _openSubscription() async {
    await context.push('/enterprise/subscription');
    if (!mounted) return;
    await _load();
  }

  Future<void> _editProfile() async {
    final result = await Navigator.of(context).push<EnterpriseProfile>(
      MaterialPageRoute(builder: (_) => const EnterpriseProfileScreen()),
    );
    if (result != null) {
      await _load();
      await ref.read(spacesProvider.notifier).refresh();
    }
  }

  /// Revenir à l'espace personnel (choix local immédiat + synchro serveur).
  Future<void> _switchToPersonal() async {
    await ref
        .read(activeSpaceProvider.notifier)
        .set(ActiveSpaceNotifier.personal);
    try {
      await ref
          .read(spacesProvider.notifier)
          .select(ActiveSpaceNotifier.personal);
    } catch (_) {
      // Hors ligne : le choix local suffit (rétabli par GET /spaces).
    }
    if (!mounted) return;
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pages = <Widget>[
      _dashboard(scheme),
      const EnterpriseTreasuryScreen(),
      const EnterpriseDocumentsScreen(),
      _profileTab(scheme),
    ];
    return Scaffold(
      backgroundColor: AppColors.offWhite,
      body: SafeArea(
        child: IndexedStack(index: _tab, children: pages),
      ),
      bottomNavigationBar: _bottomBar(scheme),
    );
  }

  // ---------------------------------------------------------------- dashboard

  Widget _dashboard(ColorScheme scheme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final profile = _profile;
    if (profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.business_outlined, size: 54, color: scheme.primary),
              const SizedBox(height: 14),
              Text(
                tr('Profil entreprise manquant', 'Business profile missing'),
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _editProfile,
                icon: const Icon(Icons.settings_outlined),
                label: Text(tr('Configurer', 'Set up')),
              ),
            ],
          ),
        ),
      );
    }

    final invoices = _documents.where((d) => d.documentType == 'invoice');
    var collected = 0;
    var due = 0;
    var overdue = 0;
    for (final doc in invoices) {
      collected += doc.paidXof;
      if (doc.status == 'sent' || doc.status == 'overdue') {
        due += doc.balanceDueXof;
      }
      if (doc.status == 'overdue') overdue++;
    }

    // Métriques Pro : CA, dépenses, bénéfice, trésorerie, créances, dettes.
    // Tous les montants restent des entiers XOF (jamais de flottants).
    final caXof = collected;
    final expenseXof = _finance?.expenseXof ?? 0;
    final profitXof = caXof - expenseXof;
    final treasuryXof = _finance?.balanceXof ??
        _accounts.fold<int>(0, (sum, account) => sum + account.balance);
    final payablesXof = _accounts
        .where((account) => account.balance < 0)
        .fold<int>(0, (sum, account) => sum - account.balance);

    final trial = profile.trial;
    final trialActive = trial?['active'] == true;
    final daysLeft = (trial?['daysLeft'] as num?)?.toInt() ?? 0;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // En-tête.
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name.isEmpty
                          ? tr('Mon entreprise', 'My business')
                          : profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr('Espace entreprise', 'Business space'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _editProfile,
                tooltip: tr('Profil entreprise', 'Business profile'),
                icon: const Icon(Icons.settings_outlined),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Bandeau d'essai / abonnement.
          if (trial != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: trialActive
                    ? AppColors.incomeGreen.withValues(alpha: 0.10)
                    : AppColors.warning.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: trialActive
                      ? AppColors.incomeGreen.withValues(alpha: 0.4)
                      : AppColors.warning.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    trialActive
                        ? Icons.workspace_premium_outlined
                        : Icons.hourglass_bottom_outlined,
                    color: trialActive
                        ? AppColors.incomeGreen
                        : AppColors.warning,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          trialActive
                              ? tr(
                                  'Essai gratuit — $daysLeft jours restants',
                                  'Free trial — $daysLeft days left',
                                )
                              : tr(
                                  'Essai terminé — souscrivez pour continuer',
                                  'Trial over — subscribe to continue',
                                ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          trialActive
                              ? tr(
                                  'Aucune donnée ne sera supprimée à la fin de l’essai.',
                                  'No data will be deleted at the end of the trial.',
                                )
                              : tr(
                                  'Vos documents et données restent consultables.',
                                  'Your documents and data remain accessible.',
                                ),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          // Abonnement requis : l'essai est terminé, l'accès métier est bloqué
          // côté serveur mais toutes les données restent conservées.
          if (_subscriptionRequired) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.lock_clock_outlined,
                        color: AppColors.warning,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr(
                            'Abonnement requis pour continuer',
                            'Subscription required to continue',
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr(
                      'Ton essai est terminé. Tes documents, clients et finances sont conservés : active une offre pour retrouver l’accès complet.',
                      'Your trial is over. Your documents, clients and finances are kept: activate a plan to restore full access.',
                    ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _openSubscription,
                      icon: const Icon(Icons.workspace_premium_outlined, size: 18),
                      label: Text(tr('Voir les offres', 'See plans')),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          // Métriques Pro : CA, dépenses, bénéfice, trésorerie, créances, dettes.
          Row(
            children: [
              Expanded(
                child: _metricCard(
                  tr('Chiffre d’affaires', 'Revenue'),
                  formatMoney(caXof),
                  Icons.trending_up_rounded,
                  AppColors.incomeGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _metricCard(
                  tr('Dépenses', 'Expenses'),
                  formatMoney(expenseXof),
                  Icons.trending_down_rounded,
                  AppColors.expenseRed,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _metricCard(
                  tr('Bénéfice', 'Profit'),
                  formatMoney(profitXof),
                  Icons.account_balance_wallet_outlined,
                  scheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _metricCard(
                  tr('Trésorerie', 'Treasury'),
                  formatMoney(treasuryXof),
                  Icons.account_balance_wallet_outlined,
                  AppColors.deepGreenDark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _metricCard(
                  tr('Créances', 'Receivables'),
                  formatMoney(due),
                  Icons.pending_actions_outlined,
                  AppColors.deepGreenDark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _metricCard(
                  tr('Dettes', 'Payables'),
                  formatMoney(payablesXof),
                  Icons.receipt_long_outlined,
                  AppColors.warning,
                ),
              ),
            ],
          ),
          if (overdue > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.expenseRed.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.expenseRed.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: AppColors.expenseRed,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr(
                        '$overdue facture(s) en retard',
                        '$overdue overdue invoice(s)',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.expenseRed,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          // Actions rapides.
          Text(
            tr('Actions rapides', 'Quick actions'),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 10),
          _actionTile(
            icon: Icons.account_balance_wallet_outlined,
            title: tr('Trésorerie', 'Treasury'),
            subtitle: tr(
              'Comptes pro, revenus et dépenses',
              'Business accounts, income and expenses',
            ),
            onTap: () => setState(() => _tab = 1),
          ),
          _actionTile(
            icon: Icons.receipt_long_outlined,
            title: tr('Gérer mes factures', 'Manage invoices'),
            subtitle: tr(
              'Devis, factures, paiements et PDF',
              'Quotes, invoices, payments and PDFs',
            ),
            onTap: () => setState(() => _tab = 2),
          ),
          _actionTile(
            icon: Icons.business_outlined,
            title: tr('Profil et personnalisation', 'Profile and branding'),
            subtitle: tr(
              'Logo, modèle, devise, coordonnées',
              'Logo, template, currency, details',
            ),
            onTap: _editProfile,
          ),
          _actionTile(
            icon: Icons.workspace_premium_outlined,
            title: tr('Abonnement et paiements', 'Subscription and payments'),
            subtitle: tr(
              'Essai, offres, historique des paiements',
              'Trial, plans, payment history',
            ),
            onTap: _openSubscription,
          ),
          _actionTile(
            icon: Icons.swap_horiz_rounded,
            title: tr('Revenir à l’espace personnel', 'Back to personal space'),
            subtitle: tr(
              'Vos finances personnelles restent intactes',
              'Your personal finances stay untouched',
            ),
            onTap: _switchToPersonal,
          ),
        ],
      ),
    );
  }

  Widget _metricCard(String label, String value, IconData icon, Color color) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.line),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 8),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
      );

  Widget _actionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.line),
    ),
    child: ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: AppColors.deepGreenLight.withValues(alpha: 0.14),
        child: Icon(icon, color: AppColors.deepGreenDark, size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
      ),
      trailing: const Icon(Icons.chevron_right, color: AppColors.textMuted),
    ),
  );

  // ------------------------------------------------------------------ profil

  Widget _profileTab(ColorScheme scheme) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final profile = _profile;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          tr('Paramètres de l’entreprise', 'Business settings'),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 12),
        if (profile != null)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                if (profile.sector.isNotEmpty)
                  Text(
                    profile.sector,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textMuted,
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (profile.countryCode.isNotEmpty)
                      _infoChip(profile.countryCode),
                    if (profile.currency.isNotEmpty)
                      _infoChip(profile.currency),
                    if (profile.template.isNotEmpty)
                      _infoChip(profile.template),
                  ],
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              children: [
                const Icon(Icons.business_outlined, color: AppColors.textMuted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr('Profil non configuré', 'Profile not configured'),
                  ),
                ),
                FilledButton(
                  onPressed: _editProfile,
                  child: Text(tr('Configurer', 'Set up')),
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        _actionTile(
          icon: Icons.tune_outlined,
          title: tr('Paramètres de l’entreprise', 'Business settings'),
          subtitle: tr(
            'Préférences de l’espace entreprise',
            'Business space preferences',
          ),
          onTap: () => context.push('/enterprise/settings'),
        ),
        _actionTile(
          icon: Icons.edit_outlined,
          title: tr('Modifier le profil', 'Edit profile'),
          subtitle: tr(
            'Coordonnées, logo, modèle, paiements acceptés',
            'Details, logo, template, accepted payments',
          ),
          onTap: _editProfile,
        ),
        _actionTile(
          icon: Icons.description_outlined,
          title: tr('Mes devis et factures', 'My quotes and invoices'),
          subtitle: tr(
            'Consulter, envoyer, encaisser',
            'Review, send, collect payments',
          ),
          onTap: () => setState(() => _tab = 2),
        ),
        _actionTile(
          icon: Icons.account_balance_wallet_outlined,
          title: tr('Ma trésorerie', 'My treasury'),
          subtitle: tr(
            'Comptes professionnels et transactions',
            'Business accounts and transactions',
          ),
          onTap: () => setState(() => _tab = 1),
        ),
        _actionTile(
          icon: Icons.workspace_premium_outlined,
          title: tr('Abonnement et paiements', 'Subscription and payments'),
          subtitle: tr(
            'Essai, offres, historique et factures',
            'Trial, plans, history and invoices',
          ),
          onTap: _openSubscription,
        ),
        _actionTile(
          icon: Icons.swap_horiz_rounded,
          title: tr('Changer d’espace', 'Switch space'),
          subtitle: tr(
            'Revenir à l’espace personnel',
            'Back to the personal space',
          ),
          onTap: _switchToPersonal,
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton.icon(
            onPressed: _switchToPersonal,
            icon: const Icon(Icons.person_outline, size: 18),
            label: Text(
              tr('Espace personnel', 'Personal space'),
              style: const TextStyle(color: AppColors.deepGreenDark),
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoChip(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: AppColors.offWhite,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: AppColors.line),
    ),
    child: Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: AppColors.textDark,
      ),
    ),
  );

  // ------------------------------------------------------------ navigation

  Widget _bottomBar(ColorScheme scheme) {
    Widget item(int index, IconData icon, IconData activeIcon, String label) {
      final selected = _tab == index;
      return InkWell(
        onTap: () => setState(() => _tab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? activeIcon : icon,
                size: 23,
                color: selected ? scheme.primary : AppColors.textMuted,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? scheme.primary : AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: item(
              0,
              Icons.dashboard_outlined,
              Icons.dashboard,
              tr('Accueil', 'Home'),
            ),
          ),
          Expanded(
            child: item(
              1,
              Icons.account_balance_wallet_outlined,
              Icons.account_balance_wallet,
              tr('Trésorerie', 'Treasury'),
            ),
          ),
          Expanded(
            child: item(
              2,
              Icons.receipt_long_outlined,
              Icons.receipt_long,
              tr('Factures', 'Invoices'),
            ),
          ),
          Expanded(
            child: item(
              3,
              Icons.settings_outlined,
              Icons.settings,
              tr('Profil', 'Profile'),
            ),
          ),
        ],
      ),
    );
  }
}
