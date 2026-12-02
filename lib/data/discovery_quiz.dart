import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart' show IconData;
import 'package:phosphor_icons/phosphor_icons.dart';

import '../config/app_mode.dart';
import 'personality_sketch.dart';

/// Quiz de découverte (22/10/2026) : une question par écran, réponses
/// gardées sur l'appareil (OnboardingRecord) et envoyées au serveur pour que
/// le guide s'en souvienne. Deux jeux de questions :
///   * « astro » (Android, web) : signe révélé, thèmes Amour / Travail /
///     Argent / Famille / Moi-même ;
///   * « bien-être » (iPhone, [wellbeingMode]) : AUCUN signe ni voyance,
///     thèmes Énergie / Sommeil / Stress / Relations / Confiance.
///
/// Libellés sans écriture inclusive (jamais de « · ») : tournures neutres.

/// Mode du quiz : le web garde toujours le parcours complet (même sur un
/// iPhone, où `defaultTargetPlatform` vaut iOS).
bool get quizWellbeingMode => wellbeingMode && !kIsWeb;

/// Un choix affiché sur une grande carte.
class QuizOption {
  const QuizOption(this.id, this._label, this.icon, {this.hint});

  final String id;
  final String _label;

  /// iPhone : pas de « ce qui m'attend » (règle Apple 4.3(b), 19/11/2026).
  String get label => id == 'avenir'
      ? pourIphone(_label, 'Y voir plus clair sur la suite')
      : _label;
  final IconData icon;

  /// Petite ligne sous le libellé (facultative).
  final String? hint;
}

// ---------------------------------------------------------------------------
// Thèmes (« Qu'est-ce qui t'amène ? »)
// ---------------------------------------------------------------------------

const List<QuizOption> kQuizThemesAstro = [
  QuizOption('amour', 'Amour', PhosphorIconsLight.heart),
  QuizOption('travail', 'Travail', PhosphorIconsLight.briefcase),
  QuizOption('argent', 'Argent', PhosphorIconsLight.coins),
  QuizOption('famille', 'Famille', PhosphorIconsLight.usersThree),
  QuizOption('moi', 'Moi-même', PhosphorIconsLight.star),
];

const List<QuizOption> kQuizThemesWellbeing = [
  QuizOption('energie', 'Énergie', PhosphorIconsLight.lightning),
  QuizOption('sommeil', 'Sommeil', PhosphorIconsLight.moonStars),
  QuizOption('stress', 'Stress', PhosphorIconsLight.wind),
  QuizOption('relations', 'Relations', PhosphorIconsLight.usersThree),
  QuizOption('confiance', 'Confiance', PhosphorIconsLight.plant),
];

List<QuizOption> quizThemes({required bool wellbeing}) =>
    wellbeing ? kQuizThemesWellbeing : kQuizThemesAstro;

// ---------------------------------------------------------------------------
// Question de suite, selon le thème
// ---------------------------------------------------------------------------

/// Titre de la 2e question pour un thème.
String quizFollowUpTitle(String theme) => switch (theme) {
  'amour' => 'En amour, en ce moment…',
  'travail' => 'Côté travail…',
  'argent' => 'Côté argent, il s’agit…',
  'famille' => 'Dans ta famille, cela concerne…',
  'moi' => 'Ce que tu cherches surtout…',
  'energie' => 'Ton énergie, en ce moment…',
  'sommeil' => 'Tes nuits, en ce moment…',
  'stress' => 'Ce qui te met sous tension…',
  'relations' => 'Cela concerne surtout…',
  'confiance' => 'Ce que tu aimerais travailler…',
  _ => 'Dis-m’en un peu plus',
};

