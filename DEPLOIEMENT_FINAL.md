# Déploiement Final — MyBudget

## URLs de production
- **API Backend** : `https://mybudjet-rslh.onrender.com/api/v1`
- **Healthcheck API** : `https://mybudjet-rslh.onrender.com/api/v1/health`
- **Panneau d'administration** : `https://mybudjet-rslh.onrender.com/admin/`
- **API Administration** : `https://mybudjet-rslh.onrender.com/admin/api/v1`
- **Dépôt GitHub** : `https://github.com/projet-sit/Mybudjet`

## Version et suivi Git
- **Version de l'application mobile** : `1.3.7+15`
- **Branche** : `main`
- **Hash du commit poussé** : `7b121cd`
- **Date de mise à jour** : `2026-12-05`

## APK Android Release
- **Fichier local** : `E:\Mybudjet\application-release.apk` (`23 798 180` octets / ~22,7 Mo, ABI `arm64-v8a`, signé avec la clé release `mybudget.jks`, obfusqué)
- **Lien de téléchargement HTTPS** : `https://github.com/projet-sit/Mybudjet/releases/download/latest/application-release.apk`
- **Vérification HTTPS** : HTTP `200`, `Content-Length: 23798180`
- **Installation sur Android** :
  1. Télécharger `application-release.apk` depuis le lien HTTPS ci-dessus.
  2. Sur le téléphone Android, autoriser l'installation depuis des sources inconnues pour le navigateur ou le gestionnaire de fichiers.
  3. Ouvrir le fichier APK et valider l'installation.

## Vérifications effectuées
- **Backend Node/Express + PostgreSQL** :
  - `50/50` tests unitaires passés (`npm test`), incluant l'isolation stricte des JWT mobiles sur `/admin/api/v1/plans` et `/admin/api/v1/saspay/config`.
  - `29/29` tests d'intégration E2E passés (`npm run test:e2e`).
  - Route `/admin/` vérifiée localement (`HTTP 200`, sert `backend/src/admin-ui/index.html`).
- **Administration Web (`admin-web`)** :
  - `7/7` tests Vitest passés (`npm test`), build TypeScript + Vite réussi (`npm run build`), bundle copié dans `backend/src/admin-ui/`.
  - Onglets connectés aux endpoints réels : Tableau de bord, Utilisateurs, Entreprises, Plans et abonnements, Santé du système.
- **Application mobile Flutter** :
  - `flutter analyze --no-pub` : 0 erreur / 0 avertissement.
  - `flutter test --no-pub -j 1` : `123` tests passés (`2` tests live-localhost ignorés).
  - Build release ARM64 signé et obfusqué généré via GitHub Actions (`run 47516745617`) avec `API_BASE_URL=https://mybudjet-rslh.onrender.com/api/v1`.

## Statut Render
- **API Backend** : `GET /api/v1/health` → HTTP `200` (`status: ok`, `database: connecté`).
- **Panneau d'administration** : `GET /admin/` → HTTP `200` (bundle `admin-web` servi sur `https://mybudjet-rslh.onrender.com/admin/`).
- **Compte `super_admin`** : initialisé dans la base PostgreSQL de production (`2FA` TOTP à finaliser à la première connexion).
