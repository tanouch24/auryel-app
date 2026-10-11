# Auryel — app Flutter (contexte pour Claude Code)

App mobile de guide personnel / bien-être (guide IA attitré, consultations,
Explorer, réveil, méditations). Société : 3E Technology Ltd. Android d'abord,
iOS ensuite. Identifiant d'app : `com.auryel.auryel`.

## Règles de travail (non négociables)

- Nathanyel n'est pas développeur : réponses en français, courtes, concrètes.
- **Aucun push git, aucun déploiement serveur sans son « go » explicite.**
  Commits locaux OK, un lot = un commit, `git add` ciblé (jamais `-A`).
- Avant chaque commit : `flutter analyze` sur les fichiers touchés + suite
  complète `flutter test` verte (1 349 tests au 09/10/2026). Ne jamais
  commiter si un test échoue.
- Ne jamais toucher la logique (quota, temps, IA, pubs, API) lors d'un lot
  visuel. Ne jamais contourner le garde-fou détresse.
- Économiser les tokens : peu de captures d'écran, pas de relecture inutile.

## Emplacements et branches

- App : **`~/Developer/auryel-app`** (copiée hors iCloud le 08/10 au soir ; la
  copie du Bureau est périmée), branche **`release/premium-sortie`**
  (tout le travail premium du 08/10 ; part de `fix-crystal-result-reopen`).
- Serveur (Flask, `auryel_bot.py`) : **`~/Developer/auryel-1-crystal-global`**
  (déplacé le 08/10, lien worktree réparé) = worktree de `~/Developer/auryel-1`, extraction partielle (sparse checkout : utiliser
  `git add --sparse`). Branche **`feat/report-explorer`**.
- **Déploiement serveur** : Railway (service `web`) se déploie tout seul depuis
  la branche GitHub **`ebook-covers-on-main`** (dossier `~/Developer/auryel-deploy`).
  Pousser cette branche = mettre en prod. `feat/report-explorer` y est fusionnée
  (déployé le 09/10 à 11h25).
- API prod : `https://web-production-93330.up.railway.app` (Railway).
- ⚠️ Ne plus travailler dans `~/Desktop/auryel_total` (iCloud : fichiers
  retéléchargés à la demande, Git très lent). Surveiller l'espace disque
  (`df -h /`) : à 2 Go libres le 08/10, plus rien ne marchait.
- Serveur en sparse checkout : ne jamais faire `git stash` (ça a supprimé des
  fichiers) ; pour faire apparaître un fichier : `git sparse-checkout add /fichier`.

## Compiler et installer sur le Samsung (SM-A075F, adb `R9ZL304ZVLK`)

Directement dans `~/Developer/auryel-app` (hors iCloud) :

```bash
cd ~/Developer/auryel-app && flutter build apk --profile --target-platform android-arm64 \
  --dart-define=AURYEL_API_BASE_URL=https://web-production-93330.up.railway.app
adb -s R9ZL304ZVLK install -r build/app/outputs/flutter-apk/app-profile.apk
```

AAB de release : `flutter build appbundle --release --dart-define=AURYEL_API_BASE_URL=…`
(copie rangée dans `~/Developer/auryel-release/`).

Vérifier ensuite `adb shell dumpsys package com.auryel.auryel | grep lastUpdateTime`.
Ne jamais tuer une compilation en cours pour en relancer une autre.

## Direction visuelle (décidée le 08/10/2026)

- Tokens dans `lib/theme/auryel_theme.dart` (aucune couleur en dur dans les
  écrans). Inter pour l'UI ; **Cormorant Garamond** (embarquée) pour
  l'affichage seulement (`guideName`, `quote`, `displaySerif`).
- Décor partagé : `lib/widgets/premium_decor.dart` (NightSkyBackground,
  GuideArch, StarOrnament) ; Explorer : `lib/widgets/explorer_premium.dart`.
- Icônes Phosphor, visuels = images extraites des vidéos Explorer
  (`assets/images/explorer/`), jamais d'icônes « IA ».