const Map<String, List<QuizOption>> kQuizFollowUps = {
  'amour': [
    QuizOption('couple', 'En couple', PhosphorIconsLight.heartStraight),
    QuizOption('celibataire', 'Célibataire', PhosphorIconsLight.heartHalf),
    QuizOption('complique', 'C’est compliqué', PhosphorIconsLight.heartBreak),
  ],
  'travail': [
    QuizOption('cherche', 'Je cherche', PhosphorIconsLight.magnifyingGlass),
    QuizOption('changer', 'Je veux changer', PhosphorIconsLight.signpost),
    QuizOption('tensions', 'Tensions au travail', PhosphorIconsLight.lightning),
  ],
  'argent': [
    QuizOption('projet', 'D’un projet', PhosphorIconsLight.target),
    QuizOption('difficultes', 'De difficultés', PhosphorIconsLight.wallet),
    QuizOption(
      'decision',
      'D’une décision à prendre',
      PhosphorIconsLight.scales,
    ),
  ],
  'famille': [
    QuizOption('parents', 'Mes parents', PhosphorIconsLight.house),
    QuizOption('enfants', 'Mes enfants', PhosphorIconsLight.baby),
    QuizOption('fratrie', 'Frères et sœurs', PhosphorIconsLight.users),
    QuizOption('conflit', 'Un conflit', PhosphorIconsLight.chatsCircle),
  ],
  'moi': [
    QuizOption('confiance', 'Confiance en moi', PhosphorIconsLight.plant),
    QuizOption('sens', 'Trouver du sens', PhosphorIconsLight.compass),
    QuizOption('decision', 'Une décision', PhosphorIconsLight.signpost),
  ],
  'energie': [
    QuizOption('fatigue', 'La fatigue me pèse', PhosphorIconsLight.batteryLow),
    QuizOption('motivation', 'Je manque d’élan', PhosphorIconsLight.trendUp),
    QuizOption('rythme', 'Retrouver un rythme', PhosphorIconsLight.sunHorizon),
  ],
  'sommeil': [
    QuizOption('endormir', 'Du mal à m’endormir', PhosphorIconsLight.bed),
    QuizOption('reveils', 'Je me réveille la nuit', PhosphorIconsLight.moon),
    QuizOption(
      'reposer',
      'Des nuits peu reposantes',
      PhosphorIconsLight.cloudMoon,
    ),
  ],
  'stress': [
    QuizOption(
      'travail',
      'La pression au travail',
      PhosphorIconsLight.briefcase,
    ),
    QuizOption('pensees', 'Des pensées qui tournent', PhosphorIconsLight.waves),
    QuizOption(
      'inquietude',
      'Une période d’inquiétude',
      PhosphorIconsLight.cloud,
    ),
  ],
  'relations': [
    QuizOption('couple', 'Mon couple', PhosphorIconsLight.heart),
    QuizOption('famille', 'Ma famille', PhosphorIconsLight.house),
    QuizOption('amis', 'Mes amis', PhosphorIconsLight.users),
    QuizOption('solitude', 'La solitude', PhosphorIconsLight.person),
  ],
  'confiance': [
    QuizOption('estime', 'L’estime de moi', PhosphorIconsLight.flowerLotus),
    QuizOption('oser', 'Oser m’affirmer', PhosphorIconsLight.megaphone),
    QuizOption('changement', 'Un changement à vivre', PhosphorIconsLight.path),
  ],
};

List<QuizOption> quizFollowUps(String theme) =>
    kQuizFollowUps[theme] ?? const [];

// ---------------------------------------------------------------------------
// Humeur (échelle 1 à 5) et attente
// ---------------------------------------------------------------------------

const List<QuizOption> kQuizMoods = [
  QuizOption('1', 'Pas bien', PhosphorIconsLight.smileySad),
  QuizOption('2', 'Bof', PhosphorIconsLight.smileyNervous),
  QuizOption('3', 'Ça va', PhosphorIconsLight.smileyMeh),
  QuizOption('4', 'Bien', PhosphorIconsLight.smiley),
  QuizOption('5', 'Très bien', PhosphorIconsLight.smileyWink),
];

/// Petite phrase d'écho sous l'échelle d'humeur.
String quizMoodEcho(int mood) => switch (mood) {
  1 => 'Merci de le dire. On ira doucement.',
  2 => 'C’est noté. On va regarder ça ensemble.',
  3 => 'D’accord. On peut toujours aller un peu mieux.',
  4 => 'Tant mieux. Gardons cet élan.',
  _ => 'Quelle belle énergie. Profitons-en.',
};

