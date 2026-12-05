# Administration MyBudget

Le panneau est l'application web `admin-web`, compilée dans l'image backend et
servie sur la même origine à `/admin/`. Son API est `/admin/api/v1`; cette
origine commune est nécessaire aux cookies `SameSite=Strict`. L'API mobile
conserve ses routes et son authentification propres. Aucun compte admin ne peut
être créé depuis le web.

## Création du premier administrateur

1. Configurer les variables `ADMIN_*` décrites plus bas dans l'environnement du
   backend. L'API admin refuse les requêtes avec HTTP 503 tant que la
   configuration n'est pas complète.
2. Appliquer les migrations sur la base cible avec `cd backend && npm run migrate`.
   Render applique aussi les migrations lors du démarrage de l'API.
3. Sur un terminal serveur protégé, exécuter `cd backend && npm run admin:create`.
   Le script demande l'e-mail et le mot de passe sans l'afficher. Le premier
   compte est `super_admin`; aucune inscription web n'existe.
4. Ouvrir le panneau et se connecter. La première connexion impose la
   configuration TOTP : scanner le QR code, saisir le code courant et conserver
   les 10 codes de secours hors ligne. Chaque code de secours est à usage unique.

Le mot de passe doit faire au moins 12 caractères et ne pas être courant.
Les erreurs de connexion ne distinguent pas e-mail inconnu et mot de passe faux.

### Initialisation sans Shell (Render plan gratuit)

Si le Shell Render n'est pas disponible, l'API fournit une route d'initialisation à usage unique `POST /admin/api/v1/auth/bootstrap`, désactivée par défaut :

