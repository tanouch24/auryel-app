# Auryel iPhone 1.1.18 (39) — dossier App Store Connect

Préparé le 19/11/2026. **Rien n'a été envoyé à Apple.** Appli : branche
`lot/ios-tirages`. Serveur : branche `lot/ios-tirages-serveur` (mode
« réflexion »), **en ligne depuis le 19/11/2026 (commit ad7ef78 sur
`ebook-covers-on-main`)**.

## 0. Contexte à ne pas oublier

- 19/10/2026 : refus 4.3(b) (astrologie, horoscope, lecture de la main,
  voyance : catégorie saturée).
- 17/11/2026 : version « coach » 1.1.17 (38) acceptée.
- 19/11/2026 : plan validé par Nathanyel après avis de ChatGPT : le coach
  reste au centre ; 6 expériences transformées en supports de réflexion ;
  main, marc de café, boule de cristal, Oui/Non, signes du couple, âme sœur
  et horoscope restent sur Android et le site.
- Règles : 2.3.1 (tout décrire), 2.5.19 (aucune fonction cachée ni activée
  après validation), 4.3(b). Une seule soumission bien préparée. En cas de
  refus : répondre dans App Store Connect, ne jamais renvoyer la même chose.

## 1. Ordre des étapes (chaque étape avec l'accord de Nathanyel)

1. ~~Mettre le serveur en ligne (mode réflexion, notifications iPhone).~~ Fait le 19/11.
2. Envoyer le message à App Review (section 7), attendre la réponse.
3. Créer les produits et l'offre (section 2).
4. Préparer le compte de démonstration (section 6) sur le vrai serveur.
5. Tester sur un vrai iPhone : achat sandbox d'un tirage et de Premium,
   offre 2,99 €, appui sur une notification.
6. Archiver et envoyer le build 1.1.18 (39) depuis Xcode (Nathanyel).
7. Remplir la fiche (sections 3 à 5), joindre les produits, soumettre.

## 2. Produits (mêmes identifiants qu'Android)

| Identifiant | Type | Prix (France) | Nom affiché | Description |
|---|---|---|---|---|
| `auryel_premium_monthly` | Abonnement auto-renouvelable, groupe « Auryel Premium », 1 mois | 6,99 € | Auryel Premium | 5 échanges par mois, chaque expérience chaque jour |
| offre d'introduction sur `auryel_premium_monthly` | Paiement au fur et à mesure, 1 période d'1 mois | 2,99 € | — | — |
| `auryel_consultation` | Consommable | 1,99 € | Un échange | 20 réponses de ton coach et 1 expérience |
| `auryel_pack_3_consultations` | Consommable | 4,99 € | 3 échanges | 60 réponses de ton coach et 3 expériences |
| `auryel_tirage` | Consommable | 0,99 € | Une expérience | Une expérience écrite par ton coach |

- **Fait le 19/11/2026 dans App Store Connect** (accord de Nathanyel) :
  premium mensuel 6,99 € vérifié, offre d'introduction 2,99 € le premier
  mois (dès le 19/11, sans fin, 175 pays), description « 100 réponses de ton
  coach par mois » (à valider avec la version) ; échange 1,99 € et pack
  4,99 € vérifiés, descriptions mises à jour ; `auryel_tirage` créé
  (0,99 €, « Une expérience », tous pays). Capture et note pour la revue sur
  chaque produit. Rien n'a été soumis (« Ajouter pour vérification » non
  utilisé) : les produits partiront avec la version 1.1.18.
- Encore en vente côté Apple : `auryel_premium_yearly` (annuel),
  `auryel_extra_hour`, `auryel_pack_3h`, `auryel_pack_10h`.
- Ne pas joindre : `auryel_extra_hour`, `auryel_pack_3h`, `auryel_pack_10h`,
  `auryel_report_year`, `auryel_report_couple` (les retirer de la vente
  côté Apple ; le serveur ne les montre plus sur iPhone).
- Capture de revue de chaque produit : dossier `captures_1.1.18/achats/`.

## 3. Fiche App Store (français)

