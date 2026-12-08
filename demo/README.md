# Démo interactive MyBudget

Visite guidée de l'application en 14 écrans, présentée dans une maquette
d'iPhone — sur le modèle des démos « parcours client ».

## Lancer

```bash
cd E:\Mybudjet\demo
node server.js
```

Puis ouvrir **http://localhost:5179**

> Sans serveur : ouvrir directement `index.html` dans un navigateur
> fonctionne aussi (fichiers statiques).

## Navigation

- Flèches `←` / `→` du clavier (ou `Espace`, `Home`, `End`)
- Boutons `‹` / `›` de part et d'autre du téléphone
- Glisser (swipe) sur le téléphone
- Points de progression en bas
- Mode lecture automatique `▶` (6,5 s par écran)
- Lien direct : `#ecran-4`

## Contenu

| # | Écran | Parcours |
|---|-------|----------|
| 01 | Bienvenue | Découverte |
| 02 | Connexion | Découverte |
| 03 | Choix de l'espace | Découverte |
| 04 | Accueil personnel | Personnel |
| 05 | Opérations | Personnel |
| 06 | Budgets & alertes | Personnel |
| 07 | Épargne & objectifs | Personnel |
| 08 | Statistiques | Personnel |
| 09 | Tableau de bord Pro | Entreprise |
| 10 | Trésorerie | Entreprise |
| 11 | Factures | Entreprise |
| 12 | Collaborateurs | Entreprise |
| 13 | Essai & offres | Abonnement |
| 14 | Paiement SasPay | Abonnement |

## Fichiers

- `index.html` — structure de la scène (panneau, téléphone, contrôles)
- `styles.css` — thème et maquettes (palette réelle de l'app)
- `app.js` — données des 14 écrans + navigation
- `server.js` — serveur statique local sans dépendance