- Accueil tout en un écran ; Explorer = vidéo « À la une » + grille 3×2 sans
  défilement ; chaque expérience s'ouvre sur son entrée (lien « Revoir ma
  dernière lecture ») ; Réveil = vidéo qui démarre avec le son + bouton son.
- Brief détaillé : `docs/design/brief_redesign_codex.md`.

## Fait le 08/10/2026 (commits locaux, branche release/premium-sortie)

Thème + accueil premium, vidéos Explorer allégées (12 → 2,2 Mo), bouton
« Signaler ce résultat » (6 expériences), demande d'avis native
(`in_app_review`), écran d'accord IA (Apple 5.1.2(i)), partage en image story
(main, café, rêves, compatibilité), onboarding/révélation du guide premium,
page Explorer + intérieur des expériences + résultats premium, question
facultative « Une personne occupe tes pensées ? », autorisation des
notifications proposée après la 2e réponse du guide (elle n'était jamais
demandée sur le parcours actuel), page Réveil premium.

Serveur (`feat/report-explorer`, local) : signalement par `reading_id`,
champ `prenom_en_tete` → `prenoms_importants`, règles push (garde-fou
détresse avant tout envoi, matin signé par le guide, relances J+3/J+10/J+17
en tutoiement).

## Fait le soir du 08/10/2026 (mise à jour 1.1.0+11)

Vidéo d'accueil qui bloquait (contexte du splash démonté) ; consentement pub
reporté après l'onboarding ; fiche du guide (vocal, 20 min gratuites /
Découvrir) ; historique d'accueil conservé ; bandeau des 5 dernières minutes,
fin du temps et page Premium centrés sur le guide ; profil épuré ; onboarding
sans questionnaire besoin/ton (guide = prénom + date de naissance). Serveur :
push le lendemain de la fin des minutes offertes, prompts réécrits (~1 100
mots, `_FICHES_GUIDES`). Détails et étapes : `docs/store/android/MISE_A_JOUR_1.1.0.md`.
`/cron/push-tick` : appelé toutes les 15 min par le service Railway
`auryel-push-tick-cron` (vérifié).

## Fait le 09/10/2026

