# Auryel — app Flutter (contexte pour Claude Code)

App mobile de guide personnel / bien-être : guide IA attitré (10 personas),
consultations par chat décomptées en temps, Explorer (tarot, main, café,
rêves, compatibilité, boule de cristal), Réveil, méditations, Bien-être.
Société : 3E Technology Ltd. Android d'abord (`com.auryel.auryel`), iOS ensuite.
État au **12/10/2026**.

## Règles de travail (non négociables)

- Nathanyel n'est pas développeur : réponses en français, **courtes**, concrètes.
- **Aucun push git, aucun déploiement, aucune écriture en base de prod sans son
  « go » explicite.** Commits locaux OK, un lot = un commit, `git add` ciblé
  (jamais `-A`). Le `git push` est bloqué pour Claude : donner la commande à
  Nathanyel dans un bloc `bash`, puis vérifier le déploiement Railway.
- Avant chaque commit : `flutter analyze lib` (0 erreur/warning hors
  `_OutlineButton` ancien) + `flutter test` complet vert (**1 435 tests**).
- ⚠️ Ne jamais lancer `dart format lib` en entier (reformate des dizaines de
  fichiers) : formater seulement les fichiers touchés.
- Ne jamais contourner le garde-fou détresse (`_detresse_bloque_marketing`) :
  aucune offre, roue, relance ni aperçu en détresse.
- Pas de prix barré / roue / « encadrement humain » à modifier sans Nathanyel
  (décisions assumées le 10/10, voir plus bas).

## Emplacements

- **App** : `~/Developer/auryel-app`, branche `release/premium-sortie`
  (jamais poussée sur GitHub : seule copie locale). Version `1.1.0+15`.
  Les copies de travail `~/Developer/auryel-wt/*` (branches `lot/*`,
  `integration/lots`) sont déjà fusionnées : supprimables.
