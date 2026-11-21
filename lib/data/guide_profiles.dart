import 'package:flutter/widgets.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../config/app_mode.dart';

/// Thèmes de consultation (accueil, onglet Consulter, fiches) : un appui
/// ouvre la discussion avec la phrase en BROUILLON dans le champ, jamais
/// envoyée automatiquement (même règle que les amorces du premier message).
class ConsultTheme {
  const ConsultTheme({
    required this.key,
    required this.label,
    required this.icon,
    required String phrase,
    String? phraseIphone,
  }) : _phrase = phrase,
       _phraseIphone = phraseIphone;

  /// Clé stable (tests, filtres) : amour / ex / travail / argent / famille /
  /// decision.
  final String key;
  final String label;
  final IconData icon;
  final String _phrase;
  final String? _phraseIphone;

  /// Sur iPhone (19/11/2026, règle Apple 4.3(b)) : formulation de coach.
  String get phrase => modeReflexion ? (_phraseIphone ?? _phrase) : _phrase;
}

const List<ConsultTheme> kConsultThemes = [
  ConsultTheme(
    key: 'amour',
    label: 'Amour',
    icon: PhosphorIconsRegular.heart,
    phrase: 'J’aimerais que tu regardes ma situation amoureuse… ',
  ),
  ConsultTheme(
    key: 'ex',
    label: 'Mon ex',
    icon: PhosphorIconsRegular.heartBreak,
    phrase: 'J’aimerais savoir où en est mon ex par rapport à moi… ',
    phraseIphone: 'J’aimerais parler de mon ex et de ce que je ressens… ',
  ),
  ConsultTheme(
    key: 'travail',
    label: 'Travail',
    icon: PhosphorIconsRegular.briefcase,
    phrase: 'J’aimerais que tu regardes ma situation au travail… ',
  ),
  ConsultTheme(
    key: 'argent',
    label: 'Argent',
    icon: PhosphorIconsRegular.coins,
    phrase: 'J’aimerais que tu regardes ma situation financière… ',
  ),
  ConsultTheme(
    key: 'famille',
    label: 'Famille',
    icon: PhosphorIconsRegular.usersThree,
    phrase: 'J’aimerais que tu regardes une situation dans ma famille… ',
  ),
  ConsultTheme(
    key: 'decision',
    label: 'Une décision',
    icon: PhosphorIconsRegular.signpost,
    phrase: 'J’ai une décision à prendre et j’aimerais ton regard… ',
  ),
];

/// Ce que la fiche d'un guide montre en plus de sa présentation : ses
/// sujets (filtres de l'onglet Consulter), son style en quelques mots,
/// trois questions qu'on lui pose souvent (un appui = brouillon dans le
/// champ) et un court exemple de réponse dans sa voix. Aucun chiffre,
/// aucun avis : rien qui ne soit vrai pour un guide IA.
class GuideProfile {
  const GuideProfile({
    required this.themes,
    required this.style,
    required this.questions,
    required this.sample,
  });

  /// Clés de [kConsultThemes] (et `tarot`).
  final List<String> themes;
  final String style;
  final List<String> questions;
  final String sample;
}