String quizMoodLabel(int mood) =>
    (mood >= 1 && mood <= 5) ? kQuizMoods[mood - 1].label : '';

const List<QuizOption> kQuizExpectationsAstro = [
  QuizOption('claire', 'Une réponse claire', PhosphorIconsLight.lightbulb),
  QuizOption('ecoute', 'Qu’on m’écoute', PhosphorIconsLight.ear),
  QuizOption(
    'comprendre',
    'Comprendre ce qui se passe',
    PhosphorIconsLight.eye,
  ),
  QuizOption('avenir', 'Savoir ce qui m’attend', PhosphorIconsLight.moonStars),
];

const List<QuizOption> kQuizExpectationsWellbeing = [
  QuizOption('conseils', 'Des conseils concrets', PhosphorIconsLight.lightbulb),
  QuizOption('ecoute', 'Qu’on m’écoute', PhosphorIconsLight.ear),
  QuizOption('energie', 'Retrouver de l’énergie', PhosphorIconsLight.sun),
  QuizOption('dormir', 'Mieux dormir', PhosphorIconsLight.moon),
];

List<QuizOption> quizExpectations({required bool wellbeing}) =>
    wellbeing ? kQuizExpectationsWellbeing : kQuizExpectationsAstro;

String? _labelIn(List<QuizOption> options, String? id) {
  for (final o in options) {
    if (o.id == id) return o.label;
  }
  return null;
}

// ---------------------------------------------------------------------------
// Signe (Android / web uniquement)
// ---------------------------------------------------------------------------

/// Symbole du signe (variation « texte » pour éviter l'emoji en couleur).
const Map<String, String> kZodiacGlyphs = {
  'Bélier': '♈︎',
  'Taureau': '♉︎',
  'Gémeaux': '♊︎',
  'Cancer': '♋︎',
  'Lion': '♌︎',
  'Vierge': '♍︎',
  'Balance': '♎︎',
  'Scorpion': '♏︎',
  'Sagittaire': '♐︎',
  'Capricorne': '♑︎',
  'Verseau': '♒︎',
  'Poissons': '♓︎',
};

/// Ligne courte affichée à la révélation du signe (sans accord de genre).
const Map<String, String> kZodiacRevealLines = {
  'Bélier': 'L’élan d’abord, les questions après.',
  'Taureau': 'Solide, fidèle, et plus sensible qu’il n’y paraît.',
  'Gémeaux': 'L’esprit vif, toujours en mouvement.',
  'Cancer': 'Un cœur qui protège ceux qu’il aime.',
  'Lion': 'Une lumière qui ne passe pas inaperçue.',
  'Vierge': 'Un regard précis, qui voit ce que d’autres ratent.',
  'Balance': 'La quête d’harmonie, même quand tout tangue.',
  'Scorpion': 'Une intensité rare, une intuition qui ne trompe pas.',
  'Sagittaire': 'Le goût du large et des grandes questions.',
  'Capricorne': 'La patience de ceux qui bâtissent pour durer.',
  'Verseau': 'Un esprit libre, toujours un pas en avance.',
  'Poissons': 'Une sensibilité qui capte tout, même le non-dit.',
};

// ---------------------------------------------------------------------------
// Réponses
// ---------------------------------------------------------------------------

/// Réponses du quiz. Sérialisables (OnboardingRecord) ; [toServerPayload]
/// donne le corps de `POST /api/app/onboarding-answers`.
class QuizAnswers {
  const QuizAnswers({
    required this.mode,
    this.theme,
    this.subTheme,
    this.mood,
    this.expectation,
    this.recommendedGuide,
    this.chosenGuide,
    this.sign,
    this.answeredAt,
  });

  /// « astro » ou « wellbeing ».
  final String mode;
  final String? theme;
  final String? subTheme;

  /// 1 (pas bien) à 5 (très bien).
  final int? mood;
  final String? expectation;
  final String? recommendedGuide;
  final String? chosenGuide;

