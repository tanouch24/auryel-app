// Cartes de réflexion (iPhone, 19/11/2026, plan ChatGPT validé par
// Nathanyel, règle Apple 4.3(b)) : sur iPhone, une carte n'annonce jamais
// rien. Elle propose un thème et une question, selon sa place dans le
// tirage : ta situation, ce que tu ressens, ce que tu peux faire.

/// Thème neutre de chaque arcane majeur (jamais de prédiction).
const Map<String, String> kThemesReflexion = {
  'le_fou': 'l’élan d’un nouveau départ',
  'le_bateleur': 'tes ressources et ta capacité à agir',
  'la_papesse': 'ton intuition et ce que tu sais déjà au fond de toi',
  'l_imperatrice': 'la créativité et l’envie de faire grandir les choses',
  'l_empereur': 'le cadre et la stabilité qui te portent',
  'le_pape': 'tes valeurs et les conseils qui t’inspirent',
  'l_amoureux': 'les choix du cœur',
  'le_chariot': 'la volonté et l’envie d’avancer',
  'la_justice': 'l’équilibre et la clarté',
  'l_ermite': 'le recul et le temps pour toi',
  'la_roue_de_fortune': 'le changement et les cycles de ta vie',
  'la_force': 'le courage tranquille',
  'le_pendu': 'la patience et un autre point de vue',
  'la_mort': 'ce qui se termine pour laisser place au neuf',
  'temperance': 'l’harmonie et la douceur',
  'le_diable': 'ce qui te retient ou t’attache',
  'la_maison_dieu': 'les remises en question',
  'l_etoile': 'l’espoir et la confiance',
  'la_lune': 'le doute et ce qui n’est pas encore clair',
  'le_soleil': 'la joie et ce qui va bien',
  'le_jugement': 'le renouveau et le regard sur ton parcours',
  'le_monde': 'l’accomplissement et ce que tu as construit',
};

/// Places du tirage de trois cartes, sur iPhone.
const List<String> kPlacesReflexion = [
  'TA SITUATION',
  'CE QUE TU RESSENS',
  'CE QUE TU PEUX FAIRE',
];

const List<String> _questions = [
  'Où retrouves-tu cela dans ta situation aujourd’hui ?',
  'Qu’est-ce que cela réveille en toi ?',
  'Quel petit pas pourrais-tu faire dans ce sens cette semaine ?',
];

String _majuscule(String t) =>
    t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

/// « L’espoir et la confiance. Où retrouves-tu cela… ? »
String questionReflexion(String cle, int place) {
  final theme = kThemesReflexion[cle.trim()];
  final question = _questions[place.clamp(0, _questions.length - 1)];
  if (theme == null) {
    return 'Prends un instant : qu’est-ce que cette carte t’évoque '
        'aujourd’hui ?';
  }
  return '${_majuscule(theme)}. $question';
}

/// Carte seule (carte du jour, accueil) : thème + question ouverte.
String reflexionCarteSeule(String cle) {
  final theme = kThemesReflexion[cle.trim()];
  if (theme == null) {
    return 'Prends un instant : qu’est-ce que cette carte t’évoque '
        'aujourd’hui ?';
  }
  return '${_majuscule(theme)}. Qu’est-ce que cette carte t’évoque '
      'aujourd’hui ?';
}

/// Lecture d'ensemble sans texte du coach, sur iPhone.
const String kEnsembleReflexion =
    'Trois cartes, trois questions : ta situation, ce que tu ressens, ce que '
    'tu peux faire. Prends le temps d’y répondre pour toi, puis parles-en '
    'avec ton guide si tu le souhaites. Les cartes ne prédisent rien : elles '
    'servent à réfléchir.';
