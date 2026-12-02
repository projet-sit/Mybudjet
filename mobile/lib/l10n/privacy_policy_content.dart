import 'app_localizations.dart';

class PrivacySectionCopy {
  const PrivacySectionCopy(this.title, this.paragraphs);

  final String title;
  final List<String> paragraphs;
}

class PrivacyPolicyCopy {
  const PrivacyPolicyCopy({
    required this.title,
    required this.updated,
    required this.sections,
  });

  final String title;
  final String updated;
  final List<PrivacySectionCopy> sections;

  static PrivacyPolicyCopy forLocale(AppLocalizations l10n) {
    if (!l10n.localeName.startsWith('en')) return _french;
    return _english;
  }

  static const french = _french;
  static const _french = PrivacyPolicyCopy(
    title: 'MYBUDGET — Politique de confidentialité',
    updated: 'Dernière mise à jour : 2 décembre 2026',
    sections: [
      PrivacySectionCopy('Introduction', [
        'La présente politique décrit quelles données l’application MYBUDGET collecte, comment elles sont utilisées et quels sont vos droits. Elle s’applique à toutes les fonctionnalités de l’application.',
        'MYBUDGET est une application de suivi de revenus et de dépenses : elle ne vous demande aucune information sans rapport avec la gestion de votre budget, et n’affiche aucune publicité.',
      ]),
      PrivacySectionCopy('Données collectées', [
        'Données de compte : le numéro de téléphone utilisé pour la connexion, l’adresse e-mail vérifiée lors de l’inscription, le nom affiché et le mot de passe (stocké sous forme hachée, jamais en clair). Le code de vérification est stocké sous forme hachée et temporairement.',
        'Données de votre budget : vos opérations (type, montant, catégorie, description facultative, date et heure, mode de paiement), vos portefeuilles, catégories personnalisées, budgets par catégorie, épargne et objectifs éventuels.',
        'Espace Entreprise (si utilisé) : coordonnées et logo de l’entreprise, coordonnées et IFU des clients, lignes de devis/factures, montants, paiements, conditions et mentions légales. Ces documents sont enregistrés sur le serveur pour permettre leur consultation et leur gestion.',
        'Données locales sur votre appareil : une copie de vos données récentes (cache pour un fonctionnement hors ligne), la photo de profil si vous en définissez une (stockée uniquement sur l’appareil), vos préférences (thème, langue, alertes de budget, devise) et un jeton de session permettant de rester connecté.',
        'Détection facultative (version APK directe uniquement) : si vous l’activez, Android autorise MyBudget à recevoir les notifications de l’appareil. MyBudget ne traite que les applications que vous avez choisies. Le texte des notifications est analysé temporairement sur l’appareil et n’est ni conservé ni envoyé. Les détections en attente (montant, type, nom de l’application source) sont stockées localement jusqu’à votre confirmation ou suppression.',
        'Données techniques minimales : en cas de plantage, un rapport anonymisé (message d’erreur, écran concerné, version de l’application) est envoyé au serveur pour diagnostic. Aucun identifiant publicitaire, aucune géolocalisation et aucune liste de contacts ne sont collectés.',
      ]),
      PrivacySectionCopy('Utilisation des données', [
        'Les données collectées sont utilisées exclusivement pour faire fonctionner l’application : authentification, affichage de votre portefeuille et de vos opérations, recherche, statistiques, alertes de budget (notifications locales), export PDF de vos opérations et gestion des devis/factures de l’espace Entreprise.',
        'Le jeton de session sert à sécuriser les échanges entre l’application et le serveur. Il est conservé sur l’appareil et renouvelé automatiquement. L’adresse e-mail et le code à usage unique servent à vérifier l’inscription ; le code est envoyé par Resend et la demande temporaire est supprimée après validation ou nettoyage.',
        'La détection de paiements reste facultative et désactivée tant que vous ne l’activez pas. Vous pouvez retirer l’accès dans les réglages Android ou désactiver la fonctionnalité dans le Profil.',
      ]),
      PrivacySectionCopy('Stockage et sécurité', [
        'Vos données sont hébergées sur un serveur sécurisé (base de données PostgreSQL) et échangées via des connexions chiffrées (HTTPS). Les mots de passe sont hachés et ne peuvent être ni lus ni récupérés.',
        'Sur l’appareil, les données de cache sont conservées dans l’espace privé de l’application ; les autres applications ne peuvent pas y accéder. Un résumé de session permet de retrouver vos données en cas de réinstallation, tant que la session est valide.',
        'La sécurité absolue n’existe pas : nous protégeons vos données avec des mesures raisonnables, mais aucun système n’est infaillible.',
      ]),
      PrivacySectionCopy('Partage des données', [
        'Nous ne vendons pas vos données et ne les partageons pas à des fins publicitaires. Le fournisseur d’e-mail configuré sur le serveur (Resend ou Brevo) reçoit l’adresse e-mail et le code à usage unique pour livrer le message de vérification. Les conditions et politiques de confidentialité du fournisseur actif s’appliquent à ce traitement.',
        'Le contenu des notifications, les noms des applications sources et les détections en attente ne sont jamais transmis au serveur. Aucune donnée personnelle n’est transmise à des régies publicitaires, des courtiers en données ou des outils d’analyse tiers.',
        'Le seul partage possible est celui que vous déclenchez vous-même : l’export PDF de vos opérations, si vous choisissez de l’envoyer ou de le partager volontairement via une autre application.',
      ]),
      PrivacySectionCopy('Vos droits', [
        'Export : vous pouvez générer à tout moment un relevé PDF complet de vos opérations depuis le Profil (Exporter mes transactions).',
        'Suppression : vous pouvez supprimer l’intégralité de vos données depuis le Profil → Zone de danger → Supprimer tout. Cette suppression est définitive : vos opérations, vos catégories personnalisées et vos préférences sont effacées du serveur et de l’appareil.',
        'Rectification : vous pouvez modifier ou supprimer chaque opération, renommer vos catégories personnalisées et corriger vos informations à tout moment dans l’application.',
        'Pour exercer tout autre droit, ou pour toute question, utilisez le bouton « Nous contacter » dans le Profil : nous vous répondrons.',
      ]),
      PrivacySectionCopy('Conservation des données', [
        'Vos données sont conservées tant que votre compte est actif et tant que vous utilisez l’application.',
        'Les rapports d’erreurs techniques sont conservés le temps nécessaire au diagnostic, puis supprimés.',
        'La suppression via « Supprimer tout » efface définitivement vos données du serveur et de l’appareil ; la réinitialisation ne peut pas être annulée.',
      ]),
      PrivacySectionCopy('Modification de la politique', [
        'Cette politique peut évoluer (nouvelles fonctionnalités, obligations légales). La date de dernière mise à jour, affichée en haut de cette page, indique quand elle a été révisée.',
        'En cas de changement substantiel, nous vous en informerons dans l’application avant son entrée en vigueur.',
      ]),
      PrivacySectionCopy('Contact', [
        'Pour toute question relative à la présente politique ou à vos données, utilisez le bouton « Nous contacter » dans le Profil. Nous nous engageons à vous répondre dans un délai raisonnable.',
      ]),
    ],
  );

