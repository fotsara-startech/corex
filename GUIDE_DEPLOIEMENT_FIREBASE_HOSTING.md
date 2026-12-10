# 🚀 COREX — Déploiement web sur Firebase Hosting

Remplace l'hébergement Namecheap (suspendu). Plan **Spark (gratuit)**, même projet
Firebase que Firestore : `corex-a1c1e`.

> ⚠️ Ce guide remplace `GUIDE_DEPLOIEMENT_NAMECHEAP.md` et
> `DEPLOIEMENT_NAMECHEAP_FINAL.md`, conservés uniquement pour référence.

---

## 1. Ce qui est déjà configuré dans le dépôt

| Fichier | Rôle |
|---|---|
| `firebase.json` | Deux sites d'hébergement + rewrites SPA + cache + en-têtes de sécurité |
| `.firebaserc` | Correspondance cibles → sites (`app`, `client`) |
| `deploy_web.ps1` | Build Flutter + déploiement en une commande |

Les deux cibles :

| Cible | Projet Flutter | Dossier publié | Site Firebase |
|---|---|---|---|
| `app` | `corex_desktop` | `corex_desktop/build/web` | `corex-a1c1e` (site par défaut) |
| `client` | `corex_client_web` | `corex_client_web/build/web` | `corex-client` (à créer) |

---

## 2. Mise en place (une seule fois)

### 2.1 Connexion

```powershell
firebase login
```

### 2.2 Créer le second site

Le site par défaut `corex-a1c1e` existe déjà. Il faut créer celui du portail client :

```powershell
firebase hosting:sites:create corex-client
```

> Si le nom est déjà pris par un autre projet Firebase, choisissez-en un autre
> (ex. `corex-sarl-client`) et mettez à jour la valeur dans `.firebaserc`.

### 2.3 Vérifier les cibles

```powershell
firebase target
```

Doit afficher `app → corex-a1c1e` et `client → corex-client`.

---

## 3. Déployer

```powershell
.\deploy_web.ps1
```

Autres usages :

```powershell
.\deploy_web.ps1 -Site app
```

```powershell
.\deploy_web.ps1 -SkipBuild
```

```powershell
.\deploy_web.ps1 -Preview
```

`-Preview` publie sur une URL temporaire (7 jours) sans toucher à la production :
idéal pour faire valider une version avant mise en ligne.

URLs obtenues immédiatement, sans configuration DNS :

- App principale : `https://corex-a1c1e.web.app`
- Portail client : `https://corex-client.web.app`

---

## 4. Brancher le domaine `corexsarl.com`

La suspension Namecheap ne concerne que **l'hébergement**. Le nom de domaine reste
à vous tant que son enregistrement n'est pas expiré — il suffit de rediriger les DNS.

### 4.1 Côté Firebase