  /// Signe solaire (mode astro uniquement).
  final String? sign;
  final DateTime? answeredAt;

  bool get wellbeing => mode == 'wellbeing';

  String? get themeLabel => _labelIn(quizThemes(wellbeing: wellbeing), theme);
  String? get subThemeLabel =>
      theme == null ? null : _labelIn(quizFollowUps(theme!), subTheme);
  String? get expectationLabel =>
      _labelIn(quizExpectations(wellbeing: wellbeing), expectation);

  QuizAnswers copyWith({
    String? theme,
    String? subTheme,
    int? mood,
    String? expectation,
    String? recommendedGuide,
    String? chosenGuide,
    String? sign,
    DateTime? answeredAt,
    bool clearSubTheme = false,
  }) => QuizAnswers(
    mode: mode,
    theme: theme ?? this.theme,
    subTheme: clearSubTheme ? null : (subTheme ?? this.subTheme),
    mood: mood ?? this.mood,
    expectation: expectation ?? this.expectation,
    recommendedGuide: recommendedGuide ?? this.recommendedGuide,
    chosenGuide: chosenGuide ?? this.chosenGuide,
    sign: sign ?? this.sign,
    answeredAt: answeredAt ?? this.answeredAt,
  );

  Map<String, dynamic> toJson() => {
    'mode': mode,
    'theme': theme,
    'subTheme': subTheme,
    'mood': mood,
    'expectation': expectation,
    'recommendedGuide': recommendedGuide,
    'chosenGuide': chosenGuide,
    'sign': sign,
    'answeredAt': answeredAt?.toIso8601String(),
  };

  factory QuizAnswers.fromJson(Map<String, dynamic> json) => QuizAnswers(
    mode: json['mode'] == 'wellbeing' ? 'wellbeing' : 'astro',
    theme: json['theme'] as String?,
    subTheme: json['subTheme'] as String?,
    mood: (json['mood'] as num?)?.toInt(),
    expectation: json['expectation'] as String?,
    recommendedGuide: json['recommendedGuide'] as String?,
    chosenGuide: json['chosenGuide'] as String?,
    sign: json['sign'] as String?,
    answeredAt: DateTime.tryParse(json['answeredAt'] as String? ?? ''),
  );

  /// Résumé en français, prêt à être glissé dans la mémoire du guide.
  String get summaryFr {
    final parts = <String>[];
    final t = themeLabel;
    if (t != null) {
      final s = subThemeLabel;
      parts.add('Sujet : $t${s == null ? '' : ' (${s.toLowerCase()})'}.');
    }
    final m = mood;
    if (m != null) {
      parts.add('Humeur : ${quizMoodLabel(m).toLowerCase()} ($m/5).');
    }
    final e = expectationLabel;
    if (e != null) parts.add('Attente : ${e.toLowerCase()}.');
    return parts.join(' ');
  }

  /// Corps JSON de `POST /api/app/onboarding-answers` (cf. rapport).
  Map<String, dynamic> toServerPayload() => {
    'version': 1,
    'mode': mode,
    'theme': theme,
    'theme_label': themeLabel,
    'sub_theme': subTheme,
    'sub_theme_label': subThemeLabel,
    'mood': mood,
    'mood_label': mood == null ? null : quizMoodLabel(mood!),
    'expectation': expectation,
    'expectation_label': expectationLabel,
    'recommended_guide': recommendedGuide,
    'chosen_guide': chosenGuide,
    'sign': wellbeing ? null : sign,
    'answered_at': answeredAt?.toUtc().toIso8601String(),
    'summary_fr': summaryFr,
  };
}

// ---------------------------------------------------------------------------
// Guide recommandé
// ---------------------------------------------------------------------------

