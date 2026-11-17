// Mentalisme amoureux (parcours « Je cherche l'amour », 17/11/2026) :
// 4 questions, une par écran, puis une révélation calculée sur le téléphone
// (aucun appel IA). Trois branches selon ce qui attire en premier : le regard,
// le sourire ou l'énergie. Chaque réponse porte :
//   - `fragment` : son morceau de la révélation (« un sourire lumineux ») ;
//   - `trait` : son libellé court pour l'avis de recherche (« Sourire lumineux »).
// Les clés (`id`) sont celles transmises au guide et au serveur : ne pas les
// renommer sans mettre à jour la liste fermée côté serveur.

class ReponseAmour {
  const ReponseAmour(this.id, this.label, this.fragment, this.trait);

  final String id;
  final String label;
  final String fragment;
  final String trait;
}

class QuestionAmour {
  const QuestionAmour(this.id, this.question, this.reponses);

  final String id;
  final String question;
  final List<ReponseAmour> reponses;

  ReponseAmour? reponse(String id) {
    for (final r in reponses) {
      if (r.id == id) return r;
    }
    return null;
  }
}

class BrancheAmour {
  const BrancheAmour(this.id, this.label, this.questions);

  /// regard, sourire ou energie.
  final String id;

  /// Réponse à la 1re question (« Son sourire »).
  final String label;

  /// Les 3 questions suivantes (Q2, Q3, Q4).
  final List<QuestionAmour> questions;
}

const String kMentalismeTitre =
    'Et si je pouvais deviner ce que ton cœur recherche ?';
const String kMentalismeQuestion1 = 'Qu’est-ce qui t’attire en premier ?';
const String kRencontre = 'Imagine votre première rencontre…';

const List<BrancheAmour> kBranchesAmour = [
  BrancheAmour('regard', 'Son regard', [
    QuestionAmour('regard_type', 'Quel regard te trouble le plus ?', [
      ReponseAmour(
        'regard_doux',
        'Un regard doux et profond',
        'un regard doux et profond',
        'Regard doux et profond',
      ),
      ReponseAmour(
        'regard_franc',
        'Un regard franc et assuré',
        'un regard franc et assuré',
        'Regard franc et assuré',
      ),
      ReponseAmour(
        'regard_mysterieux',
        'Un regard mystérieux, difficile à lire',
        'un regard mystérieux',
        'Regard mystérieux',
      ),
    ]),
    QuestionAmour(
      'regard_ressenti',
      'Quand ce regard se pose sur toi, qu’aimerais-tu ressentir ?',
      [
        ReponseAmour(
          'compris',
          'Que l’on me comprenne sans un mot',
          'une compréhension sans un mot',
          'Compréhension sans un mot',
        ),
        ReponseAmour(
          'frisson',
          'Un frisson immédiat',
          'un frisson immédiat',
          'Frisson immédiat',
        ),
        ReponseAmour(
          'confiance',
          'Une confiance tranquille',
          'une confiance tranquille',
          'Confiance tranquille',
        ),
      ],
    ),
    QuestionAmour('regard_rencontre', kRencontre, [
      ReponseAmour(
        'yeux',
        'Nos yeux se croisent et ne se quittent plus',
        'et ces yeux qui ne te quitteraient plus dès le premier instant',
        'Des yeux qui ne se quittent plus',
      ),
      ReponseAmour(
        'puis_sourire',
        'Un échange de regards, puis un sourire',
        'et ce sourire qui suivrait le tout premier échange',
        'Un sourire dès le premier échange',
      ),
      ReponseAmour(
        'nuit',
        'Une conversation qui dure toute la nuit',
        'et cette conversation qui pourrait durer toute la nuit',
        'Conversation jusqu’au bout de la nuit',
      ),
    ]),
  ]),
  BrancheAmour('sourire', 'Son sourire', [
    QuestionAmour('sourire_type', 'Quel sourire t’attire instinctivement ?', [
      ReponseAmour(
        'sourire_timide',
        'Un sourire timide et discret',
        'un sourire timide et discret',
        'Sourire timide et discret',
      ),
      ReponseAmour(
        'sourire_lumineux',
        'Un sourire lumineux et spontané',
        'un sourire lumineux',
        'Sourire lumineux',
      ),
      ReponseAmour(
        'sourire_malicieux',
        'Un sourire malicieux et charmeur',
        'un sourire malicieux et charmeur',
        'Sourire malicieux',
      ),
    ]),
    QuestionAmour(
      'sourire_ressenti',
      'Quand cette personne te sourit, qu’aimerais-tu ressentir ?',
      [
        ReponseAmour(
          'douceur',
          'Une douceur qui me rassure',
          'une douceur qui rassure',
          'Douceur rassurante',
        ),
        ReponseAmour(
          'attirance',
          'Une attirance immédiate',
          'une attirance immédiate',
          'Attirance immédiate',
        ),
        ReponseAmour(
          'complicite',
          'Une complicité naturelle',
          'une complicité naturelle',
          'Complicité naturelle',
        ),
      ],
    ),
    QuestionAmour('sourire_rencontre', kRencontre, [
      ReponseAmour(
        'hasard',
        'Nos regards se croisent par hasard',
        'et ce regard croisé par hasard qui pourrait tout changer',
        'Regards croisés par hasard',
      ),
      ReponseAmour(
        'rire',
        'On rit ensemble sans se connaître',
        'et ce rire qui pourrait tout déclencher dès la première rencontre',
        'Fou rire dès la première rencontre',
      ),
      ReponseAmour(
        'avant_tout',
        'Je remarque son sourire avant tout le reste',
        'et ce détail qui te ferait craquer avant même le premier mot',
        'Coup de cœur avant le premier mot',
      ),
    ]),
  ]),
  BrancheAmour('energie', 'Son énergie', [
    QuestionAmour('energie_type', 'Quelle énergie t’attire instinctivement ?', [
      ReponseAmour(
        'calme',
        'Une présence calme et posée',
        'une présence calme et posée',
        'Présence calme et posée',
      ),
      ReponseAmour(
        'solaire',
        'Une énergie solaire et entraînante',
        'une énergie solaire',
        'Énergie solaire',
      ),
      ReponseAmour(
        'passionne',
        'Un tempérament passionné',
        'un tempérament passionné',
        'Tempérament passionné',
      ),
    ]),
    QuestionAmour(
      'energie_ressenti',
      'À ses côtés, qu’aimerais-tu ressentir ?',
      [
        ReponseAmour(
          'serenite',
          'Une sérénité nouvelle',
          'une sérénité nouvelle',
          'Sérénité nouvelle',
        ),
        ReponseAmour(
          'tout_vivre',
          'L’envie de tout vivre',
          'l’envie de tout vivre',
          'Envie de tout vivre',
        ),
        ReponseAmour(
          'elan',
          'Un élan qui me dépasse',
          'un élan qui te dépasse',
          'Élan irrésistible',
        ),
      ],
    ),
    QuestionAmour('energie_rencontre', kRencontre, [
      ReponseAmour(
        'signe',
        'Un hasard qui ressemble à un signe',
        'et ce hasard qui ressemblerait à un signe',
        'Un hasard qui ressemble à un signe',
      ),
      ReponseAmour(
        'simple',
        'Une soirée où tout devient simple',
        'et cette soirée où tout deviendrait simple',
        'Une soirée où tout devient simple',
      ),
      ReponseAmour(
        'foudre',
        'Un coup de foudre que je n’attendais pas',
        'et ce coup de foudre que tu n’attendais pas',
        'Coup de foudre inattendu',
      ),
    ]),
  ]),
];

