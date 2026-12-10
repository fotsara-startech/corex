# Base de données de test

Une base de test **séparée** de la production permet d'essayer, de casser et de
recommencer sans toucher aux vraies données ni consommer le quota gratuit de
Firebase de la production.

Le code est prêt : il choisit la base à la **compilation**. Il reste quelques
étapes à faire **une seule fois dans la console Firebase**, que le code ne peut
pas faire à votre place.

---

## Comment ça marche

| | Production | Test |
|---|---|---|
| Option de compilation | *(aucune)* | `--dart-define=COREX_ENV=test` |
| Projet Firebase | `corex-a1c1e` | `corex-test` (à créer) |
| Signe distinctif | — | bandeau orange **TEST** dans le coin |
| E-mails | envoyés | **bloqués** (voir plus bas) |
| Stockage local (sessions, colis hors ligne) | inchangé | **séparé** |

Sans l'option, tout reste **exactement comme avant** : vos commandes de build
actuelles visent toujours la production.

---

## Étape 1 — Créer le projet Firebase de test

1. Console Firebase → **Ajouter un projet**.
2. Nom : `corex-test`. L'identifiant généré peut différer (par exemple
   `corex-test-4f2a`) : notez-le, il sert à l'étape 5.
3. Google Analytics : inutile, désactivez-le.

## Étape 2 — Créer la base Firestore

1. **Firestore Database** → **Créer une base de données**.
2. Mode **production** (les règles seront déployées à l'étape 5).
3. Même **emplacement** que la production, pour des comportements comparables.
   Il est visible dans la console du projet de production.

## Étape 3 — Activer l'authentification

**Authentication** → **Commencer** → **Adresse e-mail / Mot de passe** →
activer.

## Étape 4 — Enregistrer les applications et copier la configuration

Dans **Paramètres du projet** (roue dentée) → **Vos applications** :

1. **Ajouter une application Web**, nom `COREX Test Web`. Elle sert au web
   **et** à Windows. Copiez les valeurs affichées.
2. **Ajouter une application Android**, package `com.example.corex_desktop`.
   Copiez les valeurs affichées. (Inutile de télécharger `google-services.json` :
   l'application reçoit sa configuration directement.)

Ouvrez ensuite
[`corex_shared/lib/config/firebase_test_config.dart`](corex_shared/lib/config/firebase_test_config.dart)
et remplacez chaque `A_REMPLIR` :

| Champ | Où le trouver |
|---|---|
| `apiKey` | `apiKey` |
| `appId` | `appId` (Web : `1:…:web:…`, Android : `1:…:android:…`) |
| `messagingSenderId` | `messagingSenderId` |
| `projectId` | `projectId` (ex. `corex-test`) |
| `authDomain` (Web seulement) | `authDomain` |
| `storageBucket` | `storageBucket` |

Ces valeurs ne sont pas des secrets : celles de la production sont déjà dans le
dépôt.

## Étape 5 — Déployer les règles et les index vers le test

Les règles de sécurité et les 17 index composites de la production sont dans le
dépôt (`firestore.rules`, `firestore.indexes.json`). Sans les index, plusieurs
écrans échouent avec « The query requires an index ».

Si l'identifiant de votre projet n'est pas `corex-test`, corrigez-le d'abord
dans [`.firebaserc`](.firebaserc) (ligne `"test"`).

```powershell
firebase deploy --only firestore:rules,firestore:indexes --project test
```

> **Attention.** Sans `--project test`, la commande vise la **production**.
> Les index mettent quelques minutes à se construire : l'état est visible dans
> Firestore → Index.

## Étape 6 — Créer le premier compte administrateur

Les règles interdisent de créer un utilisateur sans être déjà administrateur : le
premier compte se crée donc à la main, dans la console.

**a) L'agence.** Firestore → collection `agences` → document avec identifiant
automatique, champs :

| Champ | Type | Exemple |
|---|---|---|
| `nom` | string | `Agence Test` |
| `adresse` | string | `Rue de test` |
| `ville` | string | `Douala` |
| `telephone` | string | `690000000` |
| `email` | string | `agence@test.local` |
| `isActive` | boolean | `true` |
| `createdAt` | timestamp | *(maintenant)* |

Notez l'identifiant du document créé.

**b) Le compte.** Authentication → **Ajouter un utilisateur** (e-mail + mot de
passe). Copiez son **UID**.

**c) Le profil.** Firestore → collection `users` → document dont l'identifiant
est **exactement l'UID** copié, champs :

