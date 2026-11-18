# iPhone complet (tirages) — notes de revue et produits App Store Connect

Brouillon du 18/11/2026. **Rien n'a été envoyé à Apple.** Branche app
`lot/ios-tirages`, serveur `lot/ios-tirages-serveur` (non déployé).

## Contexte à ne pas oublier

- 19/10/2026 : refus 4.3(b) de la version voyance. 17/11 : version « coach »
  (1.1.1) acceptée.
- Cette mise à jour remet les tirages : elle doit être **annoncée** à Apple
  (règle 2.3.1(a) : nouveautés décrites précisément). Ne jamais rallumer la
  voyance côté serveur sur la version coach (règle 2.5.19, fonctions cachées :
  retrait de l'appli et fermeture du compte).
- Une seule soumission bien préparée. En cas de nouveau refus 4.3(b) :
  répondre dans App Store Connect pour demander ce qui pose problème, ne pas
  renvoyer la même chose (les envois répétés peuvent exclure du programme).

## Produits à créer dans App Store Connect

Mêmes identifiants qu'Android (le serveur les connaît déjà, vérification par
l'App Store Server API en place).

| Identifiant | Type | Prix (France) | Ce que ça donne |
|---|---|---|---|
| `auryel_premium_monthly` | Abonnement auto-renouvelable, groupe « Auryel Premium », 1 mois | 6,99 € | 5 consultations de 20 réponses par mois + chaque tirage une fois par jour |
| (offre de lancement sur `auryel_premium_monthly`) | Offre d'introduction, « Paiement au fur et à mesure », 1 période d'1 mois | 2,99 € | 1er mois réduit, nouveaux abonnés |
| `auryel_consultation` | Consommable | 1,99 € | 1 consultation (20 réponses) + 1 tirage offert |
| `auryel_pack_3_consultations` | Consommable | 4,99 € | 3 consultations + 3 tirages |
| `auryel_tirage` | Consommable | 0,99 € | 1 tirage écrit par le guide, ou 1 avis de recherche |
| `auryel_premium_yearly` | Abonnement, même groupe | seulement s'il est vendu sur Android | |

À ne pas joindre à la version : `auryel_extra_hour`, `auryel_pack_3h`,
`auryel_pack_10h`, `auryel_report_year`, `auryel_report_couple`.

L'appli lit l'offre de lancement chez Apple (StoreKit) : si elle n'est pas
créée, l'écran Tarifs affiche simplement 6,99 €/mois.

## Fiche App Store (règle 2.3 : elle doit montrer ce que fait l'appli)

- Nom : plus « Coach bien-être ». Ex. « Auryel : tirages et guide » (à
  décider par Nathanyel, 30 caractères max).
- Catégorie : Style de vie (principale), Divertissement (secondaire). Plus
  « Santé et forme ».
- Captures : onglet Tirages, Mon jour, un tirage écrit, avis de recherche,
  Tarifs, consultation. Pas de prix dans les captures ni dans le nom.
- Description : reprendre la fiche Play en ajoutant « Service de
  divertissement : Auryel ne prédit rien avec certitude et ne remplace aucun
  professionnel. »
- Confidentialité (App Privacy) : ajouter « Contenu généré » / photos (main,
  tasse) envoyées pour les tirages, et fal.ai pour les portraits.
- Classification d'âge : 18+.

## Notes pour l'examinateur (en anglais, champ « App Review Information »)

> Thank you for reviewing this update of Auryel (version 1.1.1 was approved on
> November 17, 2026).
>
> **What changes in this version.** This update adds a "Tirages" (readings)
> tab and brings the iOS app to the same feature set as our Android app. We
> are describing it in full because it adds symbolic reading features (tarot,
> palm, coffee grounds, dreams, compatibility, crystal ball, daily card,
> yes/no). They are presented as entertainment: the sign-up screen states
> "Auryel est un service de divertissement. Il ne prédit rien avec certitude
> et ne remplace aucun professionnel." (Auryel is an entertainment service; it
> predicts nothing with certainty and replaces no professional.)
>
> **Why Auryel is meaningfully different from existing apps in this category
> (guideline 4.3(b)).** Auryel is not a horoscope or card-of-the-day app. Its
> core is a personal guide that remembers the user:
> - Every reading is written for one person, from what they shared with their
>   guide in previous conversations (first name, the people who matter to
>   them, what is on their mind), not taken from a fixed database of texts.
> - A "My day" tab builds a daily page from the user's own history and
>   conversations.
> - "Avis de recherche": an original, playful poster that imagines the face of
>   the person the user is looking for, built only from closed-list choices
>   (no free text, no user photo), with a safety filter, a "Report" button and
>   a "Delete" button on every portrait.
> - Conversations with the guide continue over days, with memory, and the
>   guide follows up on what was said before.
> - "Défi du jour": three original mini-games (find the hidden pairs, repeat
>   a sequence of symbols, follow a hidden card), playable for fun.
>
> **Where to find each feature.**
> - Tirages tab (bottom bar): free daily items (card of the day, yes/no 3 times
>   a day, mystery number, couple signs, one free "Avis de recherche"), and
>   readings written by the guide at 0.99 EUR each (or included in Premium).
> - "Mon jour" tab (centre): today's page.
> - "Tarifs" tab: the full price table and the purchases below.
> - Mini-games: Tirages tab > "Pour le plaisir" > "Défi du jour".
>
> **In-app purchases (all through Apple, no external payment).**
> auryel_premium_monthly (auto-renewable, 1 month, introductory offer for the
> first month), auryel_consultation, auryel_pack_3_consultations,
> auryel_tirage. "Restore purchases" is in the Tarifs tab and in Profile.
> Subscription management opens Settings > Subscriptions.
>
> **Privacy and third-party AI (5.1.2(i)).** Before anything is sent, a
> consent screen names the providers that receive the user's messages and
> choices (OpenAI, Groq, OpenRouter, and fal.ai for the imagined portraits)
> and asks for explicit agreement. Account deletion is in Profile > delete my
> account (two confirmations, all data deleted on our server).
>
> **Sign-in.** E-mail only on iOS (no third-party login).
>
> **Safety.** 18+ only. A distress safeguard points to emergency numbers
> (3114 / 112 in France) and never shows any offer in that case. Generated
> portraits can be reported or deleted.
>
> **How to test.** Demo account: see the sign-in fields of this submission.
> In-app purchases can be tested with a sandbox account.
>
> Contact: contact@auryelvoyance.com

