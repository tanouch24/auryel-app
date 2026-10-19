/// Intuition du guide dans son message d'accueil (2e bulle), à partir de la
/// date de naissance (signe solaire). Ce n'est plus une liste d'adjectifs :
/// une phrase sur le MOMENT présent, posée comme une question qui accroche
/// (« … Je me trompe ? »). Deux variantes par signe, choix stable par compte.
///
/// Accords : genre inconnu -> tournure sans accord (jamais de « · ») ; genre
/// déclaré (Femme / Homme) -> accord correct.
///
/// ⚠️ Textes DUPLIQUÉS côté serveur (`_ESQUISSES_SIGNE` dans auryel_bot.py)
/// pour que le guide sache ce qu'il a dit : toute modification doit être
/// faite des deux côtés (mêmes signes, mêmes plages, mêmes phrases).
library;

/// (mois, jour de début, signe), même découpage que `calcul_signe` serveur.
const _signRanges = <(int, int, String)>[
  (1, 20, 'Verseau'),
  (2, 21, 'Poissons'),
  (3, 21, 'Bélier'),
  (4, 20, 'Taureau'),
  (5, 21, 'Gémeaux'),
  (6, 21, 'Cancer'),
  (7, 23, 'Lion'),
  (8, 23, 'Vierge'),
  (9, 23, 'Balance'),
  (10, 23, 'Scorpion'),
  (11, 22, 'Sagittaire'),
  (12, 22, 'Capricorne'),
];

/// Une intuition : texte sans accord, et versions accordées quand la phrase
/// en a besoin (sinon le texte neutre sert pour tout le monde).
class SignIntuition {
  const SignIntuition(this.neutral, {this.masculine, this.feminine});

  final String neutral;
  final String? masculine;
  final String? feminine;

  /// `gender` : « f », « m », sinon inconnu.
  String forGender(String? gender) => switch (gender) {
    'f' => feminine ?? neutral,
    'm' => masculine ?? neutral,
    _ => neutral,
  };
}

