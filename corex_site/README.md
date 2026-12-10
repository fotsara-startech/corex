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