- **Nom** (27/30) : `Auryel : coach et réflexion`
- **Sous-titre** (25/30) : `Un coach qui garde le fil`
- **Catégorie** : Style de vie ; secondaire : Divertissement.
- **Âge** : garder la classification de la 1.1.17.
- **URL d'assistance** : https://auryel-coach.netlify.app
- **URL de confidentialité** : https://auryelvoyance.com/confidentialite
  (déjà utilisée par la version acceptée)
- **Mots-clés** (99/100) :
  `coach,bien-être,journal,rêves,réflexion,relation,amour,développement personnel,motivation,confiance`
- **Texte promotionnel** : `Parle à un coach qui garde le fil de ton
  histoire, et découvre chaque jour une expérience pour réfléchir
  autrement.`

### Description

Auryel, un espace personnel qui avance avec toi.

Écris à ton coach quand la journée pèse, quand une relation t'interroge ou
quand une décision attend. Il se souvient de ce que tu lui as confié et
garde le fil d'un échange à l'autre.

MON JOUR
Ta page du jour : ton mot du jour, ce qui te reste, tes échanges.

DES EXPÉRIENCES POUR RÉFLÉCHIR AUTREMENT
- Trois cartes de réflexion : ta situation, ce que tu ressens, ce que tu
  peux faire.
- Tes rêves : raconte-en un, ton coach t'aide à voir ce qu'il peut dire de
  toi.
- La lecture d'une relation : besoins, communication, attentes.
- La carte du jour : tes trois cartes de réflexion, offertes chaque jour.
- Le chiffre mystère, un jeu de mentalisme.
- L'avis de recherche : le portrait imaginé de ton idéal, pour jouer.

TRANSPARENCE
Auryel utilise l'intelligence artificielle pour les échanges et certaines
créations. Les expériences sont des supports de réflexion et de jeu : elles
ne prédisent rien et ne remplacent aucun professionnel (santé, psychologie,
droit, finances).

ACHATS
Premium, échanges et expériences à l'unité, uniquement via l'App Store.

### Nouveautés de la version

Nouvel onglet Expériences : trois cartes de réflexion, rêves,
lecture d'une relation, carte du jour, chiffre mystère et avis de
recherche. Ton compte en un coup d'œil sur l'accueil, et une suggestion
chaque jour.

## 4. Captures

Dossier `captures_1.1.18/` (copie sur le Bureau, « Auryel App Store ») :
- `iphone_6.9/` : 6 images 1320 × 2868, à déposer dans « iPhone 6,9 pouces ».
- `ipad_13/` : 6 images 2064 × 2752, à déposer dans « iPad 13 pouces ».
- `achats/` : une capture par produit (champ « Capture d'écran pour la
  vérification » de chaque achat intégré).
- Écrans d'origine sans titre : sur le Bureau seulement (« ecrans_bruts »).

Ordre : coach, Mon jour, accueil, cartes de réflexion, expériences, coachs.
Aucun prix, jamais une carte en premier. L'avis de recherche n'a pas
d'image : le serveur de test ne fabrique pas de vrai portrait.

## 5. Confidentialité (App Privacy)

Reprendre la 1.1.17 et ajouter :
- Contenu utilisateur (« Autre contenu ») : récit de rêve, prénom d'un
  proche et lien pour la lecture d'une relation, choix de l'avis de
  recherche. Lié à l'utilisateur, non utilisé pour le pistage.
- Prestataires : OpenAI, Groq, OpenRouter (texte), fal.ai (portraits),
  nommés dans l'écran d'accord avant tout envoi.

## 6. Compte de démonstration

Compte `demo-review@example.com` (mot de passe : Nathanyel le saisit
lui-même dans App Store Connect). Avant l'envoi, sur le vrai serveur :
Premium actif et des réponses disponibles, pour que l'examinateur ouvre
toutes les expériences sans payer.

## 7. Message à App Review avant l'envoi (anglais)

