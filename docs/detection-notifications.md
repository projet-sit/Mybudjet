# Détection des paiements par notifications

## État

Implémentée pour Android dans le flavor `direct` (APK distribuée hors Play). Le flavor `play` ne déclare pas le service d’écoute.

La détection est désactivée par défaut. L’utilisateur choisit les applications sources dans Profil → Détection des paiements, puis accorde l’accès dans les réglages Android. Si « Ça se paye » est installé, l’application apparaît en tête et est présélectionnée une seule fois ; l’utilisateur peut modifier ce choix. Android donne techniquement au service accès aux notifications de l’appareil ; le code ignore immédiatement les notifications dont le paquet n’a pas été sélectionné.

## Traitement et confirmation

- Le texte de notification est lu temporairement sur l’appareil. Il n’est ni écrit dans les journaux ni conservé ni envoyé à l’API.
- Le parseur exige un montant accompagné de `FCFA`, `XOF` ou `XAF` et un mot-clé de paiement/revenu. Il privilégie les omissions aux faux positifs.
- Au plus 20 propositions sont gardées localement. Elles ne sont pas des transactions et ne changent pas le portefeuille avant validation.
- L’utilisateur peut vérifier le type et le montant, puis les modifier dans la saisie habituelle avant l’enregistrement. Il peut aussi ignorer chaque proposition.
- Désactiver la fonction arrête le traitement. L’accès Android peut être révoqué à tout moment depuis les réglages du système.

## Limites

Les formats de notification diffèrent selon les opérateurs et les versions de leurs applications, y compris « Ça se paye ». Seuls les messages comportant un montant avec marqueur FCFA/XOF/XAF et un mot-clé de paiement reconnu sont proposés ; les autres formulations sont ignorées. Les utilisateurs doivent vérifier chaque détection. Aucun SMS n’est lu via `READ_SMS`.

L’accès à toutes les notifications est une capacité sensible Android. Elle n’est pas incluse dans le flavor Play. Toute distribution publique de cette fonctionnalité et sa politique de confidentialité doivent être revues par un juriste et vérifiées selon les règles de distribution applicables.