| Champ | Type | Valeur |
|---|---|---|
| `email` | string | l'e-mail du compte |
| `nom` | string | `Admin` |
| `prenom` | string | `Test` |
| `telephone` | string | `690000000` |
| `role` | string | `admin` |
| `agenceId` | string | l'identifiant de l'agence (a) |
| `isActive` | boolean | `true` |
| `createdAt` | timestamp | *(maintenant)* |

Sans ce document, toute lecture est refusée : les règles consultent le profil
pour connaître le rôle. Les autres comptes (agent, coursier…) se créent ensuite
depuis l'application, connecté en administrateur.

Pour attribuer des livraisons à domicile, ajoutez aussi une **zone** (collection
`zones` : `nom`, `ville`, `quartiers` (tableau), `agenceId`, `tarifLivraison`
(nombre)).

---

## Lancer l'application en test

```powershell
# Windows
cd corex_desktop
flutter run -d windows --dart-define=COREX_ENV=test

# Web : à publier sur une adresse DIFFÉRENTE de la production
flutter build web --release --dart-define=COREX_ENV=test

# Android
flutter build apk --release --dart-define=COREX_ENV=test

# Application mobile (PDG)
cd ..\corex_mobile
flutter run --dart-define=COREX_ENV=test
```

Un bandeau orange **TEST** s'affiche dans le coin de l'écran, et le titre de la
fenêtre porte « (TEST) ». La console affiche aussi
`🌍 [COREX] Environnement : TEST`.

Dans VS Code, deux configurations de lancement sont fournies
([`.vscode/launch.json`](.vscode/launch.json)) : **COREX Desktop (test)** et
**COREX Desktop (production)**.

### Publier le web de test

Utilisez un **dossier et une adresse distincts** de la production, par exemple
`test.votre-domaine.com`. N'écrasez jamais le dossier de production.

Ajoutez cette adresse dans **Authentication → Paramètres → Domaines autorisés**
du projet de test, sinon la connexion échoue.

---

## Ce qui vous protège

- **Faute de frappe** : `COREX_ENV=tset` fait échouer le démarrage. Une valeur
  inconnue n'est jamais ramenée à la production.
- **Configuration oubliée** : tant qu'il reste un `A_REMPLIR`, l'environnement de
  test refuse de démarrer, avec un message qui indique le fichier à compléter.
- **Valeurs de production collées par erreur** dans le fichier de test : refus
  catégorique au démarrage.
- **E-mails bloqués** : un build de test n'envoie aucun e-mail. Une base de test
  peut contenir de vraies adresses, et le compte d'envoi est celui de la
  production. L'envoi apparaît dans la console (`📧 [EMAIL][TEST] Envoi
  désactivé`). Pour tester l'envoi malgré tout :
  `--dart-define=COREX_EMAILS_REELS=true`.
- **Stockage local séparé** : sessions et colis créés hors ligne sont rangés à
  part. Sans cela, un colis créé hors ligne dans un environnement aurait été
  synchronisé vers la base de l'autre.

## Ce qu'il ne faut pas faire

- **Ne copiez pas la production dans le test.** Les données contiennent des noms
  et des téléphones de vrais clients, qui n'ont rien à faire dans un
  environnement où l'on teste. L'export/import Firestore exige en plus le forfait
  Blaze. Créez des données fictives.
- **Ne lancez pas `firebase deploy` sans `--project`** en pensant viser le test.
- **Ne publiez pas un build de test à l'adresse de production.**

## Limites actuelles

- Le portail `corex_client_web` n'est pas branché sur ce mécanisme : sa
  configuration Firebase dans le dépôt contient des valeurs factices
  (`corex-project`), il ne vise donc ni la production ni le test.
- Seuls Firestore et l'authentification sont séparés. Il n'y a pas d'autre
  service Firebase (stockage de fichiers, fonctions) à dupliquer.

## Dépannage

| Message | Cause | Solution |
|---|---|---|
| `L'environnement de TEST n'est pas configuré` | il reste des `A_REMPLIR` | étape 4 |
| `REFUS : la configuration de TEST désigne le projet de PRODUCTION` | valeurs de production collées dans le fichier de test | remettre celles du projet de test |
| `Environnement inconnu. Valeurs acceptées : production, test` | faute dans `COREX_ENV` | corriger la valeur |
| `The query requires an index` | index non déployés ou en construction | étape 5, attendre quelques minutes |
| `permission-denied` à la connexion | profil `users/{UID}` absent ou `isActive` faux | étape 6 (c) |