> Dear App Review Team,
>
> Our iOS app Auryel was rejected under Guideline 4.3(b) on October 19,
> 2026. We redesigned it around personal AI coaching, conversation
> continuity and a daily personal space; version 1.1.17 was approved on
> November 17, 2026.
>
> We are preparing an update that adds complementary interactive
> experiences built around reflection, not prediction: three symbolic
> reflection cards (situation, feelings, possible next step), a dream
> reflection, a relationship reflection, a free daily card draw, a
> mathematical mentalism game and a fictional AI-generated portrait. Palm
> reading, coffee-ground reading, horoscopes and yes/no oracles are not
> part of the iOS app.
>
> Before submitting, we would appreciate your guidance: would these
> experiences be evaluated in the context of Auryel's coaching
> functionality under Guideline 4.3(b), provided they are fully disclosed
> during review? We understand this is not a pre-approval.
>
> Thank you,
> The Auryel Team

## 8. Note pour l'examinateur (champ « Notes », anglais)

> Thank you for reviewing this update of Auryel (version 1.1.17 was
> approved on November 17, 2026; an earlier submission was rejected under
> 4.3(b) on October 19, 2026).
>
> **Core of the app (unchanged).** A personal AI coach that remembers what
> the user chose to share and continues the conversation over days, plus
> "Mon jour", a daily personal page.
>
> **New in 1.1.18: an "Expériences" tab** with complementary experiences.
> None of them predicts the future; each one leads back to a conversation
> with the coach:
> - Three-card reflection: three symbolic cards for "your situation / what
>   you feel / what you can do", each with a reflection question. The app
>   states "the cards predict nothing: they help you reflect".
> - Dream reflection: the user writes a dream; the coach suggests possible
>   meanings about the user's current life, in a conditional tone.
> - Relationship reflection: communication, needs and expectations between
>   the user and someone they name (no astrology, no score).
> - Daily card: the same three reflection cards, free once a day.
> - Mystery number: a mathematical mentalism game.
> - "Avis de recherche": a playful poster with a fictional portrait built
>   only from multiple-choice answers (no photo, no free text), labelled
>   "Portrait fictif", with Report and Delete on every portrait.
>
> **Not in the iOS app:** palm reading, coffee-ground reading, crystal
> ball, yes/no oracle, horoscope. Nothing is hidden or activated after
> review.
>
> **Where to find it.** Accueil (home: account summary and suggestion of
> the day), Expériences tab, Mon jour (centre), Consultation (coaches),
> Tarifs (prices).
>
> **Purchases (Apple only).** auryel_premium_monthly (1 month, introductory
> offer for the first month), auryel_consultation,
> auryel_pack_3_consultations, auryel_tirage. Restore purchases is in
> Tarifs and in the profile.
>
> **Privacy and AI (5.1.2(i)).** Before anything is sent, a consent screen
> names the providers (OpenAI, Groq, OpenRouter, fal.ai for portraits).
> Account deletion: Profile > Supprimer mon compte.
>
> **Safety.** A distress safeguard shows emergency numbers and no offer.
>
> **Demo account:** see the sign-in fields (Premium active, so every
> experience can be opened without purchase).
>
> Contact: contact@auryelvoyance.com

## 9. Vérifié le 19/11/2026 (simulateur, serveur de test)

- iPhone : aucun des 7 divertissements Android n'est accessible ; textes
  sans voyance (tests `test/ios_parite_test.dart`) ; cartes en questions de
  réflexion ; voix de Myriam et Séléna coupées ; mode réflexion envoyé au
  serveur ; 1 835 tests verts.
- iPhone, en préparant les captures : « Tarot » devient « Réflexion »,
  « Compatibilité » devient « Relation », « tirage » devient « expérience »
  sur les écrans d'achat ; les « Lectures approfondies » (ton année, ton
  couple) sont masquées.
- Serveur : mode réflexion (`test_mode_reflexion.py`), notifications iPhone
  sans lune, expérience du jour ni avis gratuit.
- Boutique de test en euros (simulateur) : Premium 6,99 € avec l'offre
  2,99 € le premier mois, échange 1,99 €, pack 4,99 €, expérience 0,99 €.
  La feuille Apple de l'offre Premium s'ouvre ; celle de l'expérience à
  0,99 € a répondu « erreur avec le magasin » dans la boutique de test :
  **à essayer en sandbox sur un vrai iPhone avant l'envoi**.
- Non vérifié : textes réels de l'IA en mode réflexion (après mise en
  ligne), achats sandbox, appui sur une notification sur un vrai iPhone.

## 10. Préparé dans App Store Connect le 19/11/2026 (rien de soumis)

