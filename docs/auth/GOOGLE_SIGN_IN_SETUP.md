# Activer « Continuer avec Google » (Android)

Le bouton est déjà dans l'appli, mais il reste **caché** tant que les étapes
ci-dessous ne sont pas faites. Rien ne casse en attendant : l'inscription par
e-mail continue de marcher.

Il faut environ 20 minutes. Tu auras besoin de :

- l'accès à Google Cloud (même compte Google que Firebase) ;
- l'accès à la Play Console ;
- l'accès à Railway ;
- un Mac avec le projet `~/Developer/auryel-app`.

---

## Étape 1 — Récupérer les 3 « empreintes SHA-1 »

Une empreinte SHA-1 ressemble à `AB:12:CD:…` (20 paires de caractères).
Google s'en sert pour savoir que c'est bien **ton** appli qui demande la
connexion. Il en faut trois.

### 1a. Empreinte « debug » (appli installée depuis le Mac)

Dans le Terminal :

```bash
keytool -list -v -keystore ~/.android/debug.keystore \
  -alias androiddebugkey -storepass android -keypass android | grep SHA1
```

Note la ligne `SHA1: …`.

### 1b. Empreinte de la clé d'upload (celle qui signe l'AAB)

La clé est le fichier `android/app/upload-keystore.jks` (hors Git, alias
`auryel-upload`, mots de passe dans `android/key.properties`).

```bash
cd ~/Developer/auryel-app/android && ./gradlew signingReport
```

Cherche le bloc `Variant: release` → ligne `SHA1: …`. (Le bloc
`Variant: debug` redonne l'empreinte 1a.)

Autre façon, si `gradlew` refuse :

```bash
keytool -list -v -keystore ~/Developer/auryel-app/android/app/upload-keystore.jks \
  -alias auryel-upload | grep SHA1
```

(il demande le mot de passe `storePassword` de `key.properties`).

### 1c. Empreinte de la clé de signature Google Play (la plus importante)

Les utilisateurs reçoivent l'appli **re-signée par Google**. Sans cette
empreinte, le bouton marche chez toi mais pas chez eux.

Play Console → Auryel → **Test et publication** → **Configuration** →
**Intégrité de l'application** → onglet **Signature de l'application** →
« Certificat de la clé de signature d'application » → copie le **SHA-1**.

---

## Étape 2 — Google Cloud : écran de consentement

1. Va sur <https://console.cloud.google.com/> et choisis le projet
   **auryel-f9e40** (c'est le projet Firebase d'Auryel).
2. Menu → **Google Auth Platform** (ou « API et services » → « Écran de
   consentement OAuth »).
3. Si ce n'est pas déjà fait : nom de l'appli **Auryel**, e-mail d'assistance
   `auryel.voyance@gmail.com`, audience **Externe**, coordonnées du
   développeur. Ajoute le lien de la politique de confidentialité du site.
4. Données demandées : seulement `openid`, `email`, `profile` (ce sont les
   valeurs par défaut, n'ajoute rien d'autre).
5. **Publie** l'appli (statut « En production »). Pas besoin de validation
   Google pour ces trois données de base.

---

## Étape 3 — Google Cloud : créer les identifiants

Menu → **Google Auth Platform** → **Clients** (ou « Identifiants ») →
**Créer un client**.

### 3a. Le client « Web » (pour le serveur) — 1 seul

- Type d'application : **Application Web**
- Nom : `Auryel serveur`
- Ne remplis rien d'autre → **Créer**.
- Copie l'**ID client** : il finit par `.apps.googleusercontent.com`.
  C'est lui qu'on met dans Railway (étape 4). Le « code secret » ne sert pas.

### 3b. Les clients « Android » — 3 (un par empreinte)

Recommence 3 fois **Créer un client** :

| Nom                     | Type    | Nom du package      | SHA-1         |
|-------------------------|---------|---------------------|---------------|
| Auryel Android debug    | Android | `com.auryel.auryel` | empreinte 1a  |
| Auryel Android upload   | Android | `com.auryel.auryel` | empreinte 1b  |
| Auryel Android Play     | Android | `com.auryel.auryel` | empreinte 1c  |

Rien à copier ici : Google relie tout seul ces clients au client Web du même
projet.

---

## Étape 4 — Railway : la variable du serveur

1. Railway → projet Auryel → service **web** → onglet **Variables**.
2. **New Variable** :
   - Nom : `GOOGLE_OAUTH_CLIENT_IDS`
   - Valeur : l'ID client **Web** de l'étape 3a (ex.
     `123456-abc.apps.googleusercontent.com`).
   - S'il faut un jour en ajouter un autre (iOS), on les sépare par une
     virgule, **le client Web toujours en premier**.
3. Railway redéploie tout seul.

---

## Étape 5 — Vérifier

1. Ouvre dans un navigateur :
   <https://web-production-93330.up.railway.app/api/app/auth/google/config>
   Tu dois voir `"available": true` et ton ID client Web.
2. Installe la version de l'appli qui contient ce lot, va jusqu'à l'écran
   « Crée ton espace » : le bouton **Continuer avec Google** apparaît.
3. Si Google affiche une erreur ou se ferme tout seul : presque toujours une
   empreinte SHA-1 manquante ou fausse (étape 1), ou le mauvais nom de
   package. Vérifie le tableau 3b.

Pour couper Google d'urgence : supprime la variable
`GOOGLE_OAUTH_CLIENT_IDS` dans Railway. Le bouton disparaît.
⚠️ Les comptes créés avec Google n'ont pas de mot de passe : tant que Google
est coupé (et tant que « Définir mon mot de passe » n'existe pas), ils ne
peuvent pas se reconnecter sur un nouveau téléphone. Ceux déjà connectés
restent connectés.

---

## À mettre à jour ensuite (à décider avec toi)

- **Play Console → Sécurité des données** : rien de nouveau n'est collecté
  (l'adresse e-mail l'était déjà), mais ajoute « Connexion avec Google » comme
  méthode de création de compte si le formulaire le demande.
- **Politique de confidentialité** (site + appli) : une phrase du type
  « Si tu choisis Continuer avec Google, Google nous transmet ton adresse
  e-mail vérifiée ; nous ne recevons ni ton mot de passe ni tes contacts. »
- **iOS** : non activé (il faudra un client iOS + une ligne dans
  `Info.plist`). Le bouton n'apparaît que sur Android.

## Comment ça marche (pour info)

- L'appli demande à Google un « jeton d'identité » avec l'ID client Web
  fourni par le serveur (`GET /api/app/auth/google/config`).
- Le serveur (`POST /api/app/auth/google`) vérifie ce jeton : signature
  Google, destinataire = un ID de `GOOGLE_OAUTH_CLIENT_IDS`, émetteur Google,
  pas expiré, adresse e-mail vérifiée par Google.
- Il crée le compte, ou le **relie par e-mail** à un compte Auryel existant,
  puis renvoie la même session qu'une connexion e-mail.
- Un compte supprimé n'est jamais réactivé.
- Le contrôle 18+ (date de naissance) et l'accord IA restent obligatoires,
  exactement comme pour l'e-mail.
