/// Esquisse de personnalité affichée par le guide dans son message d'accueil,
/// à partir de la date de naissance (signe solaire). Lecture symbolique,
/// toujours suivie de « Est-ce que ça te correspond ? ».
///
/// ⚠️ Table DUPLIQUÉE côté serveur (`_ESQUISSES_SIGNE` dans auryel_bot.py) pour
/// que le guide sache ce qu'il a dit : toute modification doit être faite des
/// deux côtés (mêmes signes, mêmes plages, mêmes trois traits).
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

/// Trois traits par signe, au masculin générique (« quelqu'un de … »).
const kSignTraits = <String, List<String>>{
  'Bélier': ['direct', 'courageux', 'plein d’élan'],
  'Taureau': ['fidèle', 'patient', 'attaché à ce qui est vrai'],
  'Gémeaux': ['curieux', 'vif', 'attentif aux autres'],
  'Cancer': ['sensible', 'protecteur', 'très attentionné'],
  'Lion': ['chaleureux', 'généreux', 'loyal'],
  'Vierge': ['attentionné', 'précis', 'toujours là pour les autres'],
  'Balance': ['doux', 'juste', 'à l’écoute'],
  'Scorpion': ['intense', 'fidèle', 'plus sensible qu’il n’y paraît'],
  'Sagittaire': ['optimiste', 'sincère', 'épris de liberté'],
  'Capricorne': ['solide', 'responsable', 'plus tendre qu’on ne le croit'],
  'Verseau': ['indépendant', 'original', 'profondément humain'],
  'Poissons': ['intuitif', 'gentil', 'très empathique'],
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

/// « de » devient « d’ » devant une voyelle ou un h muet.
String _de(String word) => RegExp(r'^[aeiouyhâàéèêîïôûAEIOUYH]').hasMatch(word)
    ? 'd’$word'
    : 'de $word';

/// « J'ai déjà quelques intuitions sur toi. Je te vois comme quelqu'un de
/// fidèle, patient et attaché à ce qui est vrai. »
String personalitySketch(DateTime birthDate) {
  final traits = kSignTraits[zodiacSignFor(birthDate)]!;
  return 'J’ai déjà quelques intuitions sur toi. Je te vois comme quelqu’un '
      '${_de(traits[0])}, ${traits[1]} et ${traits[2]}.';
}
