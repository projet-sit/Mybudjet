# Politique de confidentialité — MYBUDGET

**Résumé en 3 lignes :** MyBudget collecte uniquement les données nécessaires au suivi de votre argent (compte, opérations, budgets, épargne). Vos données sont stockées en base PostgreSQL hébergée en Europe (Render / Neon) et ne sont ni vendues ni partagées. Vous pouvez exporter votre historique et supprimer votre compte à tout moment depuis l'app.

## Sommaire

- [Données collectées](#données-collectées)
- [Finalités](#finalités)
- [Lieu et durée de conservation](#lieu-et-durée-de-conservation)
- [Sécurité](#sécurité)
- [Services tiers](#services-tiers)
- [Vos droits](#vos-droits)
- [Contact](#contact)
- [État de ce document](#état-de-ce-document)

## Données collectées

| Donnée | Obligatoire | Exemple factice |
|---|---|---|
| Numéro de téléphone et adresse e-mail de vérification | oui à l'inscription | +229 00 00 00 00, awa@example.com |
| Code OTP d'inscription (haché, temporaire) | inscription | — |
| Nom d'affichage | oui | « Awa » |
| Mot de passe (hashé bcrypt, jamais en clair) | oui | — |
| Portefeuilles, montants (stockés en XOF), dates, catégories, modes de paiement | oui | 155 000 FCFA, 14/11/2026, Alimentation |
| Budgets, périodes (archives), objectifs d'épargne | oui | Budget Alimentation : 80 000 FCFA |
| Espace Entreprise (facultatif) : coordonnées/logo de l'entreprise, coordonnées/IFU client, lignes, prix, remises, TVA, paiements, conditions et mentions | selon usage | Devis DEV-2026-0001 |
| Logs techniques serveur (route, statut, durée, IP via proxy) | oui | — |
| Rapports de plantage (message tronqué, écran, version) | optionnel | — |

**Aucune** localisation ni liste de contacts n'est collectée. Aucun SMS n'est lu via une permission SMS. Dans la version Android distribuée directement, la détection facultative peut traiter temporairement sur l'appareil les notifications des applications explicitement sélectionnées, dont « Ça se paye » si elle est installée ; leur texte brut n'est ni conservé ni transmis. Les propositions extraites (montant, type, nom de l'application source) restent localement jusqu'à confirmation ou suppression. La fonctionnalité est désactivée par défaut.

## Finalités

- Faire fonctionner l'app : solde, opérations, budgets, épargne, statistiques et génération/gestion des devis et factures de l'espace Entreprise.
- Sécurité : détection d'abus (rate limiting), restauration de session, réinitialisation du mot de passe.
- Vérification du compte : l'adresse e-mail et le code à usage unique sont utilisés pour confirmer l'inscription. Le code est transmis par Resend, puis la demande temporaire est supprimée après validation ou nettoyage.
- Stabilité : rapports de plantage anonymisés (via votre compte, sans contenu métier).

## Lieu et durée de conservation

- Hébergement de l'API : **Render** (région frankfurt, UE). Base : **Neon** (PostgreSQL, UE).
- Les données sont conservées tant que le compte est actif.
- Les archives de périodes sont conservées jusqu'à suppression du compte.
- Après suppression du compte : effacement en cascade (compte, transactions, budgets, périodes, objectifs, sessions). Irréversible.

## Sécurité

- Mot de passe hashé avec bcrypt ; jetons de session hashés SHA-256, rotés à chaque rafraîchissement, révoqués à chaque changement de mot de passe.
- HTTPS obligatoire en production (Render gère TLS).
- Accès aux données par le seul porteur du jeton ; aucun tiers n'y accède.
- Détail complet : [`securite-et-confidentialite.md`](securite-et-confidentialite.md).

## Services tiers

| Service | Rôle | Données |
|---|---|---|
| Render | hébergement API (Docker) | requête HTTP (pas de contenu métier côté Render au-delà du transit TLS) |
| Neon | base PostgreSQL | toutes les données métier au repos |
| Resend, Brevo ou transport SMTP configuré | livraison des e-mails transactionnels OTP | adresse e-mail du destinataire, code de vérification et métadonnées techniques de livraison |
| Google Play / GitHub Releases | distribution de l'APK | aucun contenu métier |

Le fournisseur actif traite ces informations uniquement pour livrer le message OTP. Pour Resend, consulter ses [conditions](https://resend.com/legal/terms-of-service) et sa [politique de confidentialité](https://resend.com/legal/privacy-policy) ; pour Brevo, consulter ses [conditions](https://www.brevo.com/legal/termsofuse/) et sa [politique de confidentialité](https://www.brevo.com/legal/privacypolicy/). Les clés sont conservées côté serveur et ne sont jamais intégrées à l'application.

La fonctionnalité de détection décrite ci-dessus est exclue du flavor Play. Android peut néanmoins donner au service activé accès aux notifications de l'appareil ; le filtrage par application choisie est réalisé dans l'app.

Pas de Firebase, pas de SDK pub/mesure, pas de cookies, pas de traceur tiers.

## Vos droits

- **Accès** : profil → écran complet de votre compte ; export PDF/CSV depuis Profil → « Exporter » (l'export PDF utilise la devise active, nom `operations_AAAA-MM-JJ.pdf`).
- **Rectification** : modification du nom/prénom et des montants initiaux dans l'app (historisés).
- **Suppression** : deux niveaux, au choix —
  - Profil → Zone de danger → **Supprimer tout** : efface vos opérations, catégories personnalisées et préférences (la devise est remise sur FCFA) et l'historique, sans supprimer le compte ;
  - Profil → **Supprimer mes données** : efface aussi le compte, définitivement.
- **Portabilité** : export CSV (API) ou PDF (app) réutilisables dans un tableur.

## Contact

Le responsable du traitement est joignable depuis l'application : Profil → **Nous contacter** (ouvre WhatsApp). Aucune adresse publique n'est publiée.

## État de ce document

Document d'information mis à jour le 2 décembre 2026 pour refléter la détection locale et la vérification e-mail via Resend. **À faire relire et valider par un juriste avant toute publication publique** (site ou store). Ce document ne constitue pas un avis ni une validation juridique. Le responsable du traitement et les mentions de contact doivent également être confirmés avant publication.