BrancheAmour? brancheAmour(String id) {
  for (final b in kBranchesAmour) {
    if (b.id == id) return b;
  }
  return null;
}

/// Réponses complètes du mentalisme : la branche et les 3 réponses suivantes.
class ChoixAmour {
  const ChoixAmour(this.branche, this.reponses);

  final BrancheAmour branche;
  final List<ReponseAmour> reponses;

  /// « Un sourire lumineux, une complicité naturelle, et ce rire qui pourrait
  /// tout déclencher dès la première rencontre. » (3 réponses), ou « Un
  /// sourire lumineux. » (1 réponse, parcours raccourci du 17/11/2026).
  String get revelation {
    final premier = reponses[0].fragment;
    final tete = '${premier[0].toUpperCase()}${premier.substring(1)}';
    if (reponses.length < 3) {
      return '${[tete, for (final r in reponses.skip(1)) r.fragment].join(', ')}.';
    }
    return '$tete, ${reponses[1].fragment}, ${reponses[2].fragment}.';
  }

  /// « Sourire lumineux. Complicité naturelle. Fou rire dès la première
  /// rencontre. » (signalement de l'avis de recherche)
  String get signalement => reponses.map((r) => '${r.trait}.').join(' ');

  /// Clés transmises au serveur : {attirance, q2[, q3, q4]}.
  Map<String, String> get cles => {
    'attirance': branche.id,
    for (var i = 0; i < reponses.length && i < 3; i++)
      'q${i + 2}': reponses[i].id,
  };
}

/// Toutes les combinaisons possibles (tests : 3 branches × 27).
Iterable<ChoixAmour> toutesLesCombinaisons() sync* {
  for (final b in kBranchesAmour) {
    for (final a in b.questions[0].reponses) {
      for (final c in b.questions[1].reponses) {
        for (final d in b.questions[2].reponses) {
          yield ChoixAmour(b, [a, c, d]);
        }
      }
    }
  }
}
