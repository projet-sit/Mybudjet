import 'package:flutter/material.dart';

import '../../l10n/ui_copy.dart';

/// Donnée d'une question fréquente. Texte intégré à l'application :
/// l'écran fonctionne entièrement hors-ligne, sans aucun appel extérieur.
class FaqItem {
  const FaqItem(this.question, this.answer);
  final String question;
  final String answer;
}

const List<FaqItem> faqItems = [
  FaqItem(
    'À quoi sert un portefeuille ?',
    'Le portefeuille est ton compte principal. Tu y notes tes revenus et tes dépenses, et MyBudget calcule ton solde tout seul. Tu peux en créer un dès l’inscription.',
  ),
  FaqItem(
    'Comment noter une dépense ?',
    'Depuis l’accueil, touche le bouton +. Choisis « Dépense », saisis le montant dans la devise active, la catégorie, puis la date. Valide : la dépense est enregistrée et ton solde se met à jour.',
  ),
  FaqItem(
    'Comment noter un revenu ?',
    'Même principe : bouton +, puis « Revenu ». Saisis le montant, la catégorie (Salaire, Business, Cadeau, Bourse ou Autres) et la date.',
  ),
  FaqItem(
    'Que veut dire « Reste » ?',
    'Le Reste, c’est l’argent réellement disponible : ton solde moins ton épargne. C’est ce montant que tu peux dépenser sans toucher à ta réserve.',
  ),
  FaqItem(
    'À quoi sert l’épargne ?',
    'L’épargne te permet de mettre de côté, dans le même portefeuille, sans créer de compte supplémentaire. Depuis « Mon épargne », tu peux verser, retirer ou tout récupérer en une fois.',
  ),
  FaqItem(
    'À quoi servent mes catégories personnalisées ?',
    'Quand tu touches « Autres » en créant une opération, tu peux écrire le nom de ta catégorie (par exemple Coiffure). Elle apparaît ensuite dans la liste, entre les catégories par défaut et « Autres », et elle est gardée pour la prochaine fois. Les opérations ne sont jamais perdues si la catégorie est supprimée : elles passent en « Autres ».',
  ),
  FaqItem(
    'L’épargne est-elle une dépense ?',
    'Non. Une mise de côté n’apparaît pas dans tes dépenses ni dans tes statistiques de dépenses. Elle reste à part, sous « Épargne ».',
  ),
  FaqItem(
    'Comment fixer un budget par catégorie ?',
    'Va dans l’onglet Budgets, choisis une catégorie (par exemple Alimentation) et un montant limite pour le mois. MyBudget te signale quand tu atteins 50 %, 75 %, 90 % puis 100 % de ton budget.',
  ),
  FaqItem(
    'Comment remettre mes comptes à zéro ?',
    'Profil → Zone de danger → « Supprimer tout ». Tout sera supprimé définitivement : opérations, catégories personnalisées et préférences (devise remise sur FCFA). Ton compte (téléphone et mot de passe) est conservé — tu repars comme un compte neuf. Avant de confirmer, tu peux d’abord télécharger tes données en PDF.',
  ),
  FaqItem(
    'Puis-je utiliser MyBudget sans internet ?',
    'Oui. Tu peux noter une dépense ou un revenu sans réseau : ils sont gardés sur ton téléphone et envoyés automatiquement dès que la connexion revient. Si tes dernières opérations n’apparaissent pas, patiente un instant : elles reviennent à la reconnexion.',
  ),
  FaqItem(
    'Mes données sont-elles privées ?',
    'Oui. Tes données sont liées à ton compte et protégées par ton mot de passe. Personne d’autre n’y a accès. Ne partage jamais ton mot de passe.',
  ),
  FaqItem(
    'Comment changer de téléphone ?',
    'Installe MyBudget sur le nouveau téléphone, puis connecte-toi avec ton numéro et ton mot de passe habituels : ton solde, tes opérations et tes budgets reviennent.',
  ),
  FaqItem(
    'Comment exporter mes données ?',
    'Profil → « Exporter mes transactions » génère un fichier PDF avec tout ton historique, que tu peux partager ou garder. Un export CSV existe aussi pour réutiliser tes données dans un tableur.',
  ),
  FaqItem(
    'J’ai oublié mon mot de passe, que faire ?',
    'Sur l’écran de connexion, touche « Mot de passe oublié » et suis les étapes. Ton mot de passe sera remplacé, et toutes tes sessions seront déconnectées pour des raisons de sécurité.',
  ),
  FaqItem(
    'Comment changer de devise (FCFA, €, \$) ?',
    'Profil → ligne « Devise ». Trois devises : FCFA (XOF, par défaut), Euro (€) et Dollar (\$). Au changement, les montants sont convertis au taux du jour — ton compte reste stocké en FCFA en base.',
  ),
  FaqItem(
    'Comment supprimer mon compte ?',
    'Profil → « Supprimer mes données ». La suppression est définitive : ton compte et toutes tes opérations sont effacés. Pense à exporter ton historique avant, tu ne pourras plus le récupérer.',
  ),
];

