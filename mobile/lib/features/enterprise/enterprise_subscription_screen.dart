import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/money.dart';
import 'subscription_repository.dart';

/// Abonnement de l'espace entreprise.
///
/// Le paiement réel passe par une session de checkout SasPay ouverte dans le
/// navigateur. L'abonnement n'est jamais activé depuis cet écran : le serveur
/// vérifie le paiement (webhook signé ou statut de session) puis active.
/// L'écran se contente de refléter l'état réel et de rafraîchir.
class EnterpriseSubscriptionScreen extends ConsumerStatefulWidget {
  const EnterpriseSubscriptionScreen({super.key});

  @override
  ConsumerState<EnterpriseSubscriptionScreen> createState() =>
      _EnterpriseSubscriptionScreenState();
}

class _EnterpriseSubscriptionScreenState
    extends ConsumerState<EnterpriseSubscriptionScreen>
    with WidgetsBindingObserver {
  SubscriptionStatus? _status;
  List<SubscriptionPlan> _plans = const [];
  List<SubscriptionPayment> _payments = const [];
  bool _loading = true;
  String? _error;
  bool _creating = false;
  String? _pendingPaymentId;
  Timer? _poll;

  bool get _english => Localizations.localeOf(context).languageCode == 'en';
  String tr(String fr, String en) => _english ? en : fr;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load(silent: true);
      _checkPending(silent: true);
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        SubscriptionRepository.instance.status(),
        SubscriptionRepository.instance.plans(),
        SubscriptionRepository.instance.payments(),
      ]);
      if (!mounted) return;
      setState(() {
        _status = results[0] as SubscriptionStatus;
        _plans = results[1] as List<SubscriptionPlan>;
        _payments = results[2] as List<SubscriptionPayment>;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) {
          _error = tr(
            'Impossible de charger ton abonnement. Vérifie ta connexion.',
            'Unable to load your subscription. Check your connection.',
          );
        }
      });
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _choose(SubscriptionPlan plan) async {
    if (_creating) return;
    setState(() => _creating = true);
    try {
      final payment = await SubscriptionRepository.instance.checkout(plan.id);
      if (payment.isPaid) {
        // Offre gratuite : activation serveur immédiate, aucun paiement.
        await _load(silent: true);
        _snack(tr('Offre activée.', 'Plan activated.'));
        return;
      }
      final url = payment.checkoutUrl;
      if (url == null || url.isEmpty) {
        _snack(tr(
          'Le paiement n’est pas disponible pour le moment. Réessaie plus tard.',
          'Payment is unavailable right now. Try again later.',
        ));
        return;
      }
      final uri = Uri.tryParse(url);
      if (uri == null) {
        _snack(tr('Lien de paiement invalide.', 'Invalid payment link.'));
        return;
      }
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        _snack(tr(
          'Impossible d’ouvrir la page de paiement.',
          'Unable to open the payment page.',
        ));
        return;
      }
      if (!mounted) return;
      setState(() => _pendingPaymentId = payment.id);
      _startPolling();
    } catch (_) {
      _snack(tr(
        'Paiement impossible pour le moment. Vérifie ta connexion puis réessaie.',
        'Payment could not start. Check your connection and try again.',
      ));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _checkPending(silent: true),
    );
  }

  Future<void> _checkPending({bool silent = false}) async {
    final id = _pendingPaymentId;
    if (id == null) return;
    try {
      final payment = await SubscriptionRepository.instance.payment(id);
      if (!mounted) return;
      if (payment.isPending) return;
      _poll?.cancel();
      setState(() => _pendingPaymentId = null);
      await _load(silent: true);
      if (payment.isPaid) {
        _snack(tr(
          'Paiement confirmé, abonnement activé.',
          'Payment confirmed, subscription activated.',
        ));
      } else {
        _snack(tr(
          'Le paiement n’a pas abouti. Tu peux réessayer.',
          'The payment did not complete. You can try again.',
        ));
      }
    } catch (_) {
      if (!silent) {
        _snack(tr(
          'Vérification impossible pour le moment.',
          'Unable to verify the payment right now.',
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.offWhite,
      appBar: AppBar(
        title: Text(tr('Abonnement', 'Subscription')),
        actions: [
          IconButton(
            onPressed: _loading ? null : () => _load(),
            tooltip: tr('Rafraîchir', 'Refresh'),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () => _load(silent: true),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  if (_error != null) _errorCard(_error!),
                  _statusCard(),
                  if (_pendingPaymentId != null) ...[
                    const SizedBox(height: 12),
                    _pendingCard(),
                  ],
                  const SizedBox(height: 20),
                  Text(
                    _status?.isSubscribed == true
                        ? tr('Changer d’offre', 'Change plan')
                        : tr('Choisir une offre', 'Choose a plan'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_plans.isEmpty)
                    _emptyCard(tr(
                      'Aucune offre n’est disponible pour le moment.',
                      'No plan is available right now.',
                    ))
                  else
                    ..._plans.map(_planCard),
                  const SizedBox(height: 20),
                  Text(
                    tr('Historique des paiements', 'Payment history'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_payments.isEmpty)
                    _emptyCard(tr(
                      'Aucun paiement pour le moment.',
                      'No payment yet.',
                    ))
                  else
                    ..._payments.map(_paymentTile),
                ],
              ),
            ),
    );
  }

  Widget _statusCard() {
    final status = _status;
    final scheme = Theme.of(context).colorScheme;
    if (status == null) {
      return _emptyCard(tr(
        'Complète d’abord le profil de ton entreprise.',
        'Complete your business profile first.',
      ));
    }
    late final Color accent;
    late final IconData icon;
    late final String title;
    late final String subtitle;
    if (status.isSubscribed) {
      accent = AppColors.incomeGreen;
      icon = Icons.verified_outlined;
      title = tr('Abonnement actif', 'Active subscription');
      subtitle = [
        if (status.planName != null) status.planName!,
        if (status.endsAt != null)
          tr(
            'Jusqu’au ${DateFormatUtil.formatDate(status.endsAt!)}',
            'Until ${DateFormatUtil.formatDate(status.endsAt!)}',
          ),
      ].where((e) => e.isNotEmpty).join(' · ');
    } else if (status.isTrial) {
      accent = scheme.primary;
      icon = Icons.workspace_premium_outlined;
      title = tr(
        'Essai gratuit — ${status.trialDaysLeft} jours restants',
        'Free trial — ${status.trialDaysLeft} days left',
      );
      subtitle = status.trialEndsAt == null
          ? tr(
              'Accès complet, sans paiement pendant l’essai.',
              'Full access, no payment during the trial.',
            )
          : tr(
              'Fin de l’essai le ${DateFormatUtil.formatDate(status.trialEndsAt!)}. Aucune donnée n’est supprimée.',
              'Trial ends on ${DateFormatUtil.formatDate(status.trialEndsAt!)}. No data is deleted.',
            );
    } else {
      accent = AppColors.warning;
      icon = Icons.lock_clock_outlined;
      title = tr('Abonnement requis', 'Subscription required');
      subtitle = tr(
        'Ton essai est terminé. Tes données restent conservées : choisis une offre pour retrouver l’accès complet.',
        'Your trial is over. Your data is kept: choose a plan to restore full access.',
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: accent.withValues(alpha: 0.14),
            child: Icon(icon, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pendingCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr(
                    'Paiement en attente de confirmation…',
                    'Payment awaiting confirmation…',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'Après avoir payé dans le navigateur, reviens ici : l’activation est vérifiée automatiquement côté serveur.',
              'After paying in your browser, come back here: activation is verified automatically on the server.',
            ),
            style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              onPressed: () => _checkPending(),
              child: Text(tr('J’ai payé — vérifier', 'I paid — verify')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _planCard(SubscriptionPlan plan) {
    final scheme = Theme.of(context).colorScheme;
    final price = plan.isFree
        ? tr('Gratuit', 'Free')
        : formatMoney(plan.priceXof);
    final period = plan.isYearly
        ? tr('/ an', '/ year')
        : tr('/ mois', '/ month');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              Text(
                plan.isFree ? price : '$price $period',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
          if (plan.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              plan.description,
              style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            ),
          ],
          if (plan.features.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...plan.features.map(
              (feature) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.check_circle_outline,
                      size: 16,
                      color: AppColors.incomeGreen,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        feature,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _creating ? null : () => _choose(plan),
              child: _creating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      plan.isFree
                          ? tr('Activer', 'Activate')
                          : tr('Payer avec SasPay', 'Pay with SasPay'),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _paymentTile(SubscriptionPayment payment) {
    final (label, color) = switch (payment.status) {
      'paid' => (tr('Payé', 'Paid'), AppColors.incomeGreen),
      'pending' => (tr('En attente', 'Pending'), AppColors.warning),
      'failed' => (tr('Échoué', 'Failed'), AppColors.expenseRed),
      'cancelled' => (tr('Annulé', 'Cancelled'), AppColors.textMuted),
      'expired' => (tr('Expiré', 'Expired'), AppColors.textMuted),
      _ => (payment.status, AppColors.textMuted),
    };
    final date = payment.paidAt ?? payment.createdAt;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.14),
          child: Icon(Icons.receipt_long_outlined, color: color, size: 20),
        ),
        title: Text(
          formatMoney(payment.amountXof),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        subtitle: Text(
          [
            label,
            if (date != null) DateFormatUtil.formatDate(date),
          ].join(' · '),
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
        trailing: payment.isPending
            ? IconButton(
                tooltip: tr('Vérifier', 'Verify'),
                onPressed: () {
                  setState(() => _pendingPaymentId = payment.id);
                  _checkPending();
                },
                icon: const Icon(Icons.refresh, size: 20),
              )
            : null,
      ),
    );
  }

  Widget _errorCard(String message) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.expenseRed.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.expenseRed.withValues(alpha: 0.3)),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline, color: AppColors.expenseRed, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: const TextStyle(fontSize: 12.5))),
      ],
    ),
  );

  Widget _emptyCard(String message) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.line),
    ),
    child: Text(
      message,
      style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
    ),
  );
}