/// Guide conseillé selon les réponses (clé backend). Correspondance avec les
/// spécialités de `kAdvisors` : Amour -> Séléna / Luna, Travail et Argent ->
/// Maïa / Orion / Kaël, Famille -> Raphaël, Moi-même -> Kaël / Cassandre.
String recommendGuideKey(QuizAnswers a) {
  final sub = a.subTheme;
  switch (a.theme) {
    case 'amour':
      return sub == 'complique' ? 'luna' : 'selena';
    case 'travail':
      return switch (sub) {
        'changer' => 'kael',
        'tensions' => 'orion',
        _ => 'maia',
      };
    case 'argent':
      return sub == 'projet' ? 'orion' : 'maia';
    case 'famille':
      return 'raphael';
    case 'moi':
      return switch (sub) {
        'sens' => 'cassandre',
        'decision' => 'orion',
        _ => 'kael',
      };
    // Bien-être.
    case 'energie':
      return 'thea';
    case 'sommeil':
      return 'luna';
    case 'stress':
      return 'maia';
    case 'relations':
      return 'raphael';
    case 'confiance':
      return 'kael';
  }
  return a.wellbeing ? 'maia' : 'selena';
}

/// « Séléna connaît bien les histoires de cœur. »
String recommendationReason(String guideName, QuizAnswers a) {
  final topic = switch (a.theme) {
    'amour' => 'les histoires de cœur',
    'travail' => 'les questions de travail',
    'argent' => 'les questions d’argent',
    'famille' => 'les liens de famille',
    'moi' => 'les moments où l’on se cherche',
    'energie' => 'les baisses d’énergie',
    'sommeil' => 'les nuits agitées',
    'stress' => 'les périodes de tension',
    'relations' => 'les liens avec les autres',
    'confiance' => 'le chemin vers la confiance',
    _ => 'ce que tu traverses',
  };
  return '$guideName connaît bien $topic.';
}

// ---------------------------------------------------------------------------
// 1re bulle du guide et amorces
// ---------------------------------------------------------------------------