1. [Firebase Console](https://console.firebase.google.com/) → projet `corex-a1c1e`
2. **Hosting** → sélectionner le site → **Ajouter un domaine personnalisé**
3. Saisir `corexsarl.com`, puis répéter l'opération pour `www.corexsarl.com`
4. Firebase affiche les enregistrements DNS à créer (en général **deux
   enregistrements A**, parfois un `TXT` de vérification au préalable)

Suggestion de répartition :

| Domaine | Site |
|---|---|
| `corexsarl.com` et `www.corexsarl.com` | `app` |
| `client.corexsarl.com` | `client` |

### 4.2 Côté Namecheap

#### État constaté le 2026-12-07 (avant modification)

| Élément | Valeur |
|---|---|
| Nameservers | `dns1.namecheaphosting.com`, `dns2.namecheaphosting.com` |
| `corexsarl.com` → A | `162.0.229.241` (serveur cPanel suspendu) |
| `www` | CNAME vers `corexsarl.com` |
| `mail`, `webmail`, `cpanel`, `ftp` | `162.0.229.241` |
| MX | `mx1/mx2/mx3-hosting.jellyfish.systems` (messagerie cPanel) |
| SPF | `v=spf1 +a +mx +ip4:162.0.229.236 include:spf.web-hosting.com ~all` |
| Expiration du **domaine** | **2027-02-25** (le domaine lui-même est valide) |

#### ⚠️ Blocage à traiter en premier

Les nameservers pointent vers `namecheaphosting.com` : la zone DNS est gérée par
le **compte d'hébergement suspendu**, pas par Namecheap. Conséquence — l'onglet
**Advanced DNS** est inactif tant que les nameservers ne sont pas basculés.

**Étape 1 — basculer les nameservers**

Namecheap → **Domain List** → `corexsarl.com` → **Manage** → onglet **Domain** →
section **Nameservers** → choisir **Namecheap BasicDNS** → enregistrer.

> ⚠️ Ce basculement **efface la zone DNS actuelle**, donc les enregistrements MX
> de la messagerie `@corexsarl.com`. Les boîtes mail hébergées sur le cPanel
> suspendu deviennent définitivement inaccessibles.
>
> L'envoi d'e-mails de l'application n'est **pas** concerné : `email_service.dart`
> passe par `kastraeg.com`, pas par `corexsarl.com`.
>
> Si des adresses `@corexsarl.com` doivent être conservées, régler la messagerie
> **avant** de basculer (migration vers Namecheap Private Email, Google Workspace
> ou Zoho Mail, puis recréation des MX dans la nouvelle zone).

**Étape 2 — ajouter les enregistrements Firebase**

Une fois sur BasicDNS, onglet **Advanced DNS** → supprimer les enregistrements
`A` / `CNAME` restants qui pointent vers `162.0.229.241`, puis ajouter exactement
ce que la console Firebase affiche :

Valeurs fournies par la console Firebase le 2026-12-07 pour le site `corex-a1c1e` :

| Type | Host (Namecheap) | Valeur |
|---|---|---|
| `A` | `@` | `199.36.158.100` |
| `TXT` | `@` | `hosting-site=corex-a1c1e` |
| `CNAME` | `www` | `corex-a1c1e.web.app` |

Firebase demande en plus de **supprimer** les anciens enregistrements pour valider
la propriété :

- `A` · `@` · `162.0.229.241` (ancien serveur cPanel)
- `CNAME` · `www` · `corexsarl.com`

Les deux domaines (`corexsarl.com` et `www.corexsarl.com`) sont déjà déclarés dans
Firebase Hosting, statut « Nécessite une configuration » : il ne reste qu'à saisir
les enregistrements ci-dessus chez Namecheap, puis à cliquer sur **Valider** dans la
console (Hosting → Domaines → ⋮ → Modifier). Si Namecheap refuse un `A` et un
`CNAME` sur un même hôte, supprimer d'abord l'ancien.

> ⚠️ Il n'y a **qu'une seule** IP `A` ici (et non deux comme annoncé plus haut dans
> ce guide) : c'est le mode « Configuration rapide » actuel de Firebase.

⏱️ Propagation : de quelques minutes à 48 h. Le certificat SSL est émis
automatiquement et gratuitement par Firebase une fois le domaine validé.

### 4.3 Autoriser le domaine dans Firebase Auth

**Indispensable, sinon la connexion échoue :**

Firebase Console → **Authentication** → **Settings** → **Authorized domains** →
ajouter :

- `corex-a1c1e.web.app` (déjà présent par défaut)
- `corex-client.web.app`
- `corexsarl.com`
- `www.corexsarl.com`
- `client.corexsarl.com`

---

## 5. Limites du plan gratuit et conséquences

| Ressource | Limite Spark |
|---|---|
| Stockage hébergement | 10 Go |
| Transfert sortant | **360 Mo / jour** |
| Sites par projet | 36 |
| Domaines personnalisés + SSL | inclus |

Un premier chargement Flutter web (CanvasKit) pèse ≈ 8–10 Mo, soit **≈ 40 premières
visites par jour**. Les visites suivantes ne retéléchargent que les fichiers qui
ont changé (voir « Mises à jour côté client » ci-dessous), donc l'usage réel est
bien inférieur pour une équipe interne.

---

## 5 bis. Mises à jour côté client

Les fichiers de Flutter web gardent **le même nom** d'un build à l'autre
(`main.dart.js`, `AssetManifest.bin.json`, `canvaskit/…`). Un cache de plusieurs
jours servirait donc une version périmée, d'où des clients qui « ne reçoivent
pas » la mise à jour.

Trois mécanismes évitent cela :

1. **`Cache-Control: no-cache, must-revalidate` sur tous les fichiers**
   (`firebase.json`). « no-cache » ne désactive pas le cache : le navigateur
   demande à chaque chargement si le fichier a changé (ETag) et Firebase répond
   `304` sans le renvoyer s'il est identique. Peu de bande passante, jamais de
   version périmée.
2. **Identifiant de build.** `deploy_web.ps1` l'écrit dans `version.json`
   (`build_number`) et le compile dans l'application (`COREX_BUILD_ID`).
3. **Bandeau « Nouvelle version disponible »** (`BandeauMiseAJour`). Toutes les
   5 minutes, et au retour sur l'onglet, l'application lit `version.json` sur le
   serveur et le compare à son propre identifiant. S'ils diffèrent, un bandeau
   propose « Actualiser ». Le rechargement n'est pas automatique, pour ne pas
   faire perdre un formulaire en cours de saisie.

> Le bandeau n'existe que dans un build fait par `deploy_web.ps1`. Un build lancé
> à la main (`flutter build web`) n'a pas d'identifiant et n'affiche jamais le
> bandeau. Les onglets ouverts sur une version antérieure au bandeau doivent être
> actualisés une fois (`Ctrl+Shift+R`) ; ensuite, plus besoin.

### Si la limite devient contraignante

1. **Réduire le poids du build** — tester le rendu HTML léger ou
   `flutter build web --release --wasm`, et vérifier les polices embarquées.
2. **Migrer vers Cloudflare Pages** — bande passante illimitée en gratuit. Le
   domaine et Firestore restent inchangés : seule la publication des fichiers
   statiques change.

En cas de dépassement sur Spark, Firebase cesse de servir le contenu jusqu'au
lendemain (pas de facturation surprise).

---

## 6. Rollback

Firebase conserve l'historique des déploiements :

Firebase Console → **Hosting** → onglet du site → ligne d'une version précédente →
menu `⋮` → **Rollback**.

---

## 7. Dépannage

| Symptôme | Cause probable |
|---|---|
| Page blanche | `base href` incorrect — doit rester `/` |
| 404 sur rechargement d'une route | `rewrites` absent dans `firebase.json` |
| `auth/unauthorized-domain` | Domaine non ajouté dans Authorized domains (§ 4.3) |
| `Error: Deploy target app not configured` | Lancer `firebase target` et vérifier `.firebaserc` |
| Ancienne version affichée | Cliquer sur « Actualiser » dans le bandeau vert, ou `Ctrl+Shift+R`. Voir § 5 bis |
| Domaine toujours sur la page suspendue | DNS pas encore propagés, ou nameservers non Namecheap (§ 4.2) |