  static const _english = PrivacyPolicyCopy(
    title: 'MYBUDGET — Privacy policy',
    updated: 'Last updated: December 2, 2026',
    sections: [
      PrivacySectionCopy('Introduction', [
        'This policy explains what data the MYBUDGET app collects, how it is used, and what rights you have. It applies to every feature in the app.',
        'MYBUDGET helps you track income and expenses. It does not ask for information unrelated to managing your budget and displays no advertisements.',
      ]),
      PrivacySectionCopy('Data we collect', [
        'Account data: the phone number used to sign in, the email address verified during registration, your display name, and your password (stored as a hash, never as plain text). The verification code is hashed and kept temporarily.',
        'Budget data: your transactions (type, amount, category, optional description, date and time, payment method), wallets, custom categories, category budgets, savings, and any goals you create.',
        'Business area (if used): your company details and logo, customer contact details and tax IDs, quote/invoice line items, amounts, payments, terms, and legal notices. These documents are stored on the server so you can view and manage them.',
        'Data stored on your device: a copy of recent data for offline use, your profile photo if you choose one (stored only on your device), your preferences (theme, language, budget alerts, and currency), and a session token that keeps you signed in.',
        'Optional detection (direct APK only): if enabled, Android allows MyBudget to receive device notifications. MyBudget processes only apps you select. Notification text is analyzed temporarily on your device and is neither stored nor sent. Pending detections (amount, type, and source app name) are stored locally until you confirm or dismiss them.',
        'Minimal technical data: if the app crashes, an anonymized report (error message, affected screen, and app version) is sent to the server for diagnosis. We do not collect advertising identifiers, location data, or contact lists.',
      ]),
      PrivacySectionCopy('How we use data', [
        'We use collected data only to operate the app: authentication, showing your wallet and transactions, search, statistics, budget alerts through local notifications, PDF transaction exports, and managing business quotes and invoices.',
        'Your session token secures communication between the app and the server. It is kept on your device and renewed automatically. Your email address and one-time code are used to verify registration; Resend delivers the code and the temporary challenge is deleted after verification or cleanup.',
        'Payment detection is optional and stays off until you enable it. You can revoke access in Android settings or turn the feature off in Profile.',
      ]),
      PrivacySectionCopy('Storage and security', [
        'Your data is hosted on a secured server using PostgreSQL and is exchanged over encrypted HTTPS connections. Passwords are hashed and cannot be read or recovered.',
        'On your device, cached data is kept in the app’s private storage and cannot be accessed by other apps. A session record helps restore your data after reinstalling, while your session remains valid.',
        'No system can guarantee absolute security. We use reasonable safeguards to protect your data, but no system is infallible.',
      ]),
      PrivacySectionCopy('Sharing data', [
        'We do not sell your data or share it for advertising. The email provider configured on the server (Resend or Brevo) receives your email address and one-time code to deliver the verification message. The active provider’s terms and privacy policy apply to that processing.',
        'Notification content, source app names, and pending detections are never sent to our server. We do not send personal data to advertising networks, data brokers, or third-party analytics tools.',
        'The only sharing is initiated by you: for example, when you choose to send or share a PDF export of your transactions through another app.',
      ]),
      PrivacySectionCopy('Your rights', [
        'Export: you can generate a complete PDF statement of your transactions at any time from Profile → Export my transactions.',
        'Deletion: you can permanently delete all your data from Profile → Danger zone → Delete all. This removes your transactions, custom categories, and preferences from the server and your device.',
        'Correction: you can edit or delete any transaction, rename your custom categories, and correct your information in the app at any time.',
        'For any other request or question, use the Contact us button in your Profile and we will respond.',
      ]),
      PrivacySectionCopy('Data retention', [
        'We keep your data while your account is active and you continue using the app.',
        'Technical error reports are kept only as long as needed for diagnosis and are then deleted.',
        'Delete all permanently removes your data from the server and your device. This reset cannot be undone.',
      ]),
      PrivacySectionCopy('Policy changes', [
        'This policy may change as features or legal requirements change. The last updated date at the top of this page shows when it was revised.',
        'If a change materially affects you, we will notify you in the app before it takes effect.',
      ]),
      PrivacySectionCopy('Contact', [
        'If you have questions about this policy or your data, use the Contact us button in your Profile. We aim to respond within a reasonable time.',
      ]),
    ],
  );
}
