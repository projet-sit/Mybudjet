import 'package:flutter/material.dart';

class _PrivacySection {
  const _PrivacySection(this.title, this.paragraphs);

  final String title;
  final List<String> paragraphs;
}

const _lastUpdated = 'Dernière mise à jour : 29 décembre 2026';

const _sections = <_PrivacySection>[
  _PrivacySection('Introduction', [
    'La présente politique décrit quelles données l’application MYBUDGET collecte, comment elles sont utilisées et quels sont vos droits. Elle s’applique à toutes les fonctionnalités de l’application.',
    'MYBUDGET est une application de suivi de revenus et de dépenses : elle ne vous demande aucune information sans rapport avec la gestion de votre budget, et n’affiche aucune publicité.',
  ]),
  _PrivacySection('Données collectées', [
    'Données de compte : l’adresse e-mail utilisée pour la connexion et l’inscription, le nom affiché et le mot de passe (stocké sous forme hachée, jamais en clair). Le code de vérification envoyé par e-mail est stocké sous forme hachée et temporairement.',
    'Données de votre budget : vos opérations (type, montant, catégorie, description facultative, date et heure, mode de paiement), vos portefeuilles, budgets par catégorie et épargne.',
    'Données locales sur votre appareil : une copie de vos données récentes (cache pour un fonctionnement hors ligne), vos préférences (thème et alertes) et un jeton de session permettant de rester connecté.',
    'Données techniques minimales : en cas de plantage, un rapport anonymisé (message d’erreur, écran concerné, version de l’application) est envoyé au serveur pour diagnostic. Aucun identifiant publicitaire, aucune géolocalisation et aucune liste de contacts ne sont collectés.',
  ]),
  _PrivacySection('Utilisation des données', [
    'Les données collectées sont utilisées exclusivement pour faire fonctionner l’application : authentification, vérification de l’adresse e-mail, affichage de votre portefeuille et de vos opérations, recherche, statistiques, budgets, épargne, alertes de budget et export PDF de vos opérations.',
    'Le jeton de session sert à sécuriser les échanges entre l’application et le serveur. Il est conservé sur l’appareil et renouvelé automatiquement. L’adresse e-mail et le code à usage unique servent à vérifier l’inscription ; le code est envoyé par notre fournisseur d’e-mail et la demande temporaire est supprimée après validation ou nettoyage.',
  ]),
  _PrivacySection('Stockage et sécurité', [
    'Vos données sont hébergées sur un serveur sécurisé (base de données PostgreSQL) et échangées via des connexions chiffrées (HTTPS). Les mots de passe sont hachés et ne peuvent être ni lus ni récupérés.',
    'Sur l’appareil, les données de cache sont conservées dans l’espace privé de l’application ; les autres applications ne peuvent pas y accéder.',
    'La sécurité absolue n’existe pas : nous protégeons vos données avec des mesures raisonnables, mais aucun système n’est infaillible.',
  ]),
  _PrivacySection('Partage des données', [
    'Nous ne vendons pas vos données et ne les partageons pas à des fins publicitaires. Le fournisseur d’e-mail configuré sur le serveur (Resend ou Brevo) reçoit l’adresse e-mail et le code à usage unique pour livrer le message de vérification. Les conditions et politiques de confidentialité du fournisseur actif s’appliquent à ce traitement.',
    'Aucune donnée personnelle n’est transmise à des régies publicitaires, des courtiers en données ou des outils d’analyse tiers.',
    'Le seul partage possible est celui que vous déclenchez vous-même : l’export PDF de vos opérations, si vous choisissez de l’envoyer ou de le partager volontairement via une autre application.',
  ]),
  _PrivacySection('Vos droits', [
    'Export : vous pouvez générer à tout moment un relevé PDF de vos opérations depuis le Profil (Exporter mes transactions).',
    'Suppression : vous pouvez supprimer votre compte et toutes vos données depuis le Profil (Supprimer mes données). Cette suppression est définitive : vos opérations, budgets, épargne et préférences sont effacés du serveur et de l’appareil.',
    'Rectification : vous pouvez modifier ou supprimer chaque opération, et réinitialiser vos données à tout moment dans l’application.',
  ]),
  _PrivacySection('Conservation des données', [
    'Vos données sont conservées tant que votre compte est actif et tant que vous utilisez l’application.',
    'Les rapports d’erreurs techniques sont conservés le temps nécessaire au diagnostic, puis supprimés.',
    'La suppression de votre compte efface définitivement vos données du serveur et de l’appareil ; cette opération ne peut pas être annulée.',
  ]),
  _PrivacySection('Modification de la politique', [
    'Cette politique peut évoluer (nouvelles fonctionnalités, obligations légales). La date de dernière mise à jour, affichée en haut de cette page, indique quand elle a été révisée.',
    'En cas de changement substantiel, nous vous en informerons dans l’application avant son entrée en vigueur.',
  ]),
  _PrivacySection('Contact', [
    'Pour toute question relative à la présente politique ou à vos données, contactez le support MyBudget depuis la fiche de l’application. Nous nous engageons à vous répondre dans un délai raisonnable.',
  ]),
];

/// Politique de confidentialité (texte statique, français).
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Politique de confidentialité')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          children: [
            Text(
              'MYBUDGET — Politique de confidentialité',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: scheme.onSurface,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _lastUpdated,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            for (final section in _sections) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      section.title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < section.paragraphs.length; i++) ...[
                      Text(
                        section.paragraphs[i],
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.55,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (i < section.paragraphs.length - 1)
                        const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
