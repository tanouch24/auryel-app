/// Chiffre mystère (18/11/2026, Nathanyel) : gratuit, sans IA. Le chiffre
/// (1 à 31) se réduit à un nombre de 1 à 9 (somme des chiffres), lu avec la
/// symbolique des nombres (mêmes repères que les pages « chemin de vie » du
/// site). Jamais une certitude, jamais une prédiction.
class SensDuChiffre {
  const SensDuChiffre(this.theme, this.message, this.conseil);

  /// « l'initiative », « le lien »…
  final String theme;
  final String message;
  final String conseil;
}

const Map<int, SensDuChiffre> kSensDesChiffres = {
  1: SensDuChiffre(
    'l’initiative',
    'Le 1 est le nombre des commencements. Il parle d’un élan neuf, d’une '
        'décision que tu as envie de prendre pour toi, sans attendre la '
        'permission de personne.',
    'Fais aujourd’hui le premier pas que tu repousses, même petit : c’est '
        'lui qui mettra le reste en mouvement.',
  ),
  2: SensDuChiffre(
    'le lien',
    'Le 2 est le nombre de la relation. Il met l’accent sur une personne, '
        'un échange, une écoute dont tu as besoin, ou que quelqu’un attend de '
        'toi.',
    'Prends des nouvelles de quelqu’un qui compte : un simple message peut '
        'apaiser bien des silences.',
  ),
  3: SensDuChiffre(
    'l’expression',
    'Le 3 est le nombre de l’expression et de la joie. Il invite à dire ce '
        'que tu ressens, à créer, à partager une idée qui te tient à cœur.',
    'Ose dire ce que tu gardes pour toi depuis quelques jours : les mots '
        'justes ouvrent des portes.',
  ),
  4: SensDuChiffre(
    'la construction',
    'Le 4 est le nombre des fondations. Il parle de patience, de méthode et '
        'de ce que tu bâtis pierre après pierre, même quand ça paraît lent.',
    'Avance une chose concrète aujourd’hui, une seule : la régularité te '
        'mènera plus loin que l’élan.',
  ),
  5: SensDuChiffre(
    'la liberté',
    'Le 5 est le nombre du mouvement. Il annonce un besoin de changement, '
        'de nouveauté, d’air frais dans une situation qui tourne en rond.',
    'Change une habitude, même minuscule : un nouveau trajet, une rencontre, '
        'une envie que tu t’autorises enfin.',
  ),
  6: SensDuChiffre(
    'le cœur et le foyer',
    'Le 6 est le nombre de l’harmonie et du soin. Il parle d’amour, de '
        'famille, de la place que tu donnes aux autres… et à toi-même.',
    'Prends soin de toi autant que des autres aujourd’hui : l’équilibre '
        'commence par là.',
  ),
  7: SensDuChiffre(
    'la vie intérieure',
    'Le 7 est le nombre de la réflexion. Il invite au recul, à l’intuition, '
        'à chercher le sens de ce que tu vis plutôt que de foncer.',
    'Accorde-toi un moment de calme pour écouter ce que tu ressens '
        'vraiment : la réponse est déjà en toi.',
  ),
  8: SensDuChiffre(
    'la réalisation',
    'Le 8 est le nombre des résultats concrets. Il parle d’ambition, '
        'd’argent, de projets qui peuvent enfin prendre forme.',
    'Fixe-toi un objectif clair pour la semaine et tiens-le : c’est le bon '
        'moment pour passer de l’idée aux actes.',
  ),
  9: SensDuChiffre(
    'l’ouverture',
    'Le 9 est le nombre des fins de cycle. Il parle de lâcher-prise, de '
        'générosité, d’une page qui se tourne pour laisser venir la suivante.',
    'Laisse partir ce qui te pèse : c’est en faisant de la place que le '
        'nouveau peut arriver.',
  ),
};

/// 1 à 31 -> 1 à 9 (somme des chiffres répétée).
int reduireChiffre(int n) {
  var v = n;
  while (v > 9) {
    v = v.toString().split('').map(int.parse).reduce((a, b) => a + b);
  }
  return v;
}
