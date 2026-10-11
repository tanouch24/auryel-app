# Auryel — app Flutter (contexte pour Claude Code)

App mobile de guide personnel / bien-être : guide IA attitré (10 personas),
consultations par chat décomptées en temps, Explorer (tarot, main, café,
rêves, compatibilité, boule de cristal), Réveil, méditations, Bien-être.
Société : 3E Technology Ltd. Android d'abord (`com.auryel.auryel`), iOS ensuite.
État au **11/10/2026**.

## Règles de travail (non négociables)

- Nathanyel n'est pas développeur : réponses en français, **courtes**, concrètes.
- **Aucun push git, aucun déploiement, aucune écriture en base de prod sans son
  « go » explicite.** Commits locaux OK, un lot = un commit, `git add` ciblé
  (jamais `-A`). Le `git push` est bloqué pour Claude : donner la commande à
  Nathanyel dans un bloc `bash`, puis vérifier le déploiement Railway.
- Avant chaque commit : `flutter analyze lib` (0 erreur/warning hors
  `_OutlineButton` ancien) + `flutter test` complet vert (**1 374 tests**).
- ⚠️ Ne jamais lancer `dart format lib` en entier (reformate des dizaines de
  fichiers) : formater seulement les fichiers touchés.
- Ne jamais contourner le garde-fou détresse (`_detresse_bloque_marketing`) :
  aucune offre, roue, relance ni aperçu en détresse.
- Pas de prix barré / roue / « encadrement humain » à modifier sans Nathanyel
  (décisions assumées le 10/10, voir plus bas).

## Emplacements

- **App** : `~/Developer/auryel-app`, branche `release/premium-sortie`
  (jamais poussée sur GitHub : seule copie locale).
- **Serveur (prod)** : `~/Developer/auryel-deploy`, branche
  **`ebook-covers-on-main`** = ce que Railway (service `web`) déploie tout seul
  au push. Dernier déployé : `cfddc7b` (11/10 13:53).
  `~/Developer/auryel-1-crystal-global` (`feat/report-explorer`) est PÉRIMÉ.
- API prod : `https://web-production-93330.up.railway.app` (`/health`).
- Release : `~/Developer/auryel-release/` (AAB, `DATA_SAFETY_PLAY_CONSOLE.md`).
- Site : `~/Developer/auryel-site-premium`, branche `site/conformite-premium`,
  géré par la session « Auryel site audit » (c'est elle qui pousse le site ;
  `offer-banner.js` y est commité).
- Comparatif concurrents : `reports/Comparatif apps voyance bien être.md`.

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
Écrans encore en Material par défaut : exercise_detail, wellbeing_library,
ebook_reader, photo_explorer (à reprendre).

## Ce qui est en place (app + serveur)

- **Guide** : prompts « une lecture / voyance / piste à chaque message, 2
  questions max puis trancher » (`get_system_prompt`, `_FICHES_GUIDES`),
  esquisse de personnalité au 1er message, mémoire par guide, bloc
  « Proches » dans le prompt.
- **Temps** : 20 min offertes ; Premium 4,99 €/mois = 4 h/mois ; **annuel**
  `auryel_premium_yearly` (4 h rechargées chaque mois, tranches mensuelles
  `_annual_monthly_slice`) ; consommables `auryel_extra_hour`,
  `auryel_pack_3h`, `auryel_pack_10h` (secondes fixées serveur).
- **Marketing** : roue cadeau +3 min (1×/compte), roue « question offerte »
  (après push `gift_question`), offre exceptionnelle 29,99 € barré → prix
  Store (Premium, fin de temps, accueil, fenêtre à l'ouverture 1×/jour),
  réponse en suspens (1re phrase, barres floues, 1×/jour, reprise exacte après
  Premium), règlement des roues, interrupteur « Offres et cadeaux ».
- **Rétention** : pensée du jour (carte partageable), Ton ciel du jour
  (horoscope par signe 1×/jour + lune, `/api/app/sky/today`), tirage Oui/Non
  gratuit, série de jours (locale), Mes proches (Profil, `/api/app/relatives`),
  widget Android « Pensée du jour » (`ThoughtWidgetProvider` + `home_widget` :
  phrase, guide, lune, série) + bandeau « Ajouter » sur l'accueil + fenêtre
  après l'onboarding + entrée Profil.
- **Push** (`push_scheduler.py`, cron Railway toutes les 15 min) : pensée du
  matin 8:30 signée du guide ; relances guide J+3/J+10/J+17 avec **petit mot
  écrit dans le fil avant l'envoi** (`compose_guide_note`) ; offres
  `premium_offer` J+2/6/13/30/60/90 à 19:00 ; `gift_question` J+4/J+20 à 13:00 ;
  `moon_phase` 20:30 les jours de pleine/nouvelle lune. Plafond 1 push
  éditorial/jour (offres, cadeau, lune, bien-être hors plafond). Chaque
  catégorie est isolée (`_jobs_for`) : une panne n'arrête plus les autres.
- **Conformité** : confidentialité in-app à jour (AdMob, photos Explorer,
  OpenRouter, achats Meta, offres par push, Mes proches), rubrique « Cadeaux et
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

## Reste à faire

1. **Play Console** : créer `auryel_premium_yearly` (~39,99 €/an),
   `auryel_pack_3h` (~4,99 €), `auryel_pack_10h` (~12,99 €) ; remplir
   Sécurité des données avec `DATA_SAFETY_PLAY_CONSOLE.md` ; déclarer l'alarme
   plein écran (Réveil) ; coller la description (section 3 de
   `docs/store/android/GOOGLE_PLAY_SUBMISSION.md`) ; nouvelles captures.
2. Recompiler l'AAB (l'actuel `auryel-1.1.0+12.aab` date du 10/10, avant les
   ajouts du 11/10) et l'envoyer quand Nathanyel le décide.
3. Installer le dernier APK sur le Samsung (bandeau widget, commit `7958c67`) :
   le téléphone s'était déconnecté.
4. Vérifier en prod : prochains passages push (8:30, 19:00), relances avec
   petit mot, `moon_phase` (prochaine pleine lune ≈ 26/10/2026).
5. Idées non faites (comparatif) : voix du guide, parrainage en minutes,
   niveau de lien avec le guide, reconquête des anciens abonnés, thème natal
   complet (heure + lieu + éphémérides), widget enrichi, écrans Material à
   passer en premium.

## iOS (après Android)

Rien de configuré (compte Apple Developer, IAP, TestFlight). Règle 4.3(b) :
présenter Auryel comme guide personnel / bien-être avec mémoire, pas comme
appli de voyance. Compte de revue prévu : `review@auryelvoyance.com`.
