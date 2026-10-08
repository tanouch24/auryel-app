# Brief design Auryel — pour Codex

> Objectif : appliquer la direction « premium » des maquettes à l'app existante,
> **sans refonte complète avant la release Android**. On harmonise d'abord le
> système (thème + composants), puis on retouche seulement les écrans du plan.

Maquettes de référence (claude.ai, à ouvrir dans le navigateur) :

| Maquette | Lien | Écrans Flutter concernés |
|---|---|---|
| Accueil V3 — version « Premium » (pas la V1) | https://claude.ai/artifact/3jXJj1KTxDkd5dc4Mbe8pc | `lib/screens/home_screen.dart` |
| Réveil (réglages, sonnerie, message) | https://claude.ai/artifact/SZzsMCWE66EteH4x88pJHj | `wake_settings_screen.dart`, `wake_ringing_screen.dart`, `wake_after_screen.dart` |
| Partage (résultat, feuille, story) | https://claude.ai/artifact/5K2tVKknYszaf1dwKFD2Cw | `photo_explorer_screen.dart` (résultat main / marc de café), nouveau partage |

Les maquettes donnent la **mise en page et l'ambiance**. Leurs codes couleur
exacts ne font PAS foi : on utilise les tokens de `lib/theme/auryel_theme.dart`.

---

## 1. Règles non négociables

1. **Aucune couleur ni taille en dur dans les écrans.** Tout passe par
   `AuryelColors` / `AuryelText`. S'il manque un token, on l'ajoute dans
   `auryel_theme.dart`, jamais dans l'écran.
2. **Le nom et le portrait de la guide sont toujours dynamiques** (guide
   attitrée de l'utilisatrice). Jamais « Luna » ou « Théa » en dur.
3. **Ne pas toucher à la logique** : quota, temps, consultation, pubs, analytics,
   navigation, API. Uniquement la couche visuelle.
4. **`AiTransparencyNote` reste en place** partout où elle est (chat, choix du
   conseiller, compte). Ne pas la masquer, ne pas la reformuler.
5. **Un écran par lot**, `flutter analyze` propre, tests verts, captures
   avant/après en 390×844. Pas de commit groupé « redesign ».

## 2. Typographie — DÉCIDÉ (Nathanyel, 08/10)

Aujourd'hui l'app est en **Inter seule**. On réintroduit un serif
(**Cormorant Garamond**) **uniquement pour l'affichage** :
- nom de la guide, grandes citations / messages du jour, grande heure du réveil,
  titre d'écran principal ;
- tout le reste (boutons, nav, corps, formulaires, chiffres de l'UI) reste en Inter.

À faire :
- embarquer `fonts/CormorantGaramond/` (Regular 400, Medium 500, SemiBold 600,
  Italic 400/500 ; licence OFL), déclarer la famille dans `pubspec.yaml`.
  Toujours embarqué, jamais `google_fonts` ni réseau ;
- ajouter dans `AuryelText` : `guideName()` (54/500), `quote()` (italique
  21–25/400, interligne 1.25–1.3), `clock()` (68 réglages / 112 sonnerie, 500),
  `displaySerif()` ;
- mettre à jour le commentaire d'en-tête de `AuryelText` (il dit « jamais un
  serif ») pour refléter la nouvelle règle ;
- ne PAS changer `display()` / `body()` existants (call sites).

## 3. Tokens à ajouter (dans `AuryelColors`)

Garder la palette actuelle (fond prune-noir, or `#C6A24E`). Ajouter seulement :

| Token | Usage | Valeur proposée |
|---|---|---|
| `haloViolet` | halo radial derrière le portrait de la guide | `#3B2A7A` à 35–55 % d'opacité, fondu vers transparent |
| `hairlineGold` | liserés fins (arche, séparateurs, cartes actives) | `gold` à 25–55 % d'opacité |
| `glassSurface` | cartes sur fond (Explorer, lignes de réglages) | blanc à 4 % d'opacité |
| `glassBorder` | bord des cartes inactives | blanc à 8 % d'opacité |

## 4. Composants à créer (dans `lib/widgets/`)

| Composant | Description | Réutilisé dans |
|---|---|---|
| `GuideArch` | portrait dans une arche (haut arrondi, bas 14–20 px), liseré or 1.5 px + second liseré extérieur `hairlineGold`, lueur `haloViolet` | Accueil, Réveil, Message, onboarding (révélation de la guide) |
| `GuideQuote` | séparateur fin + petite étoile or + citation italique centrée + signature « — {guide} » | Accueil, Message du jour, résultats Explorer |
| `GoldButton` (existant) | ajouter variante « métal » : dégradé vertical clair→or, ombre douce or, reflet 1 px en haut | CTA principal de chaque écran (un seul par écran) |
| `SectionOverline` | libellé capitales espacées (10–11 px, letterSpacing large, `textMuted`) | toutes les sections |
| `ExplorerCard` | carte 104×124, `glassSurface`, icône fine dans un cercle `hairlineGold`, libellé 2 lignes ; carte « nouveau » avec bord or | Accueil (défilement horizontal, dernière carte coupée) |
| Pastille nav | point or 8 px sur l'icône Consultation quand un message attend (au lieu d'un badge chiffré) | `main_nav_shell.dart` |