const _faqEnglish = <String, String>{
  'À quoi sert un portefeuille ?': 'What is a wallet for?',
  'Le portefeuille est ton compte principal. Tu y notes tes revenus et tes dépenses, et MyBudget calcule ton solde tout seul. Tu peux en créer un dès l’inscription.': 'Your wallet is your main account. Record income and expenses, and MyBudget calculates your balance. You can create one when you sign up.',
  'Comment noter une dépense ?': 'How do I record an expense?',
  'Depuis l’accueil, touche le bouton +. Choisis « Dépense », saisis le montant dans la devise active, la catégorie, puis la date. Valide : la dépense est enregistrée et ton solde se met à jour.': 'On the home screen, tap +. Choose “Expense”, enter the amount in the active currency, category and date. Confirm to save the expense and update your balance.',
  'Comment noter un revenu ?': 'How do I record income?',
  'Même principe : bouton +, puis « Revenu ». Saisis le montant, la catégorie (Salaire, Business, Cadeau, Bourse ou Autres) et la date.': 'Tap +, then “Income”. Enter the amount, category (Salary, Business, Gift, Scholarship or Other) and date.',
  'Que veut dire « Reste » ?': 'What does “Remaining” mean?',
  'Le Reste, c’est l’argent réellement disponible : ton solde moins ton épargne. C’est ce montant que tu peux dépenser sans toucher à ta réserve.': '“Remaining” is the money currently available: your balance minus your savings. This is what you can spend without touching your reserve.',
  'À quoi sert l’épargne ?': 'What are savings for?',
  'L’épargne te permet de mettre de côté, dans le même portefeuille, sans créer de compte supplémentaire. Depuis « Mon épargne », tu peux verser, retirer ou tout récupérer en une fois.': 'Savings let you set money aside in the same wallet, without creating another account. From “My savings”, you can add money, withdraw it, or withdraw everything at once.',
  'À quoi servent mes catégories personnalisées ?': 'What are custom categories for?',
  'Quand tu touches « Autres » en créant une opération, tu peux écrire le nom de ta catégorie (par exemple Coiffure). Elle apparaît ensuite dans la liste, entre les catégories par défaut et « Autres », et elle est gardée pour la prochaine fois. Les opérations ne sont jamais perdues si la catégorie est supprimée : elles passent en « Autres ».': 'When you choose “Other” while adding a transaction, you can enter a category name (for example, Haircut). It will appear in the list next time. Deleting a category never deletes its transactions; they are moved to “Other”.',
  'L’épargne est-elle une dépense ?': 'Do savings count as an expense?',
  'Non. Une mise de côté n’apparaît pas dans tes dépenses ni dans tes statistiques de dépenses. Elle reste à part, sous « Épargne ».': 'No. Money set aside does not appear in expenses or spending statistics. It is tracked separately under “Savings”.',
  'Comment fixer un budget par catégorie ?': 'How do I set a category budget?',
  'Va dans l’onglet Budgets, choisis une catégorie (par exemple Alimentation) et un montant limite pour le mois. MyBudget te signale quand tu atteins 50 %, 75 %, 90 % puis 100 % de ton budget.': 'Open Budgets, choose a category (for example, Food) and a monthly spending limit. MyBudget alerts you when you reach 50%, 75%, 90% and 100% of your budget.',
  'Comment remettre mes comptes à zéro ?': 'How do I reset my accounts?',
  'Profil → Zone de danger → « Supprimer tout ». Tout sera supprimé définitivement : opérations, catégories personnalisées et préférences (devise remise sur FCFA). Ton compte (téléphone et mot de passe) est conservé — tu repars comme un compte neuf. Avant de confirmer, tu peux d’abord télécharger tes données en PDF.': 'Profile → Danger zone → “Delete all”. Transactions, custom categories and preferences will be permanently deleted, and the currency will reset to CFA francs. Your sign-in details remain, so you can start fresh. You can download your data as a PDF first.',
  'Puis-je utiliser MyBudget sans internet ?': 'Can I use MyBudget offline?',
  'Oui. Tu peux noter une dépense ou un revenu sans réseau : ils sont gardés sur ton téléphone et envoyés automatiquement dès que la connexion revient. Si tes dernières opérations n’apparaissent pas, patiente un instant : elles reviennent à la reconnexion.': 'Yes. You can record expenses and income offline. They are saved on your phone and sent automatically when you reconnect. If recent transactions are missing, wait a moment for sync.',
  'Mes données sont-elles privées ?': 'Is my data private?',
  'Oui. Tes données sont liées à ton compte et protégées par ton mot de passe. Personne d’autre n’y a accès. Ne partage jamais ton mot de passe.': 'Yes. Your data is tied to your account and protected by your password. No one else can access it. Never share your password.',
  'Comment changer de téléphone ?': 'How do I change phones?',
  'Installe MyBudget sur le nouveau téléphone, puis connecte-toi avec ton numéro et ton mot de passe habituels : ton solde, tes opérations et tes budgets reviennent.': 'Install MyBudget on your new phone and sign in with your usual phone number and password. Your balance, transactions and budgets will be restored.',
  'Comment exporter mes données ?': 'How do I export my data?',
  'Profil → « Exporter mes transactions » génère un fichier PDF avec tout ton historique, que tu peux partager ou garder. Un export CSV existe aussi pour réutiliser tes données dans un tableur.': 'Profile → “Export my transactions” creates a PDF of your full history that you can share or keep. You can also export CSV for use in a spreadsheet.',
  'J’ai oublié mon mot de passe, que faire ?': 'What should I do if I forgot my password?',
  'Sur l’écran de connexion, touche « Mot de passe oublié » et suis les étapes. Ton mot de passe sera remplacé, et toutes tes sessions seront déconnectées pour des raisons de sécurité.': 'On the sign-in screen, tap “Forgot password” and follow the steps. Your password will be changed and all sessions will be signed out for security.',
  'Comment changer de devise (FCFA, €, \$) ?': 'How do I change currency (CFA francs, €, \$)?',
  'Profil → ligne « Devise ». Trois devises : FCFA (XOF, par défaut), Euro (€) et Dollar (\$). Au changement, les montants sont convertis au taux du jour — ton compte reste stocké en FCFA en base.': 'Profile → “Currency”. Choose CFA francs (XOF, default), euros (€) or US dollars (\$). Amounts are converted using the current rate; your account remains stored in CFA francs.',
  'Comment supprimer mon compte ?': 'How do I delete my account?',
  'Profil → « Supprimer mes données ». La suppression est définitive : ton compte et toutes tes opérations sont effacés. Pense à exporter ton historique avant, tu ne pourras plus le récupérer.': 'Profile → “Delete my data”. Deletion is permanent and removes your account and transactions. Export your history first because it cannot be recovered afterward.',
};

/// Écran « Aide et FAQ » (Profil → Aide et FAQ).
/// Questions en accordéon. Texte intégré : fonctionne hors-ligne.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  int? _openIndex;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(uiCopy(context, 'Aide et FAQ')),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text(
              uiCopy(context, 'Les questions qu’on nous pose le plus'),
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < faqItems.length; i++)
              _FaqTile(
                item: faqItems[i],
                isOpen: _openIndex == i,
                onToggle: () => setState(() => _openIndex = _openIndex == i ? null : i),
              ),
          ],
        ),
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.item, required this.isOpen, required this.onToggle});

  final FaqItem item;
  final bool isOpen;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      uiCopy(context, item.question, english: _faqEnglish[item.question]),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isOpen ? Icons.expand_less : Icons.expand_more,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (isOpen) ...[
            Divider(height: 1, color: scheme.outline),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: Text(
                uiCopy(context, item.answer, english: _faqEnglish[item.answer]),
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