const Map<String, String> _openers = {
  'amour/couple':
      'Tu m’as dit que ton cœur est pris en ce moment. Raconte-moi ce qui se '
      'passe entre vous.',
  'amour/celibataire':
      'Tu m’as dit que ton cœur est libre en ce moment. Raconte-moi ce que tu '
      'espères.',
  'amour/complique':
      'Tu m’as dit que c’est compliqué en amour… raconte-moi ce qui se passe.',
  'amour': 'Tu m’as dit que c’est l’amour qui t’occupe. Raconte-moi ce qui se passe.',
  'travail/cherche':
      'Tu m’as dit que tu cherches ta place côté travail. Raconte-moi où tu en '
      'es.',
  'travail/changer':
      'Tu m’as dit que tu as envie de changer de travail. Qu’est-ce qui te '
      'retient encore ?',
  'travail/tensions':
      'Tu m’as dit qu’il y a des tensions au travail. Raconte-moi ce qui se '
      'passe.',
  'travail':
      'Tu m’as dit que c’est le travail qui t’occupe. Raconte-moi où tu en es.',
  'argent/projet':
      'Tu m’as parlé d’un projet qui touche à l’argent. Raconte-moi ce que tu '
      'as en tête.',
  'argent/difficultes':
      'Tu m’as dit que l’argent te pèse en ce moment. Raconte-moi ce qui se '
      'passe.',
  'argent/decision':
      'Tu m’as dit qu’une décision d’argent t’attend. Laquelle ?',
  'argent':
      'Tu m’as dit que c’est l’argent qui t’occupe. Raconte-moi où tu en es.',
  'famille/parents':
      'Tu m’as parlé de tes parents. Raconte-moi ce qui se passe avec eux.',
  'famille/enfants':
      'Tu m’as parlé de tes enfants. Qu’est-ce qui t’occupe le cœur en ce '
      'moment ?',
  'famille/fratrie':
      'Tu m’as parlé de tes frères et sœurs. Raconte-moi ce qui se joue entre '
      'vous.',
  'famille/conflit':
      'Tu m’as dit qu’il y a un conflit dans ta famille. Raconte-moi ce qui '
      's’est passé.',
  'famille': 'Tu m’as parlé de ta famille. Raconte-moi ce qui se passe.',
  'moi/confiance':
      'Tu m’as dit que tu veux reprendre confiance en toi. Qu’est-ce qui t’en '
      'empêche en ce moment ?',
  'moi/sens':
      'Tu m’as dit que tu cherches du sens. Qu’est-ce qui te manque le plus en '
      'ce moment ?',
  'moi/decision': 'Tu m’as dit qu’une décision t’attend. Raconte-moi laquelle.',
  'moi':
      'Tu m’as dit que c’est toi, le sujet. Raconte-moi ce qui te traverse en '
      'ce moment.',
  'energie/fatigue':
      'Tu m’as dit que la fatigue te pèse. Raconte-moi à quoi ressemblent tes '
      'journées en ce moment.',
  'energie/motivation':
      'Tu m’as dit que tu manques d’élan. Depuis quand le sens-tu ?',
  'energie/rythme':
      'Tu m’as dit que tu veux retrouver un rythme. Raconte-moi ta journée '
      'type.',
  'energie':
      'Tu m’as parlé de ton énergie. Raconte-moi comment tu te sens dans la '
      'journée.',
  'sommeil/endormir':
      'Tu m’as dit que tu as du mal à t’endormir. Qu’est-ce qui tourne dans ta '
      'tête le soir ?',
  'sommeil/reveils':
      'Tu m’as dit que tu te réveilles la nuit. Raconte-moi comment se passent '
      'tes nuits.',
  'sommeil/reposer':
      'Tu m’as dit que tes nuits ne te reposent pas. Raconte-moi ton coucher, '
      'en ce moment.',
  'sommeil':
      'Tu m’as parlé de ton sommeil. Raconte-moi comment se passent tes nuits.',
  'stress/travail':
      'Tu m’as parlé de pression au travail. Qu’est-ce qui pèse le plus ?',
  'stress/pensees':
      'Tu m’as dit que tes pensées tournent en boucle. Lesquelles reviennent '
      'le plus ?',
  'stress/inquietude':
      'Tu m’as dit que tu traverses une période d’inquiétude. Raconte-moi ce '
      'qui t’occupe.',
  'stress': 'Tu m’as parlé de stress. Raconte-moi ce qui te met sous tension.',
  'relations/couple':
      'Tu m’as parlé de ton couple. Raconte-moi ce qui se passe entre vous.',
  'relations/famille':
      'Tu m’as parlé de ta famille. Raconte-moi ce qui se passe.',
  'relations/amis': 'Tu m’as parlé de tes amis. Qu’est-ce qui te travaille ?',
  'relations/solitude':
      'Tu m’as parlé de solitude. Raconte-moi depuis quand tu la ressens.',
  'relations': 'Tu m’as parlé de tes relations. Raconte-moi ce qui se passe.',
  'confiance/estime':
      'Tu m’as dit que tu veux mieux t’estimer. Que te reproches-tu le plus '
      'souvent ?',
  'confiance/oser':
      'Tu m’as dit que tu aimerais oser t’affirmer. Dans quelle situation '
      'surtout ?',
  'confiance/changement':
      'Tu m’as dit qu’un changement t’attend. Raconte-moi lequel.',
  'confiance':
      'Tu m’as parlé de confiance en toi. Raconte-moi ce qui te freine.',
};

/// Question du guide dans sa 1re bulle, à la place de l'intuition générique.
/// En mode astro, le signe est cité brièvement (« Gémeaux… tu m'as dit… »).
/// Humeur basse (1-2) : une phrase d'attention avant.
String? quizOpeningLine(QuizAnswers a, {DateTime? birthDate}) {
  final theme = a.theme;
  if (theme == null) return null;
  final line = _openers['$theme/${a.subTheme}'] ?? _openers[theme];
  if (line == null) return null;
  final sign = a.wellbeing || birthDate == null
      ? null
      : zodiacSignFor(birthDate);
  final body = sign == null
      ? line
      : '$sign… ${line[0].toLowerCase()}${line.substring(1)}';
  final low = (a.mood ?? 3) <= 2;
  return low ? 'Ce n’est pas facile en ce moment, je le sens. $body' : body;
}