- **Serveur (prod)** : `~/Developer/auryel-deploy`, branche
  **`ebook-covers-on-main`** = ce que Railway (service `web`) déploie tout seul
  au push. Dernier déployé : `54fb0bd` (12/10 00:05 : lots du 11/10, migrations
  v84 série, v85 lectures, v86 limite Explorer Premium). `bf2fdba` (pushes
  d'offre à 6,99 €) commité, à pousser APRÈS le changement de prix Play Console.
- **Modèle IA prod** : `OPENAI_MODEL=gpt-4.1-mini` (bat gpt-4o 11/12 en test à
  l'aveugle, 6× moins cher). Bancs de test de discussion : `reports/Tests de
  discussion 11-10-2026.md` (refaire avant tout changement de prompt).
  `~/Developer/auryel-1-crystal-global` (`feat/report-explorer`) est PÉRIMÉ.
- **Coûts IA** (gpt-4.1-mini) : ≈ 0,0025 €/message, ≈ 0,15 €/h de chat,
  ≈ 1,10 €/mois pour un Premium qui utilise tout. Horoscope : 12 textes/jour
  partagés. Pensée du jour et pushes : 0 €. `ai_usage` : chats bien comptés ;
  compte + fonction (`feature`) + prix ajoutés dans `fe845f0` (migration v87),
  déployé le 12/10.
- API prod : `https://web-production-93330.up.railway.app` (`/health`).
- Release : `~/Developer/auryel-release/` (AAB, `DATA_SAFETY_PLAY_CONSOLE.md`).
- Site : `~/Developer/auryel-site-premium`, branche `site/conformite-premium`,
  géré par la session « Auryel site audit » (c'est elle qui pousse le site ;
  `offer-banner.js` y est commité).
- Rapports du 11/10 (`reports/`) : comparatif concurrents, `Audit Auryel
  11-10-2026.md`, `Comparatif modèles IA 11-10-2026.md`, `Tests de discussion
  11-10-2026.md`. Bancs de test (scripts) : refaits à la main, cf. historique.

## Compiler / installer / tester

```bash
cd ~/Developer/auryel-app && flutter build apk --profile --target-platform android-arm64 \
  --dart-define=AURYEL_API_BASE_URL=https://web-production-93330.up.railway.app
adb -s R9ZL304ZVLK install -r build/app/outputs/flutter-apk/app-profile.apk
```

- Samsung SM-A075F (adb `R9ZL304ZVLK`) : vérifier `mCurrentFocus` avant de
  piloter (ne pas prendre la main si Nathanyel l'utilise).
- AAB : `flutter build appbundle --release --dart-define=AURYEL_API_BASE_URL=…`
  puis copier dans `~/Developer/auryel-release/auryel-<version>.aab`.
- Compte de test : `jjj@jdjd.com` (sur le Samsung). Remise à zéro du temps =
  écriture prod, seulement avec accord (`railway run --service Postgres`, URL
  `DATABASE_PUBLIC_URL`).
- Serveur, tests : dans `~/Developer/auryel-deploy`, avec
  `SECRET_KEY=t ADMIN_PASSWORD=t DATABASE_URL=postgresql://t:t@127.0.0.1:1/t`.
  Échecs **préexistants** à ignorer : `test_guides.py` (QW-1),
  `test_app_profile.py` (IndexError), `test_api_routes_manifest.py`,
  `test_apple_store_verifier.py`, `test_google_play_verifier.py`,
  `test_cron_r2_media_sync.py` (1 ko chacun). Les faux SQL des tests
  refusent toute requête inconnue : ajouter la nouvelle requête aux fakes.
- Simulation de push sans envoi ni écriture : script lecture seule qui
  appelle `push_tick` avec un faux envoyeur et un store qui ne `claim` qu'en
  mémoire (cf. historique du 10/10).

## Direction visuelle

Tokens `lib/theme/auryel_theme.dart` (aucune couleur en dur), Inter + Cormorant
Garamond (affichage), décor `lib/widgets/premium_decor.dart`
(NightSkyBackground, StarOrnament), icônes Phosphor, bouton `AuryelGoldButton`.
Pages : `lib/widgets/premium_page_scaffold.dart` (`PremiumPageScaffold`,
`PremiumPageHeading`). Tous les écrans visibles sont passés en premium au 12/10
(chat, consultations, Premium, bibliothèque, exercice, ebook, photo, fenêtre
« mis à jour »). Libellé unique « En parler à mon guide » dans l'Explorer.

## Ce qui est en place (app + serveur)

- **Guide** : prompts « une lecture / voyance / piste à chaque message, 2
  questions max puis trancher » (`get_system_prompt`, `_FICHES_GUIDES`),
  esquisse de personnalité au 1er message, mémoire par guide, bloc
  « Proches » dans le prompt. Ajouts 11/10 : ciel du jour injecté, débuts de
  réponse variés, mémoire en 3 rubriques (faits / fil / « ce que je lui ai
  annoncé »), règle « FAITS DU MONDE RÉEL » (aucun chiffre/date réel inventé),
  **dans l'app le guide ne tire jamais de carte** : il invite à l'Explorer et
  au bouton « En parler à mon guide ». 14/10 : **heure de Paris injectée**
  (`moment_du_jour_ligne`, `a4a96f3` déployé) : le matin, 20/40 réponses
  disaient « ce soir » sans elle, 0/40 avec. La refonte « fiche en tête + outil
  signature » a PERDU 10-4 en test à l'aveugle : écartée (garder l'ancien
  `get_system_prompt` avec exemples de bonnes réponses).
- **Temps** : 20 min offertes ; Premium **6,99 €/mois** (décision du 12/10, avant : 4,99 €) = 4 h/mois ; **annuel**
  `auryel_premium_yearly` (4 h rechargées chaque mois, tranches mensuelles
  `_annual_monthly_slice`) ; consommables `auryel_extra_hour`,
  `auryel_pack_3h`, `auryel_pack_10h` (secondes fixées serveur).
- **Pubs coupées** (12/10) : `kAdsEnabled = false` (`lib/config/ads_config.dart`), AdMob
  ne démarre plus, `AD_ID` retirée du manifeste, textes légaux sans pub. Code gardé.
- **Explorer** : gratuit 1 lecture/jour au total ; Premium 1 par expérience/jour
  (migration v86). **14/10 : toutes les lectures écrites par le guide**
  (`_explorer_voix_guide` : prénom, signe, ciel, heure, mémoire, proches) ;
  tarot lu par le guide (`_tirage_reading_once`, `tirages.reading`, migration
  v88) ; banc 3,3-5,2 -> 7,8-8,1/10 (`reports/Audit discussions et Explorer
  14-10-2026.md`). Déployé `b44a68d`. Aucun compte n'a de genre : rappel
  d'accords + réécriture si « · » (`_sans_ecriture_inclusive`).
  14/10 : genre « Femme / Homme / Ne pas préciser » (inscription + Profil,
  `4b1e43d`) ; bloc « Écrire comme un humain » (tics « je suis là »…,
  `58f3e23`, A/B à égalité de qualité). ⚠️ Consigne à 1 999 mots pour une
  limite de test de 2 000 (`test_prompt_guides_v3.py`).
- **Lectures approfondies** (achats à l'unité) : `auryel_report_year`,
  `auryel_report_couple`, rédigées par le guide (migration v85, `app_readings`).
  Carte Explorer cachée tant que les produits n'existent pas dans Play Console.
- **Inscription** : 5 écrans (prénom + date sur un écran), 18+ et accord IA
  obligatoires ; bouton « Continuer avec Google » prêt mais caché tant que
  `GOOGLE_OAUTH_CLIENT_IDS` n'est pas défini.
- **Achats** : consommables consommés seulement après OK du serveur, repris au
  démarrage si le réseau a coupé.
- **Marketing** : roue cadeau +3 min (1×/compte), roue « question offerte »
  (après push `gift_question`), offre exceptionnelle 29,99 € barré → prix
  Store (Premium, fin de temps, accueil, fenêtre à l'ouverture 1×/jour),
  réponse en suspens (1re phrase, barres floues, 1×/jour, reprise exacte après
  Premium), règlement des roues, interrupteur « Offres et cadeaux ».
- **Rétention** : pensée du jour (carte partageable), Ton ciel du jour
  (horoscope par signe 1×/jour + lune, `/api/app/sky/today`), tirage Oui/Non
  gratuit, Mes proches (Profil, `/api/app/relatives`). Carte « Ton ciel du
  jour » + série en haut de l'accueil. **Série de jours côté serveur**
  (migration v84, `/api/app/streak`, jour de Paris, validée par une vraie
  action). 4 amorces (Amour/Travail/Argent/Famille) au premier message.
  Inscription : notifications puis widget (1×) ; connexion sur un nouveau
  téléphone : même écran une fois par appareil depuis l'accueil
  (`notification_onboarding_shown`). **14/10 : onglet « Tarifs » à la place
  de « Réveil »** (achats en accès direct) ; Réveil et widget dans Profil ›
  Mon quotidien (`d362a76`).
  Widget « Pensée du jour » : pensée + **horoscope du jour** + guide + série,
  vidé à la déconnexion ; Android (`ThoughtWidgetProvider`) et **iOS**
  (`ios/ThoughtWidget`, WidgetKit, App Group `group.com.auryel.auryel`).
- **Push** (`push_scheduler.py`, cron Railway toutes les 15 min) : pensée du
  matin 8:30 signée du guide ; relances guide J+3/J+10/J+17 avec **petit mot
  écrit dans le fil avant l'envoi** (`compose_guide_note`) ; offres
  `premium_offer` J+2/6/13/30/60/90 à 19:00 ; `gift_question` J+4/J+20 à 13:00 ;
  `moon_phase` 20:30 les jours de pleine/nouvelle lune. Plafond 1 push
  éditorial/jour (offres, cadeau, lune, bien-être hors plafond). Chaque
  catégorie est isolée (`_jobs_for`) : une panne n'arrête plus les autres.
  **Rien entre 22:00 et 08:00** (Paris) ; sommeil du dimanche à 21:30.
- **Serveur** : 1 worker × 32 threads, budget IA 45 s par réponse, limite de
  débit par compte, mémoire du guide rafraîchie en tâche de fond, secrets
  cron vides refusés, signal `distress` envoyé à l'app (aucune promo en
  détresse, ligne 3114).
- **Conformité** : confidentialité in-app à jour (sans pub, photos Explorer,
  OpenRouter, achats Meta, offres par push, Mes proches, lectures), rubrique « Cadeaux et
  offres » dans les conditions Premium, 3114/112 dans l'Aide, mention IA
  permanente, « Signaler », contrôle 18+, suppression de compte (inclut
  teasers, roues, proches).

## Décisions de Nathanyel (ne pas relitiger sans lui)

- 29,99 € barré + badge « OFFRE EXCEPTIONNELLE » gardés (29,99 € = prix de
  sortie, baisse fin sept. ; garder la capture de l'historique Play Console).
- Roue à cases fixes (gain toujours +3 min / une question), avec règlement.
- « Encadrement humain » gardé (il répond encore parfois), comparaison
  « voyant 40 € » gardée.
- Plus de WhatsApp / Telegram ; pas d'« âme sœur » entre utilisateurs.
- 12/10 : **6,99 €/mois**, annuel **49,99 €/an**. **Pas de pub** (code gardé,
  `kAdsEnabled`). **Jamais « voyance » dans le titre** des stores (refus Apple).
- La réponse du guide à « tu es une IA ? » (« une partie de nos échanges est
  gérée par une IA ») ne se touche pas.
- La voix du guide : plus tard (Premium+ ~9,99 €).
- 13/10 : **1 notification éditoriale par jour suffit** (plafond gardé). Conséquence
  assumée : méditation du soir, séance Bien-être, sommeil du dimanche et ebook
  du mois ne partent quasiment jamais (la pensée de 8:30 prend la place).

## Reste à faire (dans l'ordre)

1. **Play Console** (fait le 13/10 via Chrome) : mensuel 6,99 € (anciens
   abonnés gardent 4,99 €), `auryel_premium_yearly` 49,99 € (forfait `yearly`),
   `auryel_pack_3h` 4,99 €, `auryel_pack_10h` 14,99 €, `auryel_report_year`
   5,99 €, `auryel_report_couple` 4,99 € (option d'achat `buy`, rétrocompatible),
   tous actifs ; annonces = Non ; identifiant publicitaire = Non ; sécurité des
   données conforme à `DATA_SAFETY_PLAY_CONSOLE.md` (achats + interactions
   partagés avec Meta). Release production 15 (1.1.0) en brouillon avec notes
   FR. **1.1.0 (15) PUBLIÉE en production le 13/10** (100 %). Fiche Play :
   nouveaux titre « Auryel : Guide & Horoscope IA », descriptions et 7 captures
   légendées (`docs/store/android/captures_1.1.0/`, script `compose.py`)
   envoyés en examen le 13/10 (en attente de Google). Pas de
   capture Premium (prix barré interdit dans les visuels Play).
   Compte Play Console = `benchimolnathanyel8@gmail.com` (u/2 dans Chrome).
2. ~~Site : retirer AdMob~~ fait (vérifié le 15/10 : prix, sans pub, Meta,
   OpenRouter OK). Reste côté site : ajouter le genre dans la confidentialité,
   puis le lien App Store quand Apple aura validé (nom Apple : « Auryel : Guide
   & Horoscope », sans « IA »).
3. **Serveur** : `bf2fdba` (pushes d'offre à 6,99 €) + `fe845f0` poussés et
   déployés le 12/10 (vérifier que le prix Play Console est bien à 6,99 €).
4. AAB `~/Developer/auryel-release/auryel-1.1.0+15.aab` publié (13/10).
5. ~~Sécurité : clé Google Play exposée~~ **fait le 13/10** : nouvelle clé
   `1219e40b…` dans `GOOGLE_SERVICE_ACCOUNT_JSON` (testée sur l'API Play),
   ancienne `324de848…` supprimée. La création de clés est bloquée par la règle
   d'organisation `iam.disableServiceAccountKeyCreation` (projet auryel-507209) :
   la lever temporairement (« Ignorer la règle parente » › Désactivé) pour une
   future rotation, puis la remettre.
6. **Connexion Google** : configuration par Nathanyel
   (`docs/auth/GOOGLE_SIGN_IN_SETUP.md`, variable `GOOGLE_OAUTH_CLIENT_IDS`).
7. Vérifier en prod : pushes, `moon_phase` (≈ 26/10), coût réel (après
   déploiement de `fe845f0` : `SELECT feature, count(*), sum(estimated_cost)
   FROM ai_usage GROUP BY 1`, coûts en USD).
8. Plus tard : voix du guide (Premium+), parrainage en minutes, niveau de lien,
   reconquête des anciens abonnés, thème natal complet, R8/minify (tester une
   release à part), « Définir mon mot de passe » pour les comptes Google.

## iOS (après Android)

Compte **Apple Developer actif** (équipe `9V86NB3WT4`, 3E technology ltd,
certificat « Apple Development: Nathanyel Benchimol »). Xcode connecté au compte
(12/10). Installation sur l'iPhone 15 Pro Max « Tanouch » (sans fil) :
`flutter build ios --release --dart-define=AURYEL_API_BASE_URL=…` puis
`xcrun devicectl device install app --device 00008130-000C69DE2140001C
build/ios/iphoneos/Runner.app` (expire au bout de ~7 jours). ⚠️ Refuser
« Update to recommended settings » d'Xcode (casse `pod install`). Push iOS :
`aps-environment` + `remote-notification` posés le 12/10 ; clé APNs
`6893NQUU7C` (Sandbox & Production) importée dans Firebase (dev + prod) le
13/10 : push de test reçu sur l'iPhone (`/cron/push-test`). App ouverte = pas
de bandeau (aucune option d'affichage au premier plan sur iOS). Achats iOS (13/10) : app App Store Connect « Auryel : Guide & Horoscope »,
identifiant Apple **6822256060**. Créés : groupe « Auryel Premium » (22471415)
avec `auryel_premium_monthly` 6,99 € et `auryel_premium_yearly` 49,99 € ;
consommables `auryel_extra_hour` 1,99 €, `auryel_report_year` 5,99 €,
`auryel_report_couple` 4,99 €, `auryel_pack_3h` 4,99 €, `auryel_pack_10h`
14,99 € (fiches FR). Clé API « Achat intégré » `G689TMKRPK` ; variables Railway
`APPLE_ASC_ISSUER_ID`, `APPLE_ASC_KEY_ID`, `APPLE_BUNDLE_ID`,
`APPLE_APP_APPLE_ID`, `APPLE_ROOT_CA_DIR=/app/certs/apple`,
`APPLE_ASC_PRIVATE_KEY` posées le 13/10 ; certificats `ed3febd` déployés ; clé
vérifiée (sandbox OK). ⚠️ **`APPLE_ENVIRONMENT=sandbox` pendant les tests** :
en `production`, Apple répond 401 tant que l'app n'est pas publiée et le
serveur ne bascule PAS sur sandbox sur un 401 (seulement sur 404) -> tous les
achats test échoueraient. **Remettre `production` à la sortie App Store.**
Contrat « Applications payantes » **Actif le 14/10** (banque Wise GBP,
W-8BEN-E sans convention fiscale car Nathanyel est résident français : 30 %
retenus sur les seules ventes US, à revoir avec le comptable ; MRDP = Non).
Restent : achat test sandbox sur l'iPhone, captures d'écran de vérification
par produit.
**14/10 (après-midi)** : 24 comptes supprimés en prod (tous ceux de
Nathanyel). Version **1.1.1 (17)** : onglet Tarifs, Explorer par le guide,
genre, app en français (calendrier), vraie icône iOS (avant : icône Flutter).
iOS 17 **envoyé** à App Store Connect (envoi par `xcodebuild -exportArchive`
+ ExportOptions `destination=upload`, compte Xcode reconnecté). Fiche ASC
remplie par l'API iris depuis Chrome : description, mots-clés, sous-titre,
liens, catégories, version 1.1.1, âge 18+. Restent côté Apple : captures
6,9" (simulateur iPhone 18 Pro Max ; clavier AZERTY = saisie décalée),
infos d'examen (compte `review@auryelvoyance.com`, mot de passe à taper par
Nathanyel), confidentialité de l'app, captures des 7 achats, puis
soumission. Android : AAB `auryel-release/auryel-1.1.1+17.aab` à glisser par
Nathanyel dans la version brouillon de production (le compte de service n'a
pas le droit de publier ; ajout du droit refusé par la sécurité de session).
**14/10 : Android 1.1.1 (17) VALIDÉE et EN LIGNE (production, « Actif »)** (
déploiement complet, notes FR). **14/10 17:05 : iOS 1.1.1 (17) SOUMIS à Apple** (« En attente d'examen ») avec
les 7 achats + groupe « Auryel Premium ». Sortie **MANUELLE** : avant de
publier, passer `APPLE_ENVIRONMENT=production` sur Railway, puis « Publier ».
Fiche : 6 captures 6,9" + 6 iPad (`docs/store/ios/captures_*`, composées
depuis les captures Android), confidentialité publiée (données liées, aucun
suivi), dispositif médical = Non, contact examen +33 7 67 37 82 02, pas de
compte démo (inscription libre). Meta sur iPhone : à faire dans une prochaine
version (SDK Facebook iOS + fenêtre ATT + mise à jour de la déclaration
« suivi »), décision de Nathanyel : on garde Meta pour la pub. Compte sandbox créé. Restent à faire : IAP,
TestFlight, fiche App Store. Widget iOS prêt (compile, embarqué, vu dans le
simulateur ; pas encore posé sur un vrai iPhone) : ouvrir
`ios/Runner.xcworkspace` dans Xcode une fois pour enregistrer l'App Group
`group.com.auryel.auryel` (signature automatique). Règle 4.3(b) : présenter Auryel comme guide
personnel / bien-être avec mémoire, pas comme appli de voyance. Compte de
revue prévu : `review@auryelvoyance.com`.