const Map<String, GuideProfile> kGuideProfiles = {
  'selena': GuideProfile(
    themes: ['amour', 'ex', 'famille'],
    style: 'Directe et posée',
    questions: [
      'Pense-t-il encore à moi ?',
      'Pourquoi ce silence entre nous ?',
      'Cette relation a-t-elle un avenir ?',
    ],
    sample:
        'Ce silence ne vient pas d’un désintérêt : il se protège. Laisse-lui '
        'quelques jours, puis écris court, sans reproche.',
  ),
  'luna': GuideProfile(
    themes: ['amour', 'ex'],
    style: 'Franche et intuitive',
    questions: [
      'Mon ex va-t-il revenir ?',
      'Dois-je tourner la page ?',
      'Que ressent-il vraiment ?',
    ],
    sample:
        'Je sens encore un fil entre vous, mais il ne tire pas dans le même '
        'sens. Lui regarde en arrière, toi tu cherches une réponse.',
  ),
  'maia': GuideProfile(
    themes: ['decision', 'travail', 'argent'],
    style: 'Posée et précise',
    questions: [
      'Dois-je accepter ce poste ?',
      'Quelle option est la bonne pour moi ?',
      'Comment sortir de cette situation ?',
    ],
    sample:
        'Tu hésites entre deux portes, mais l’une est déjà entrouverte. '
        'Regardons d’abord celle-là, point par point.',
  ),
  'thea': GuideProfile(
    themes: ['amour', 'famille', 'decision'],
    style: 'Analytique et claire',
    questions: [
      'Pourquoi je revis toujours la même histoire ?',
      'Quel cycle est en train de se fermer ?',
      'Qu’est-ce qui bloque chez moi ?',
    ],
    sample:
        'Ce n’est pas la première fois que tu attends quelqu’un qui recule. '
        'Le schéma est là, et cette fois tu le vois.',
  ),
  'cassandre': GuideProfile(
    themes: ['amour', 'travail', 'famille', 'decision'],
    style: 'Équilibrée, sans jugement',
    questions: [
      'Que me réservent les prochains mois ?',
      'Où en est ma vie en ce moment ?',
      'Sur quoi dois-je me concentrer ?',
    ],
    sample:
        'En prenant de la hauteur, je vois une période de tri : ce qui '
        'compte vraiment reste, le reste s’éloigne de lui-même.',
  ),
  'myriam': GuideProfile(
    themes: ['tarot', 'amour', 'decision'],
    style: 'Rigoureuse, guidée par le tarot',
    questions: [
      'Que disent les cartes sur ma relation ?',
      'Peux-tu lire mon tirage du jour ?',
      'Que dit le tarot sur mon travail ?',
    ],
    sample:
        'Ton tirage parle d’attente active : rien n’est figé, mais c’est à '
        'toi de faire le premier pas concret.',
  ),
  'orion': GuideProfile(
    themes: ['decision', 'travail', 'argent'],
    style: 'Calme et pragmatique',
    questions: [
      'Comment prendre du recul ?',
      'Est-ce le bon moment pour changer ?',
      'Que faire de cette dette ?',
    ],
    sample:
        'Pose d’abord ce qui ne bougera pas, quoi que tu choisisses. Le '
        'reste devient beaucoup plus simple à trancher.',
  ),
  'ezra': GuideProfile(
    themes: ['decision', 'amour', 'travail'],
    style: 'Franc, sans détour',
    questions: [
      'Dis-moi la vérité sur ma situation.',
      'Est-ce qu’il me ment ?',
      'Suis-je en train de perdre mon temps ?',
    ],
    sample:
        'Je vais être franc : tu connais déjà la réponse, tu attends juste '
        'qu’on te donne la permission de la suivre.',
  ),
  'kael': GuideProfile(
    themes: ['ex', 'travail', 'decision'],
    style: 'Doux et progressif',
    questions: [
      'Comment vivre ce nouveau départ ?',
      'Ce changement est-il le bon ?',
      'Quand vais-je aller mieux ?',
    ],
    sample:
        'Tu es entre deux étapes, et c’est inconfortable. Ce qui se ferme '
        'te libère de la place pour ce qui arrive.',
  ),
  'raphael': GuideProfile(
    themes: ['amour', 'famille', 'ex'],
    style: 'Empathique et attentif',
    questions: [
      'Pourquoi on se dispute autant ?',
      'Comment renouer avec ma mère ?',
      'Qu’est-ce qui nous éloigne ?',
    ],
    sample:
        'Ce qui vous éloigne n’est pas un manque d’amour, c’est un non-dit. '
        'Le jour où il est posé, tout se détend.',
  ),
};

/// Profil d'un guide par sa clé backend ; jamais `null` pour les 10 guides.
GuideProfile? guideProfileOf(String guideKey) =>
    (modeReflexion ? kGuideProfilesIphone[guideKey] : null) ??
    kGuideProfiles[guideKey];