- Version **1.1.18** créée, publication **manuelle** après validation.
- Informations sur l'app : nom « Auryel : coach et réflexion », sous-titre
  « Un coach qui garde le fil », catégories Style de vie / Divertissement.
- Texte promotionnel, description, nouveautés, mots-clés : sections 3.
- Images : iPhone 6,3 pouces (1206 × 2622, obligatoire) et 6,9 pouces
  (1320 × 2868), iPad 13 pouces : 6 images chacune. Anciennes images et
  anciennes vidéos d'aperçu retirées de cette version (gardées dans la
  bibliothèque Apple).
- Vérification : notes en anglais (section 8, avec mention de la vidéo),
  pièce jointe `auryel_app_review_1.1.18.mp4` (95 s). Compte de démo et
  coordonnées déjà remplis (repris de la 1.1.1).
- Reste à faire par Nathanyel : envoyer le build 1.1.18 (39) depuis Xcode,
  le choisir dans la version ; ensuite joindre les 4 achats (la section
  n'apparaît qu'avec un build) ; vérifier que le compte de démo est Premium
  sur le vrai serveur ; mettre à jour Confidentialité (section 5) ; tester un
  achat sandbox à 0,99 € sur un vrai iPhone ; puis soumettre.

- Confidentialité (19/11/2026) : les réponses App Store Connect couvrent
  déjà « Autre contenu utilisateur » (personnalisation et fonctionnement,
  lié au compte, sans pistage) : rien à changer. Meta est coupé sur iPhone
  (aucune mesure, réglage « Mesure publicitaire » masqué) : pas de pistage,
  pas besoin de la fenêtre ATT. Politique de confidentialité et page
  d'assistance du site coach mises à jour en local
  (`~/Developer/auryel-release/coach-site`), **en ligne le 19/11/2026**
  sur auryel-coach.netlify.app (accord de Nathanyel).
- Build iPhone : réglages Xcode remis sur le vrai serveur
  (`flutter build ios --release --config-only
  --dart-define=AURYEL_API_BASE_URL=https://web-production-93330.up.railway.app`).
  Refaire cette commande avant chaque archive Xcode.

## 11. 19/11/2026 soir

- iPhone : build 1.1.18 (39) archivé (vrai serveur vérifié dans l'archive),
  envoyé par Nathanyel depuis l'Organiseur Xcode, traité par Apple
  (« Prêt à soumettre ») et rattaché à la version 1.1.18. Rien de soumis.
  Les achats se joignent au moment de la soumission (« Ajouter pour
  vérification » sur chaque achat, même envoi que la version).
- Android : AAB 1.1.18 (39) signé (clé d'envoi de app-tirages), Meta et
  vrai serveur vérifiés, chargé par Nathanyel dans la Play Console,
  release de production à 100 % avec notes de version, **envoyée à Google
  pour examen le 19/11/2026** (accord de Nathanyel). Seul avertissement :
  pas de fichier de désobscurcissement (comme avant).

- **iPhone 1.1.18 (39) soumis à Apple le 19/11/2026 à 19 h 21** (accord de Nathanyel) : version + 1 consultation + pack 3 + expérience 0,99 € + Premium mensuel (5 éléments). Publication manuelle après validation. Non vérifié avant envoi : compte de démo Premium sur le vrai serveur (lecture de la base refusée par les réglages), achat sandbox 0,99 € sur vrai iPhone.

- **Webapp 1.1.18 (39) en ligne le 19/11/2026** sur app.auryelvoyance.com (Netlify magical-chaja-623fee, `flutter build web --release --dart-define=AURYEL_API_BASE_URL=https://web-production-93330.up.railway.app`), accord de Nathanyel. Stripe web branché le même soir (STRIPE_APP_WEBHOOK_SECRET ajouté par Nathanyel sur Railway ; webhook signé vérifié).

- 19/11/2026 soir : `auryel_tirage` manquait dans Google Play (bouton 0,99 € grisé sur Android). Créé et activé (option « achat », rétrocompatible, 174 pays ; 0,99 € en France, Belgique, Luxembourg ; autres pays au prix converti par Google). La webapp l a déjà dans son catalogue Stripe.