## 5. Écrans, dans l'ordre (calé sur le plan de release)

1. **Onboarding V2** (pas de maquette dédiée) : appliquer `GuideArch` +
   `GuideQuote` + `GoldButton` métal à la révélation de la guide. C'est le
   premier « moment wow », il doit ressembler à l'accueil premium.
2. **Résultat main / marc de café + partage** : suivre la maquette Partage.
   - résultat : visuel en haut, « Le message de {guide} » en citation, 3 points
     clés, CTA « Partager mon résultat » + « En parler avec {guide} » ;
   - feuille de partage : aperçu de l'image, choix de la phrase (3 propositions),
     interrupteur « Afficher mon prénom », boutons Story / Vidéo / Message /
     Enregistrer, mention « Seule la phrase choisie est partagée » ;
   - image story 1080×1920 : logo AURYEL, visuel, phrase, « {guide}, ta guide
     Auryel », accroche « Et toi, que dit ta main ? » + lien de téléchargement
     (lien de campagne traçable, pas l'URL du site en dur).
3. **Accueil** : suivre la version Premium (date · AURYEL · temps restant en
   tête, discret, petite taille en or, à droite — reprend le libellé actuel de
   `_TimeAvailableBlock` mais en une ligne courte, ex. « 20 min » ; tap → détail.
   Supprimer l'ancien bloc de temps plus visible.
   `GuideArch` centrée, nom en grand, présentation en italique, message de la
   guide en `GuideQuote`, CTA métal, Explorer en cartes défilantes).
4. **Réveil** — l'onglet RESTE dans la barre du bas, mais l'écran de réglages
   (`wake_settings_screen.dart`) doit devenir le **rituel du matin avec sa
   guide**, pas un réveil générique. Suivre la maquette Réveil :
   - titre « Réveil » + sous-titre « {guide} te réveille avec ton message du
     jour » (remplace « Commence ta journée avec Auryel » / « un réveil
     différent ») ;
   - bloc héros : grande heure en serif, « Demain · dans 8 h 12 »,
     interrupteur, puis les 7 jours en pastilles sur une ligne ;
   - section « CE QUE TU ENTENDS » en lignes simples (pas de cartes) : Voix de
     {guide} · Vidéo d'ambiance · Message du jour (30 s) · Réveil en douceur ;
   - un seul bouton secondaire « Écouter un aperçu » ;
   - **si le réveil a déjà sonné aujourd'hui** : en haut, une carte « Ce matin »
     avec le message du jour + « Réécouter » + « Répondre à {guide} ». C'est ce
     qui rend l'onglet utile tous les jours ;
   - « Tester l'alarme en plein écran » et les réglages avancés (répétition,
     intervalle) passent sous une ligne « Réglages avancés » repliée ;
   - sonnerie et écran après réveil : retouche visuelle selon la maquette.
   La logique alarme / audio pré-généré / plein écran ne bouge pas.
5. **Après la release** : Consultation (chat), Profil, Premium/paywall, reste.

## 6. Textes affichés (règles de contenu)

- **Évocateur, jamais prédictif** : pas de « ce que tu attends arrive », « une
  bonne nouvelle avant vendredi ».
- **Jamais affirmer ce que ressent un tiers** : pas de « Thomas pense à toi ».
- **« {guide} t'a laissé un message / a repensé à… »** seulement si un vrai
  message généré existe derrière. Sinon, ne pas afficher le bloc.
- Jamais de peur, jamais de menace liée au paiement.
- Les textes des maquettes sont des exemples : ne pas les copier en dur.

## 7. Décisions prises (08/10)

- Serif pour l'affichage uniquement (section 2).
- Onglet Réveil conservé, écran repensé en rituel du matin (section 5.4).
- Temps restant affiché sur l'accueil, discret, en tête (section 5.3).