/// iPhone (19/11/2026, règle Apple 4.3(b)) : questions et exemples de coach,
/// sans rien prédire. Les guides absents gardent leur fiche commune.
const Map<String, GuideProfile> kGuideProfilesIphone = {
  'selena': GuideProfile(
    themes: ['amour', 'ex', 'famille'],
    style: 'Directe et posée',
    questions: [
      'Comment lui dire ce que je ressens ?',
      'Pourquoi ce silence me pèse autant ?',
      'Qu’est-ce que je veux vraiment dans cette relation ?',
    ],
    sample:
        'Ce silence te pèse parce que tu attends une réponse. Et si tu '
        'écrivais d’abord ce que toi, tu as envie de dire ?',
  ),
  'luna': GuideProfile(
    themes: ['amour', 'ex'],
    style: 'Franche et chaleureuse',
    questions: [
      'Comment tourner la page ?',
      'Dois-je reprendre contact ?',
      'Pourquoi je pense encore à lui ?',
    ],
    sample:
        'Tu regardes encore en arrière, et c’est normal. Regardons ensemble '
        'ce qui te retient, et ce dont tu as besoin maintenant.',
  ),
  'maia': GuideProfile(
    themes: ['decision', 'travail', 'argent'],
    style: 'Posée et précise',
    questions: [
      'Dois-je accepter ce poste ?',
      'Comment choisir entre deux options ?',
      'Comment sortir de cette situation ?',
    ],
    sample:
        'Tu hésites entre deux options. Posons-les côte à côte, point par '
        'point, et regardons laquelle te ressemble.',
  ),
  'thea': GuideProfile(
    themes: ['amour', 'famille', 'decision'],
    style: 'Analytique et claire',
    questions: [
      'Pourquoi je revis toujours la même histoire ?',
      'Comment sortir de ce schéma ?',
      'Qu’est-ce qui bloque chez moi ?',
    ],
    sample:
        'Ce n’est pas la première fois que tu attends quelqu’un qui recule. '
        'Le schéma est là, et cette fois tu le vois.',
  ),
  'cassandre': GuideProfile(
    themes: ['amour', 'travail', 'famille', 'decision'],
    style: 'Équilibrée, sans jugement',
    questions: [
      'Où en est ma vie en ce moment ?',
      'Sur quoi dois-je me concentrer ?',
      'Comment prendre de la hauteur ?',
    ],
    sample:
        'En prenant de la hauteur, on voit souvent une période de tri : '
        'gardons ce qui compte vraiment pour toi.',
  ),
  'myriam': GuideProfile(
    themes: ['tarot', 'amour', 'decision'],
    style: 'Rigoureuse, cartes de réflexion',
    questions: [
      'Peux-tu m’aider à réfléchir avec mes cartes ?',
      'Que m’évoque ma carte du jour ?',
      'Comment voir ma relation autrement ?',
    ],
    sample:
        'Ta carte parle de patience. Où en as-tu besoin en ce moment, et '
        'quel petit pas pourrais-tu faire ?',
  ),
  'ezra': GuideProfile(
    themes: ['decision', 'amour', 'travail'],
    style: 'Franc, sans détour',
    questions: [
      'Dis-moi franchement ce que tu en penses.',
      'Comment savoir s’il est sincère avec moi ?',
      'Suis-je en train de perdre mon temps ?',
    ],
    sample:
        'Je vais être franc : tu connais déjà la réponse, tu attends juste '
        'qu’on te donne la permission de la suivre.',
  ),
  'kael': GuideProfile(
    themes: ['ex', 'travail', 'decision'],
    style: 'Doux et progressif',
    questions: [
      'Comment vivre ce nouveau départ ?',
      'Comment savoir si ce changement me convient ?',
      'Comment aller mieux, pas à pas ?',
    ],
    sample:
        'Tu es entre deux étapes, et c’est inconfortable. Ce qui se ferme '
        'te laisse de la place pour la suite.',
  ),
};

/// Libellé court d'un thème (`tarot` compris) pour les puces de filtre.
String consultThemeLabel(String key) {
  if (key == 'tarot') return pourIphone('Tarot', 'Réflexion');
  for (final t in kConsultThemes) {
    if (t.key == key) return t.label;
  }
  return key;
}