1. Dans Render (**Environment** de `mybudget-api`), ajouter temporairement `ADMIN_BOOTSTRAP_SECRET` (chaîne aléatoire d'au moins 32 caractères, par ex. `openssl rand -hex 32`) et enregistrer pour redéployer.
2. Récupérer un jeton CSRF et le cookie `admin_csrf` via `GET /admin/api/v1/auth/csrf`, puis appeler `POST /admin/api/v1/auth/bootstrap` avec les en-têtes `X-Admin-CSRF`, `X-Admin-Bootstrap-Secret` et le corps JSON `{ "email", "password" }` (mot de passe fort ≥ 12 caractères, aucun identifiant par défaut).
3. Dès la création du premier `super_admin`, la route se désactive automatiquement (`409 BOOTSTRAP_ALREADY_COMPLETED` sur toute nouvelle tentative). Supprimer ensuite `ADMIN_BOOTSTRAP_SECRET` des variables d'environnement Render.
4. Se connecter sur le panneau admin (`admin-web`) avec l'e-mail et le mot de passe choisis, puis finaliser la configuration TOTP (QR code + 10 codes de secours).

## Authentification et récupération

- Access token admin : 15 minutes, conservé uniquement en mémoire dans le
  navigateur, audience `admin`.
- Refresh token : cookie `HttpOnly`, `Secure` en production,
  `SameSite=Strict`, durée maximale de 8 heures et rotation à chaque usage.
- Sessions inactives : arrêt après 15 minutes. Le serveur vérifie la session à
  chaque route protégée.
- CSRF : double-submit avec cookie côté API et en-tête `X-Admin-CSRF`; le token
  est transmis au navigateur par `GET /auth/csrf` et conservé en mémoire.
- Un mobile JWT n'est jamais accepté par l'API admin.
- Aucune réinitialisation par e-mail. Le script serveur `npm run admin:reset`
  est la voie de récupération; il révoque les sessions,
  remplace le mot de passe et réinitialise la 2FA. Exécuter depuis le serveur
  après vérification de l'identité de l'administrateur.

Les tentatives et actions d'administration sont conservées dans
`admin_audit_log`. Le journal est append-only par trigger SQL. Les comptes
admins référencés par le journal ne sont pas supprimables : ils doivent être
suspendus pour préserver l'historique.

## Variables d'environnement

Générer des valeurs aléatoires indépendantes, les enregistrer dans le gestionnaire
de secrets de l'hébergeur, et ne jamais les committer.

| Variable | Utilisation |
| --- | --- |
| `ADMIN_JWT_SECRET` | Signature des access tokens admin, au moins 32 octets |
| `ADMIN_REFRESH_SECRET` | Signature distincte des refresh tokens, au moins 32 octets |
| `ADMIN_TOTP_ENCRYPTION_KEY` | Clé AES-256, 32 octets en base64 ou 64 caractères hexadécimaux |
| `ADMIN_ALLOWED_ORIGIN` | Origine exacte du front, par ex. `https://admin.example.com`; jamais `*` |
| `ADMIN_IP_ALLOWLIST` | IP exactes séparées par des virgules; vide désactive la liste |
| `TELEGRAM_BOT_TOKEN` | Bot utilisé pour les alertes de sécurité |
| `TELEGRAM_ADMIN_CHAT_ID` | Destination des alertes |
| `DATABASE_URL` | PostgreSQL déjà utilisé par le backend |
| `REDIS_URL` | Réservé aux files de tâches des étapes ultérieures |
| `SASPAY_API_KEY` | Clé secrète SasPay (`sk_live_...` en production). Un placeholder désactive le paiement avec l'erreur explicite `SASPAY_NOT_CONFIGURED` |
| `SASPAY_WEBHOOK_SECRET` | Secret de signature des webhooks SasPay, obligatoire pour accepter un événement |
| `SASPAY_ENV`, `SASPAY_BASE_URL`, `SASPAY_CURRENCY` | Environnement (`live` ou `sandbox`), URL de l'API et devise (`XOF`) |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_FROM` | Envoi de courriels |

L'origine du site admin doit correspondre exactement au champ `ADMIN_ALLOWED_ORIGIN`.
Ne pas définir de cookie `Domain` partagé entre sous-domaines. En cas de rotation
de secret, invalider les sessions concernées et vérifier l'accès avec TOTP avant
de supprimer l'ancienne valeur.

## Déploiement Render

L'image du service API inclut le build `admin-web`. L'adresse de production du
panneau est donc `https://mybudjet-rslh.onrender.com/admin/`; elle utilise
`/admin/api/v1` sur la même origine. Le service statique séparé déclaré dans
`render.yaml` est une option de déploiement distincte, pas l'adresse canonique.
Les domaines Render statiques et API sont cross-site pour les cookies stricts.

Pour activer le site statique séparé, utiliser deux domaines personnalisés sous
le même domaine de site, par exemple `admin.example.com` et `api.example.com`.
Les domaines Render générés
`*.onrender.com` sont des sites distincts dans la [Public Suffix List](https://publicsuffix.org/list/public_suffix_list.dat); avec le
cookie requis `SameSite=Strict`, le navigateur n'enverra pas le cookie de session
entre les deux. Le front ne pourra donc pas s'authentifier sur les domaines
Render générés. Une fois les deux domaines personnalisés ajoutés dans Render et
leur HTTPS actif, définir `VITE_ADMIN_API_BASE_URL=https://api.example.com/admin/api/v1`
dans le service statique et `ADMIN_ALLOWED_ORIGIN=https://admin.example.com` dans
le service API. Ne pas élargir l'origine CORS ni le domaine des cookies.

L'option statique n'est pas adaptée à l'authentification tant que ces domaines
et les secrets ne sont pas configurés. Les domaines `.onrender.com` sont des URL uniques fournies aux
services statiques Render, tandis que Render permet d'ajouter des domaines
personnalisés et de définir les en-têtes dans le blueprint [documentation Render
des sites statiques](https://render.com/docs/static-sites) et [en-têtes de sites
statiques](https://render.com/docs/blueprint-spec).

Pour un sous-domaine personnalisé (`admin.example.com`), ajouter le domaine dans
Render, configurer les enregistrements DNS affichés par Render, attendre le
certificat HTTPS, puis mettre à jour `ADMIN_ALLOWED_ORIGIN`. Pour un reverse
proxy Nginx/Caddy, conserver HTTPS vers le navigateur, transmettre correctement
`X-Forwarded-For` et `X-Forwarded-Proto`, et ne rendre le proxy accessible
qu'après configuration de la liste IP si elle est requise.

## Liste blanche d'IP

`ADMIN_IP_ALLOWLIST` accepte des adresses IP littérales séparées par des
virgules. Utiliser l'IP de sortie réellement observée pour l'accès admin; une
IP dynamique peut verrouiller l'accès. La valeur vide désactive ce contrôle,
comme spécifié. Ne pas y mettre de plage CIDR. Les routes restent protégées par
mot de passe, TOTP, sessions et permissions.

## Sauvegarde et rollback

Sauvegarder PostgreSQL avant migration ou restauration et vérifier la sauvegarde
par une restauration de test. La migration `013_admin_core.sql` est appliquée
par `npm run migrate`. Son rollback manuel est dans
`backend/src/database/migrations/down/013_admin_core.sql`; il supprime les comptes
et les journaux admin, donc ne l'exécuter qu'après une sauvegarde validée et une
décision explicite de rétention. Le runner ne l'exécute jamais automatiquement.

## Écrans actuellement disponibles

- Tableau de bord avec des comptes agrégés, sans montants ni contenu de transaction.
- Listes utilisateurs et entreprises avec recherche, filtres, tri et pagination
  serveur (100 lignes maximum par page); exports CSV limités à 5 000 lignes.
- Suspension/réactivation et révocation des sessions utilisateur, suspension/
  réactivation d'entreprise. Chaque action demande une confirmation, une
  réauthentification TOTP récente et écrit l'audit dans la même transaction.
- Les listes excluent les mots de passe, transactions, factures, comptes,
  coordonnées de clients et montants privés. Les rôles sont vérifiés par le
  serveur et dans l'interface.
- Offres et tarifs : liste et création des plans d'abonnement (`/admin/api/v1/plans`).
- Paiements : supervision unifiée des abonnements MyBudget et des opérations
  d'entreprise, avec filtres par période/type, recherche, export CSV et
  statistiques séparées par source (`/admin/api/v1/payments`). Réservé au rôle
  `super_admin` par le serveur.

Les webhooks, tickets, notifications, paramètres avancés et rapports restent à
implémenter; leurs entrées de menu sont des placeholders.

## État de livraison

Le site ne devient accessible qu'après configuration des secrets, de l'origine,
de la migration et du premier compte administrateur. Les actions documentées
ci-dessus sont disponibles avec leurs contrôles serveur; les sections restantes
ne doivent pas être utilisées tant que leurs routes et permissions ne sont pas
implémentées.
