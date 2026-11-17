// Portrait de l'avis de recherche (parcours « Je cherche l'amour »,
// 17/11/2026) : 3 précisions, toutes en listes fermées. Le téléphone n'envoie
// que des clés ; le serveur construit lui-même la description de l'image,
// donc aucun texte libre (ni célébrité, ni vraie personne, ni image déplacée).
// Âge : pas de tranche 18-24, pour qu'aucun visage ne puisse paraître mineur.
// Les clés doivent rester identiques côté serveur (liste fermée).

import 'mentalisme_amour.dart';

class OptionPortrait {
  const OptionPortrait(this.id, this.label);
  final String id;
  final String label;
}

const String kPortraitQuestionSexe = 'Tu imagines plutôt…';
const String kPortraitQuestionAge = 'Quel âge imagines-tu ?';
const String kPortraitQuestionDetail = 'Un détail que tu aimerais retrouver ?';

const List<OptionPortrait> kPortraitSexes = [
  OptionPortrait('homme', 'Un homme'),
  OptionPortrait('femme', 'Une femme'),
  OptionPortrait('surprise', 'Laisse-moi la surprise'),
];

const List<OptionPortrait> kPortraitAges = [
  OptionPortrait('25_34', '25 à 34 ans'),
  OptionPortrait('35_44', '35 à 44 ans'),
  OptionPortrait('45_54', '45 à 54 ans'),
  OptionPortrait('55_plus', '55 ans et plus'),
];

const OptionPortrait kPortraitPeuImporte = OptionPortrait(
  'peu_importe',
  'Peu importe',
);

const Map<String, List<OptionPortrait>> kPortraitDetails = {
  'homme': [
    OptionPortrait('cheveux_bruns', 'Cheveux bruns'),
    OptionPortrait('cheveux_blonds', 'Cheveux blonds'),
    OptionPortrait('poivre_sel', 'Poivre et sel'),
    OptionPortrait('barbe', 'Une barbe de quelques jours'),
    OptionPortrait('yeux_clairs', 'Des yeux clairs'),
    OptionPortrait('lunettes', 'Des lunettes'),
  ],
  'femme': [
    OptionPortrait('cheveux_longs', 'Cheveux longs'),
    OptionPortrait('cheveux_boucles', 'Cheveux bouclés'),
    OptionPortrait('cheveux_roux', 'Cheveux roux'),
    OptionPortrait('cheveux_courts', 'Cheveux courts'),
    OptionPortrait('yeux_clairs', 'Des yeux clairs'),
    OptionPortrait('taches_rousseur', 'Des taches de rousseur'),
  ],
  'surprise': [
    OptionPortrait('cheveux_bruns', 'Cheveux bruns'),
    OptionPortrait('cheveux_clairs', 'Cheveux clairs'),
    OptionPortrait('yeux_clairs', 'Des yeux clairs'),
    OptionPortrait('lunettes', 'Des lunettes'),
  ],
};

List<OptionPortrait> detailsPour(String sexe) => [
  ...?kPortraitDetails[sexe],
  kPortraitPeuImporte,
];

String? labelDe(List<OptionPortrait> options, String? id) {
  for (final o in options) {
    if (o.id == id) return o.label;
  }
  return null;
}

/// Ce que la personne a décrit : envoyé au serveur (clés seulement).
class DemandePortrait {
  const DemandePortrait({
    required this.sexe,
    required this.age,
    required this.detail,
    this.choix,
  });

  final String sexe;
  final String age;
  final String detail;
  final ChoixAmour? choix;

  Map<String, Object> toJson() => {
    'sexe': sexe,
    'age': age,
    'detail': detail,
    if (choix != null) 'amour': choix!.cles,
  };

  /// Rappel affiché avant de lancer la génération.
  String get resume {
    final qui = switch (sexe) {
      'homme' => 'Un homme',
      'femme' => 'Une femme',
      _ => 'Une surprise',
    };
    final a = labelDe(kPortraitAges, age);
    final d = detail == kPortraitPeuImporte.id
        ? null
        : labelDe(detailsPour(sexe), detail)?.toLowerCase();
    return [qui, ?a, ?d].join(' · ');
  }
}

