# corex_site — site public COREX SARL

Astro + Tailwind CSS v4, sortie statique, hébergé sur Firebase Hosting (cible `site`).

## Commandes

```powershell
npm install        # une fois
npm run dev        # développement (http://localhost:4321 — si le port est refusé : npm run dev -- --port 8765)
npm run build      # génère dist/
npm run preview    # sert dist/ pour vérification
```

## Où modifier quoi

| Je veux changer…                         | Fichier                    |
|------------------------------------------|----------------------------|
| Téléphone, WhatsApp, e-mail, adresses    | `src/data/site.ts`         |
| Services, étapes, tarifs                 | `src/data/offres.ts`       |
| Agences partenaires, villes, chiffres    | `src/data/reseau.ts`       |
| Statuts de suivi + colis de démonstration| `src/data/suivi.ts`        |
| Logique de recherche de colis            | `src/scripts/suivi.ts`     |
| Photo du héros                           | déposer `public/hero-coursier.jpg` (remplace l'illustration automatiquement) |

`maquette.html` est la maquette statique d'origine, conservée pour référence.

## Avant la mise en ligne

- Remplacer toutes les valeurs de démonstration (contacts, tarifs, chiffres, agences).
- Brancher le suivi sur Firestore (`src/scripts/suivi.ts`, fonction `chercherColis`) via une
  collection miroir `suivi_public/{numero}` SANS données personnelles — la collection `colis`
  n'est pas lisible publiquement et ne doit pas le devenir.
- Créer le site Firebase : `firebase hosting:sites:create corex-site` (ou ajuster l'identifiant dans `.firebaserc`).
- Déploiement : `npm run build` puis, depuis la racine, `firebase deploy --only hosting:site`.

## Vrais chiffres (Firestore)

Les chiffres du site (colis livrés, clients, villes, compagnies partenaires,
délai médian) viennent de `src/data/stats.json`, généré depuis Firestore.
Sans ce fichier, le site affiche des valeurs de démonstration (`src/data/stats.ts`).

1. Console Firebase > Paramètres du projet > Comptes de service > « Générer une nouvelle clé privée ».
   Enregistrez le fichier **hors du dépôt**.
2. Depuis `corex_site/` :

   ```powershell
   $env:GOOGLE_APPLICATION_CREDENTIALS = "C:\chemin\hors-du-depot\cle-corex.json"
   npm run stats
   npm run build
   ```

Le script (`scripts/stats.mjs`) ne lit que des comptages, des noms d'agences
partenaires et des villes : aucun montant ni donnée client.

## Photos provisoires

Les photos viennent de Pexels (licence libre, usage commercial autorisé) et sont
déclarées dans `src/data/photos.ts`. Pour passer aux photos COREX, déposez les
fichiers dans `public/photos/` et remplacez l'identifiant Pexels par le chemin
(ex. `src: '/photos/hero.jpg'`).
