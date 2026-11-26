# Matrice des permissions COREX

Source unique de vérité : [`corex_shared/lib/utils/app_permissions.dart`](corex_shared/lib/utils/app_permissions.dart)
Miroir côté serveur : [`firestore.rules`](firestore.rules)

Toute modification d'un droit doit être faite **aux deux endroits** (la classe
`AppPermissions` pour l'affichage, les règles Firestore pour la sécurité réelle).

## Matrice validée (septembre 2026)

Légende : ✅ = accès, — = pas d'accès

| Module / Menu | admin | pdg *(super admin)* | gestionnaire | commercial | chef_coursier | coursier | agent |
|---|:--:|:--:|:--:|:--:|:--:|:--:|:--:|
| **ADMINISTRATION** | | | | | | | |
| Gestion des utilisateurs | ✅ | ✅ | — | **—** | — | — | — |
| Gestion des agences | ✅ | ✅ | — | ✅ | — | — | — |
| Zones de livraison | ✅ | ✅ | — | ✅ | — | — | — |
| Agences de transport | ✅ | ✅ | — | ✅ | — | — | — |
| Clients (consultation) | ✅ | ✅ | — | ✅ | ✅ | — | — |
| Export fichier clients | ✅ | ✅ | — | ✅ | — | — | — |
| Demandes clients | ✅ | ✅ | — | ✅ | — | — | — |
| **OPÉRATIONS** | | | | | | | |
| Collecter un colis | ✅ | ✅ | ✅ | ✅ | — | — | ✅ |
| Enregistrer des colis | ✅ | ✅ | ✅ | ✅ | — | — | ✅ |
| Suivi des colis | ✅ | ✅ | ✅ | ✅ | ✅ | — | ✅ |
| Attribution des livraisons | ✅ | ✅ | ✅ | ✅ | ✅ | — | — |
| Suivi des livraisons | ✅ | ✅ | ✅ | ✅ | ✅ | — | — |
| Mes livraisons | — | — | — | — | ✅ | ✅ | — |
| Caisse | ✅ | ✅ | ✅ | ✅ | — | — | — |
| Retours de colis | ✅ | ✅ | ✅ | ✅ | ✅ | — | — |
| Stockage (clients stockeurs + factures) | ✅ | ✅ | ✅ | ✅ | ✅ | — | — |
| Devis | ✅ | ✅ | ✅ | ✅ | — | — | — |
| Résumé d'activité (rapports) | ✅ | ✅ | ✅ | ✅ | — | — | — |
| Service de courses (créer + suivi) | ✅ | ✅ | ✅ | ✅ | ✅ | — | — |
| Mes courses | — | — | — | — | ✅ | ✅ | — |

## Règles métier retenues

- **Commercial** : accès à tout **sauf la gestion des utilisateurs**.
- **Gestionnaire** : périmètre **inchangé** par rapport à l'existant.
- **Chef coursier** : supervision (clients en lecture, suivi colis, attribution
  et suivi des livraisons, retours, stockage, service de courses complet) **plus**
  ses propres livraisons et courses, puisqu'il reste coursier sur le terrain.
- **Coursier** : **uniquement** ses livraisons et ses courses.
- **PDG** : **super administrateur**, accès à tout (y compris la gestion des
  utilisateurs), en plus de son tableau de bord dédié. Seules « Mes livraisons »
  et « Mes courses » lui restent masquées : ce sont les vues personnelles d'un
  coursier, elles seraient vides pour lui.
- **Agent** : inchangé (collecte, enregistrement, suivi colis).

## Export du fichier client

Bouton d'export Excel dans l'écran **Clients**, visible pour `pdg`, `admin` et
`commercial` uniquement. L'export reprend exactement la liste affichée
(le filtre de recherche est appliqué) avec les colonnes :

Nom · Téléphone · Email · Adresse · Quartier · Ville · Type de client · Date de création

## Déploiement des règles Firestore

Les règles ne sont actives qu'une fois déployées :

```bash
firebase deploy --only firestore:rules
```

Avant de déployer, vérifier avec un compte de test de chaque rôle que rien
n'est bloqué en production.