(Jeux « Défi du jour » : entrée ajoutée le 18/11 dans Tirages > « Pour le
plaisir », Android et iPhone.)

## Vérifié dans le simulateur (18/11/2026, serveur local, base jetable)

Captures : `~/Developer/auryel-release/ios-tirages/` (`avant/`, `apres/`,
`planche_avant.png`, `planche_apres.png`).

- Accord IA en premier écran (prestataires nommés, fal.ai compris).
- « J'ai un code » sur le 1er écran, saisie du code, arrivée « Ton tirage
  t'attend » avec l'e-mail prérempli, compte créé, tirage rattaché, appareil
  enregistré `ios_full` côté serveur.
- Notification « Ton tirage est prêt · Voir mon résultat » affichée appli
  ouverte. **Plantage corrigé** : l'ancien réveil prenait la main sur les
  notifications ; la 1re correction faisait tourner les notifications en
  boucle (plantage), la version finale suit le montage standard Flutter.
- Non vérifié dans le simulateur : l'appui sur la notification (le centre de
  notifications du simulateur ne transmet pas l'appui). À tester sur un vrai
  iPhone avant l'envoi.
- Onglets Tirages, Mon jour, Tarifs : identiques à Android ; Tarifs dit
  « Réglages » et « l'App Store », plus « Google Play ».
- Achat d'un tirage : « Le magasin ne répond pas » tant que `auryel_tirage`
  n'existe pas dans App Store Connect (normal).
- Le simulateur a trouvé `auryel_premium_monthly`, `auryel_consultation` et
  l'annuel (déjà créés lors de la version coach) : vérifier leurs prix
  (6,99 € / 1,99 €) et ajouter l'offre de lancement 2,99 €.
- La carte « Lectures approfondies » apparaît dans Tarifs si les produits
  `auryel_report_*` sont trouvés : les retirer de la vente côté Apple, ou les
  garder (décision de Nathanyel).