App : une seule présentation du guide, « écrit… » façon messagerie ; esquisse
de personnalité dès le premier message (aussi depuis l'accueil) ; pensée du
jour = fiche dessinée dans l'app (`lib/widgets/thought_card.dart`), partagée en
PNG (commit 40590cb, PAS dans l'AAB 1.1.0+11 — recompiler l'AAB avant envoi).
Installée sur le Samsung à 13h05.
Serveur : prompts + esquisse + push + signalement déployés (11h25). Correctif
`eee9b83` (esquisse prise en compte, push du matin qui plantait « uuid = text »)
poussé et déployé le 09/10 vers 13h15. Il a cassé le 1er message des nouveaux
comptes (`chemin_de_vie` int -> `.strip()`), corrigé par `8675932`, déployé.
Raphaël : vrai portrait masculin (app 3bf48dd + site 50b7b28, site non poussé).
Prompts des guides réécrits (`b4813fa`, déployé) : une lecture/voyance/piste à
chaque message, 2 questions max puis trancher, plus de questions forcées sur
le quotidien. ⚠️ `feat/report-explorer` n'a PAS ces correctifs (8675932, b4813fa) :
la prod part désormais de `ebook-covers-on-main`.

## Marketing ajouté le 09/10/2026 (serveur déployé jusqu'à `9e943cc`)

- Roue cadeau +3 min (1 fois/compte, à l'épuisement) — `gift_wheel_dialog.dart`,
  route `/api/app/rewards/gift-wheel`.
- Offre exceptionnelle 29,99 € barré → 4,99 € (décision Nathanyel : 29,99 € était
  le prix de sortie, baisse fin sept. ; garder la preuve Play Console, ne pas
  laisser l'offre indéfiniment) : Premium, fin de temps, accueil, fenêtre à
  l'ouverture (1/jour, `/api/app/rewards/offer-check`).
- Réponse en suspens : 1re phrase du guide, suite floutée, 1/jour
  (`/api/consultation/teaser`, reprise via `teaser_id`).
- Push `premium_offer` J+2/6/13/30/60/90 (19:00) et `gift_question` J+4/J+20
  (13:00, roue « question offerte », `/api/app/rewards/question-wheel`).
- Jamais rien de tout ça en détresse (`_detresse_bloque_marketing`).
- Site : `offer-banner.js` (bandeau + fenêtre de sortie) commité sur la branche
  `site/conformite-premium`, gérée par la session « Auryel site audit » (c'est
  elle qui pousse le site).
- ⚠️ Push du matin : 0 envoi constaté le 09/10 après 13h15 sans erreur ;
  compteurs `candidates/blocked_distress/blocked_daily_cap` ajoutés au bilan de
  `/cron/push-tick` — lire le passage de 19:00 ou de 08:30 pour diagnostiquer.

## Audit avant dépôt (10/10/2026)

Corrigé : démarrage à froid depuis une notif offre/cadeau, prix du Store
partout, aperçu flouté sans faux texte, textes (tutoiement, 20 min, rubrique
« Cadeaux et offres », achats Meta déclarés), interrupteur « Offres et
cadeaux » (serveur `162a618`), 3114 dans l'Aide, version 1.1.0+12.
AAB : `~/Developer/auryel-release/auryel-1.1.0+12.aab` (même clé d'upload).
Gardés tels quels par décision de Nathanyel : 29,99 € barré + « Offre
exceptionnelle » (preuve Play Console à conserver), roue à cases fixes,
« encadrement humain », comparaison « voyant 40 € ».
Push simulés sur la prod : 11/11 comptes recevront la pensée du matin.

## Ajouts du 11/10/2026 (comparatif concurrents, `reports/`)

Serveur (`c8b40a3`…`c164213`, à pousser) : abonnement annuel
`auryel_premium_yearly` (4 h rechargées chaque mois), packs `auryel_pack_3h`
/ `auryel_pack_10h`, « Mes proches » (`/api/app/relatives`, connus du guide),
petit mot du guide écrit avant chaque relance + correctif (les relances
`personal_guidance` ne partaient jamais), « Ton ciel du jour »
(`/api/app/sky/today`) et push pleine / nouvelle lune.
App : option Annuel + packs, Mes proches (Profil), ciel du jour + tirage
Oui / Non + série de jours (Bien-être), règlement des roues, widget Android
« Pensée du jour » (home_widget). L'AAB 1.1.0+12 du 10/10 est à recompiler.
Play Console : créer `auryel_premium_yearly`, `auryel_pack_3h`, `auryel_pack_10h`.

## Reste à faire avant la sortie Android

1. Tests de Nathanyel sur le Samsung (APK du 09/10 13h05) AVANT tout envoi.
2. Comparaison des prompts avant/après (script dans
   `~/Developer/auryel-release/compare_prompts/`, à lancer via `railway run`).
3. Politique de confidentialité : ajouter OpenRouter (fournisseur de secours)
   ou le retirer du serveur ; mettre à jour Data Safety.
4. Recompiler l'AAB (il date d'avant la fiche pensée du jour), le ranger dans
   `~/Developer/auryel-release/`, puis l'envoyer dans la Play Console.
5. Nouvelles captures Play Store (positionnement bien-être : accueil, guide,
   réveil, puis Explorer) + fiche réécrite « bien-être et guide personnel ».
6. Checklist : `docs/legal/store_submission_checklist.md`,
   guide : `docs/store/android/GOOGLE_PLAY_SUBMISSION.md`.

## iOS (après Android)

Rien de configuré : compte Apple Developer, équipe (DEVELOPMENT_TEAM),
certificats, produits IAP dans App Store Connect, TestFlight, fiche
« bien-être » (règle 4.3(b) : éviter le mot voyance), note aux testeurs avec
le compte `review@auryelvoyance.com` (connexion e-mail + mot de passe, prévoir
du temps de consultation sur ce compte).

## Reporté après la sortie

Message quotidien du guide généré chaque nuit (Groq) + badge ; push du matin
à l'heure du réveil ; carte « Ce matin » sur la page Réveil (nécessite
d'enregistrer la dernière sonnerie) ; envoi de la compatibilité par lien ;
Âme sœur ; parrainage ; publicités récompensées.