const Map<String, List<SignIntuition>> kSignIntuitions = {
  'Bélier': [
    SignIntuition(
      'Bélier… je parie que tu voudrais que les choses avancent plus vite '
      'qu’elles ne le font en ce moment. Je me trompe ?',
    ),
    SignIntuition(
      'Bélier… j’ai l’impression que tu te bats sur un front en ce moment, '
      'et que tu n’oses pas trop dire que ça te fatigue. C’est ça ?',
    ),
  ],
  'Taureau': [
    SignIntuition(
      'Taureau… je sens que tu tiens bon sur quelque chose en ce moment, '
      'alors qu’une partie de toi aimerait juste un peu de calme. Je me '
      'trompe ?',
    ),
    SignIntuition(
      'Taureau… je parie qu’un changement te travaille ces temps-ci, et que '
      'tu hésites à lâcher ce que tu connais. C’est ça ?',
    ),
  ],
  'Gémeaux': [
    SignIntuition(
      'Gémeaux… je parie que ta tête tourne à cent à l’heure en ce moment, '
      'et qu’une question revient souvent le soir. Je me trompe ?',
    ),
    SignIntuition(
      'Gémeaux… j’ai l’impression que tu jongles avec plusieurs choses en ce '
      'moment, et qu’il y en a une que tu n’arrives pas à trancher. C’est ça ?',
    ),
  ],
  'Cancer': [
    SignIntuition(
      'Cancer… je sens que tu portes beaucoup les autres en ce moment, et '
      'qu’on pense rarement à te demander comment tu vas. Je me trompe ?',
    ),
    SignIntuition(
      'Cancer… j’ai l’impression qu’une histoire de cœur ou de famille te '
      'pèse ces jours-ci, plus que tu ne le montres. C’est ça ?',
    ),
  ],
  'Lion': [
    SignIntuition(
      'Lion… je parie que tu donnes beaucoup en ce moment, sans recevoir la '
      'reconnaissance que tu mérites. Je me trompe ?',
    ),
    SignIntuition(
      'Lion… je sens que tu as envie de briller à nouveau, mais que quelque '
      'chose te freine ces temps-ci. C’est ça ?',
    ),
  ],
  'Vierge': [
    SignIntuition(
      'Vierge… je parie que tu repasses certains détails en boucle le soir '
      'ces temps-ci, en te demandant si tu as fait ce qu’il fallait. Je me '
      'trompe ?',
    ),
    SignIntuition(
      'Vierge… j’ai l’impression que tu tiens tout à bout de bras en ce '
      'moment, et que tu aimerais pouvoir souffler un peu. C’est ça ?',
    ),
  ],
  'Balance': [
    SignIntuition(
      'Balance… je sens qu’un choix te travaille en ce moment, et que tu as '
      'peur de décevoir quelqu’un, quoi que tu décides. Je me trompe ?',
    ),
    SignIntuition(
      'Balance… je parie que tu fais beaucoup pour garder la paix autour de '
      'toi en ce moment, quitte à ravaler ce que tu ressens. C’est ça ?',
    ),
  ],
  'Scorpion': [
    SignIntuition(
      'Scorpion… je sens que tu gardes quelque chose pour toi en ce moment, '
      'quelque chose de plus profond que ce que tu montres. Je me trompe ?',
    ),
    SignIntuition(
      'Scorpion… j’ai l’impression qu’une personne occupe beaucoup tes '
      'pensées ces temps-ci, peut-être plus que tu ne voudrais l’admettre. '
      'C’est ça ?',
    ),
  ],
  'Sagittaire': [
    SignIntuition(
      'Sagittaire… je parie que tu as besoin d’air en ce moment, que quelque '
      'chose te paraît trop étroit dans ta vie. Je me trompe ?',
    ),
    SignIntuition(
      'Sagittaire… je sens qu’une envie de changement te trotte dans la '
      'tête ces temps-ci, sans que tu saches encore par où commencer. '
      'C’est ça ?',
    ),
  ],
  'Capricorne': [
    SignIntuition(
      'Capricorne… je parie que tu portes beaucoup de choses sans t’appuyer '
      'sur personne en ce moment, et sans trop te plaindre. Je me trompe ?',
      masculine:
          'Capricorne… je parie que tu avances seul sur beaucoup de choses en '
          'ce moment, et sans trop te plaindre. Je me trompe ?',
      feminine:
          'Capricorne… je parie que tu avances seule sur beaucoup de choses '
          'en ce moment, et sans trop te plaindre. Je me trompe ?',
    ),
    SignIntuition(
      'Capricorne… j’ai l’impression que tu te mets une pression énorme en '
      'ce moment, et que tu oublies un peu de te reposer. C’est ça ?',
    ),
  ],
  'Verseau': [
    SignIntuition(
      'Verseau… je sens un petit décalage entre toi et ton entourage en ce '
      'moment, comme si on ne te comprenait pas tout à fait. Je me trompe ?',
    ),
    SignIntuition(
      'Verseau… je parie qu’une idée te tient à cœur ces temps-ci, et que tu '
      'te demandes si tu dois vraiment te lancer. C’est ça ?',
    ),
  ],
  'Poissons': [
    SignIntuition(
      'Poissons… je sens que tu absorbes beaucoup les émotions des autres en '
      'ce moment, et que ça te vide le soir. Je me trompe ?',
      masculine:
          'Poissons… je sens que tu absorbes beaucoup les émotions des autres '
          'en ce moment, et que tu finis la journée épuisé. Je me trompe ?',
      feminine:
          'Poissons… je sens que tu absorbes beaucoup les émotions des autres '
          'en ce moment, et que tu finis la journée épuisée. Je me trompe ?',
    ),
    SignIntuition(
      'Poissons… j’ai l’impression que ton intuition te dit quelque chose en '
      'ce moment, mais que tu n’oses pas encore l’écouter. C’est ça ?',
    ),
  ],
};

String zodiacSignFor(DateTime birthDate) {
  final md = birthDate.month * 100 + birthDate.day;
  var sign = _signRanges.last.$3;
  for (final (month, day, name) in _signRanges) {
    if (md >= month * 100 + day) {
      sign = name;
    } else {
      break;
    }
  }
  return sign;
}

/// Index stable (même résultat sur Android, iPhone et le web) : `hashCode`
/// des chaînes n'est pas garanti identique d'une plateforme à l'autre.
int stableVariantIndex(String? seed, int count) {
  if (count <= 1 || seed == null || seed.isEmpty) return 0;
  var h = 0;
  for (final c in seed.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return h % count;
}

/// Intuition du guide pour cette date de naissance. [seed] (identifiant du
/// compte) choisit la variante, toujours la même pour un compte.
String personalitySketch(DateTime birthDate, {String? seed, String? gender}) {
  final variants = kSignIntuitions[zodiacSignFor(birthDate)]!;
  return variants[stableVariantIndex(seed, variants.length)].forGender(gender);
}