/// Contenu de l'affiche « Avis de recherche » (style fiche officielle,
/// demande de Nathanyel du 17/11/2026) : tableau de signalement, accord de
/// « RECHERCHÉ(E) » et numéro de dossier. Gardé sur le téléphone avec le
/// portrait pour repartager l'affiche plus tard.
class FicheAvis {
  const FicheAvis({
    required this.lignes,
    required this.recherche,
    required this.dossier,
    this.inconnu = "L'Inconnu(e)",
    this.ageCourt = '',
    this.pastilles = const [],
  });

  /// « L'Inconnue », « L'Inconnu » ou « L'Inconnu(e) » (affiche « profil »).
  final String inconnu;

  /// « 35-44 », « 55+ ».
  final String ageCourt;

  /// Passions de la fiche profil : les 3 réponses du mentalisme + le détail.
  final List<String> pastilles;

  /// (« ATTIRANCE », « Sourire lumineux »)…
  final List<(String, String)> lignes;

  /// RECHERCHÉ, RECHERCHÉE ou RECHERCHÉ(E).
  final String recherche;

  /// « 1711-482 ».
  final String dossier;

  static FicheAvis depuis(DemandePortrait d, {DateTime? le}) {
    final jour = le ?? DateTime.now();
    final r = d.choix?.reponses;
    final detail = d.detail == kPortraitPeuImporte.id
        ? null
        : labelDe(detailsPour(d.sexe), d.detail);
    final lignes = <(String, String)>[
      if (r != null) ...[
        ('ATTIRANCE', r[0].trait),
        ('RESSENTI', r[1].trait),
        ('RENCONTRE', r[2].trait),
      ],
      ('ÂGE ESTIMÉ', labelDe(kPortraitAges, d.age) ?? ''),
      ('SIGNE PARTICULIER', detail ?? 'Un charme certain'),
    ];
    final graine = [
      d.sexe,
      d.age,
      d.detail,
      ...?d.choix?.cles.values,
    ].join('|').codeUnits.fold<int>(7, (a, c) => (a * 31 + c) % 1000003);
    String deux(int n) => n.toString().padLeft(2, '0');
    return FicheAvis(
      lignes: lignes,
      recherche: switch (d.sexe) {
        'homme' => 'RECHERCHÉ',
        'femme' => 'RECHERCHÉE',
        _ => 'RECHERCHÉ(E)',
      },
      dossier: '${deux(jour.day)}${deux(jour.month)}-${100 + graine % 900}',
      inconnu: switch (d.sexe) {
        'homme' => "L'Inconnu",
        'femme' => "L'Inconnue",
        _ => "L'Inconnu(e)",
      },
      ageCourt: switch (d.age) {
        '25_34' => '25-34',
        '35_44' => '35-44',
        '45_54' => '45-54',
        _ => '55+',
      },
      pastilles: [
        if (r != null) ...[r[0].trait, r[1].trait, r[2].trait],
        ?detail,
      ],
    );
  }

  /// « Sourire lumineux. Complicité naturelle. Fou rire… » (3 premières lignes)
  String get resume => lignes.take(3).map((l) => '${l.$2}.').join(' ');

  Map<String, Object> toJson() => {
    'lignes': [
      for (final (a, b) in lignes) [a, b],
    ],
    'recherche': recherche,
    'dossier': dossier,
    'inconnu': inconnu,
    'age_court': ageCourt,
    'pastilles': pastilles,
  };

  static FicheAvis? depuisJson(Object? j) {
    if (j is! Map) return null;
    final brut = j['lignes'];
    if (brut is! List) return null;
    final lignes = <(String, String)>[
      for (final l in brut)
        if (l is List && l.length == 2 && l[0] is String && l[1] is String)
          (l[0] as String, l[1] as String),
    ];
    final recherche = j['recherche'];
    final dossier = j['dossier'];
    if (lignes.isEmpty || recherche is! String || dossier is! String) {
      return null;
    }
    final pastilles = j['pastilles'];
    return FicheAvis(
      lignes: lignes,
      recherche: recherche,
      dossier: dossier,
      inconnu: j['inconnu'] is String ? j['inconnu'] as String : "L'Inconnu(e)",
      ageCourt: j['age_court'] is String ? j['age_court'] as String : '',
      pastilles: pastilles is List
          ? [
              for (final x in pastilles)
                if (x is String) x,
            ]
          : const [],
    );
  }
}
