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
- **Derniers commits poussés** :
  - `39548b5` — `feat(mobile): independent monthly budgets, 5-tab floating nav, stats offline cache, and category icons`
  - `f65a029` — `feat(security): add security monitor, telegram bot alerts, and admin-ui bundle`
- **Build CI GitHub Actions** : `50990817132` (`Release APK` — réussi en 8m15s)
- **Date du déploiement** : `2026-12-22`

## APK Android Release
- **Fichier local** : `E:\Mybudjet\application-release.apk` (`24 603 861` octets / ~23,5 Mo, ABI `arm64-v8a`, signé avec `mybudget.jks`, obfusqué)
- **Lien direct HTTPS (`application-release.apk`)** : `https://github.com/projet-sit/Mybudjet/releases/download/latest/application-release.apk`
- **Lien direct HTTPS (`app-arm64-v8a-direct-release-obfuscated.apk`)** : `https://github.com/projet-sit/Mybudjet/releases/download/latest/app-arm64-v8a-direct-release-obfuscated.apk`
- **Installation sur Android** :
  1. Télécharger l'APK depuis l'un des liens HTTPS ci-dessus.
  2. Sur le téléphone Android, autoriser l'installation depuis des sources inconnues pour le navigateur ou le gestionnaire de fichiers.
  3. Ouvrir le fichier APK et valider l'installation.

## Fonctionnalités vérifiées
- **Backend Node/Express + PostgreSQL (Neon)** :
  - `npm run test:all` : tests unitaires tous réussis + **44/44 tests E2E réussis** (dont Security Monitor, admin, budgets, périodes, espaces, abonnements).
  - Security Monitor, alertes Telegram et bundle `backend/src/admin-ui/` inclus.
- **Administration Web (`admin-web`)** :
  - `npm test` (`vitest run`) : **4/4 fichiers, 9/9 tests réussis**.
  - `npm run build` : réussi et synchronisé dans `backend/src/admin-ui/`.
- **Application mobile Flutter** :
  - `flutter analyze --no-pub` : **0 erreur, 0 avertissement**.
  - `flutter test --no-pub -j 1` : **166 réussis / 0 échoué / 2 ignorés** (tests live-localhost).
  - Indépendance des budgets mensuels (mois passés, courant, futurs + sélecteur année/mois), barre de navigation flottante à 5 onglets, cache hors-ligne des statistiques par période, icônes/couleurs par catégorie dans Budgets.
