import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Jeu du prénom de l'onboarding (cahier du 16/11/2026) : la personne pense
/// à quelqu'un qui a marqué sa vie ; Auryel devine son prénom en quelques
/// questions.
///
/// Portage fidèle du moteur de la démo (`audit/prenom-2026-11-16/demo`,
/// version « questions à plus de choix, arrêt entre 4 et 8 ») :
///  * données INSEE 2025 : prénom + 7 poids par tranche d'âge ;
///  * chaque question est choisie pour son entropie maximale ;
///  * tolérance d'une erreur de réponse (EPS = 0,04) ;
///  * arrêt : (n >= 4 et p >= 0,93) ou (n >= 6 et p >= 0,6) ou n >= 8.
/// Tout est calculé sur le téléphone : rien ne part sur le réseau.
class PrenomEngine {
  PrenomEngine._(this._names, this._keys, this._letters, this._prior);

  /// [raw] : liste de `[prénom, w0, …, w6]` (format des assets).
  factory PrenomEngine.fromRaw(List<dynamic> raw) {
    final n = raw.length;
    final names = List<String>.filled(n, '');
    final keys = List<String>.filled(n, '');
    final letters = List<String>.filled(n, '');
    final prior = List.generate(nbTranches, (_) => Float64List(n));
    for (var i = 0; i < n; i++) {
      final r = raw[i] as List<dynamic>;
      names[i] = r[0] as String;
      keys[i] = normaliser(names[i]);
      letters[i] = keys[i].replaceAll(RegExp(r'[^A-Z]'), '');
      for (var b = 0; b < nbTranches; b++) {
        prior[b][i] = (r[1 + b] as num).toDouble();
      }
    }
    return PrenomEngine._(names, keys, letters, prior);
  }

  factory PrenomEngine.fromJson(String json) =>
      PrenomEngine.fromRaw(jsonDecode(json) as List<dynamic>);

  /// Fichiers d'assets (hommes / femmes).
  static String assetPour({required bool femme}) => femme
      ? 'assets/prenoms/prenoms_femmes.json'
      : 'assets/prenoms/prenoms_hommes.json';

  static const int nbTranches = 7;

  /// Tranches d'âge proposées (la dernière : « Je ne sais pas »).
  static const List<String> tranchesAge = [
    'Moins de 25 ans',
    '25 à 29 ans',
    '30 à 34 ans',
    '35 à 39 ans',
    '40 à 44 ans',
    '45 à 49 ans',
    '50 ans ou plus',
    'Je ne sais pas',
  ];

  static const double eps = 0.04;

  final List<String> _names;
  final List<String> _keys;
  final List<String> _letters;
  final List<Float64List> _prior;

  late final List<PrenomQuestion> questions = _construireQuestions();
  late final List<Uint8List> _reponses = [
    for (final q in questions)
      Uint8List.fromList([
        for (var i = 0; i < _names.length; i++)
          q.repondre(_letters[i], _keys[i]),
      ]),
  ];

  Float64List _w = Float64List(0);
  Uint8List _posees = Uint8List(0);
  final List<_Etat> _historique = [];

  int get nombrePrenoms => _names.length;
  int get questionsPosees => _historique.length;

  static String normaliser(String s) {
    const accents = {
      'À': 'A',
      'Á': 'A',
      'Â': 'A',
      'Ã': 'A',
      'Ä': 'A',
      'Å': 'A',
      'Ç': 'C',
      'È': 'E',
      'É': 'E',
      'Ê': 'E',
      'Ë': 'E',
      'Ì': 'I',
      'Í': 'I',
      'Î': 'I',
      'Ï': 'I',
      'Ñ': 'N',
      'Ò': 'O',
      'Ó': 'O',
      'Ô': 'O',
      'Õ': 'O',
      'Ö': 'O',
      'Ù': 'U',
      'Ú': 'U',
      'Û': 'U',
      'Ü': 'U',
      'Ý': 'Y',
      'Ÿ': 'Y',
      'Œ': 'OE',
      'Æ': 'AE',
    };
    final up = s.toUpperCase().trim();
    final b = StringBuffer();
    for (final c in up.split('')) {
      b.write(accents[c] ?? c);
    }
    return b.toString();
  }

  /// Nouvelle partie. [tranche] : 0 à 6, ou -1 (« Je ne sais pas »).
  void nouvellePartie(int tranche) => nouvellePartieTranches(
    tranche >= 0 && tranche < nbTranches ? [tranche] : const [],
  );

  /// Âge en tranches larges (écran sexe + âge du 16/11/2026) : plusieurs
  /// tranches du fichier INSEE à la fois ; liste vide = « Je ne sais pas ».
  static const List<(String, List<int>)> agesLarges = [
    ('Moins de 25 ans', [0]),
    ('25 à 34 ans', [1, 2]),
    ('35 à 49 ans', [3, 4, 5]),
    ('50 ans ou plus', [6]),
    ('Je ne sais pas', []),
  ];

  void nouvellePartieTranches(List<int> tranches) {
    final n = _names.length;
    final out = Float64List(n);
    final valides = [
      for (final t in tranches)
        if (t >= 0 && t < nbTranches) t,
    ];
    final liste = valides.isNotEmpty
        ? valides
        : List.generate(nbTranches, (b) => b);
    for (final b in liste) {
      var s = 0.0;
      for (var i = 0; i < n; i++) {
        s += _prior[b][i];
      }
      if (s <= 0) continue;
      for (var i = 0; i < n; i++) {
        out[i] += _prior[b][i] / s;
      }
    }
    var t = 0.0;
    for (var i = 0; i < n; i++) {
      t += out[i];
    }
    for (var i = 0; i < n; i++) {
      out[i] = t > 0 ? out[i] / t : 1 / n;
    }
    _w = out;
    _posees = Uint8List(questions.length);
    _historique.clear();
  }

  /// Index de la question la plus utile, ou -1 s'il n'y en a plus.
  int meilleureQuestion() {
    var best = -1;
    var bestH = -1.0;
    final dist = Float64List(9);
    for (var q = 0; q < questions.length; q++) {
      if (_posees[q] == 1) continue;
      final a = _reponses[q];
      final k = questions[q].options.length;
      dist.fillRange(0, 9, 0);
      for (var i = 0; i < _w.length; i++) {
        dist[a[i]] += _w[i];
      }
      var h = 0.0;
      for (var j = 0; j < k; j++) {
        final p = dist[j];
        if (p > 0) h -= p * math.log(p);
      }
      if (h > bestH + 1e-12) {
        bestH = h;
        best = q;
      }
    }
    return best;
  }

  void repondre(int question, int option) {
    _historique.add(_Etat(question, Float64List.fromList(_w)));
    final arr = _reponses[question];
    final k = questions[question].options.length;
    final oui = 1 - eps;
    final non = eps / (k - 1);
    var s = 0.0;
    for (var i = 0; i < _w.length; i++) {
      _w[i] *= arr[i] == option ? oui : non;
      s += _w[i];
    }
    if (s > 0) {
      for (var i = 0; i < _w.length; i++) {
        _w[i] /= s;
      }
    }
    _posees[question] = 1;
  }

  /// Revient sur la dernière réponse (bouton « retour »).
  bool annulerDerniere() {
    if (_historique.isEmpty) return false;
    final e = _historique.removeLast();
    _w = e.poids;
    _posees[e.question] = 0;
    return true;
  }

  /// Les [k] prénoms les plus probables, du plus au moins probable.
  List<String> meilleurs(int k) => [for (final i in _top(k)) _names[i]];

  double get probabiliteMeilleur => _w.isEmpty ? 0 : _w[_top(1).first];

  bool get doitSArreter {
    final n = _historique.length;
    final p = probabiliteMeilleur;
    return (n >= 4 && p >= 0.93) || (n >= 6 && p >= 0.6) || n >= 8;
  }

  List<int> _top(int k) {
    final idx = <int>[];
    for (var i = 0; i < _w.length; i++) {
      if (idx.length < k || _w[i] > _w[idx.last]) {
        if (idx.length < k) {
          idx.add(i);
        } else {
          idx[k - 1] = i;
        }
        var j = idx.length - 1;
        while (j > 0 && _w[idx[j]] > _w[idx[j - 1]]) {
          final t = idx[j];
          idx[j] = idx[j - 1];
          idx[j - 1] = t;
          j--;
        }
      }
    }
    return idx;
  }

  /// Tire un prénom selon sa fréquence réelle dans la tranche (essais).
  String tirerPrenom(int tranche, math.Random rnd) {
    nouvellePartie(tranche);
    var r = rnd.nextDouble();
    for (var i = 0; i < _w.length; i++) {
      r -= _w[i];
      if (r <= 0) return _names[i];
    }
    return _names.last;
  }

  /// Joue une partie avec des réponses justes (tests).
  ({String premier, String second, int questions}) simuler(
    String prenom,
    int tranche,
  ) {
    final key = normaliser(prenom);
    final lettres = key.replaceAll(RegExp(r'[^A-Z]'), '');
    nouvellePartie(tranche);
    while (!doitSArreter) {
      final q = meilleureQuestion();
      if (q < 0) break;
      repondre(q, questions[q].repondre(lettres, key));
    }
    final t = meilleurs(2);
    return (
      premier: t[0],
      second: t.length > 1 ? t[1] : t[0],
      questions: questionsPosees + 1,
    );
  }

  static List<PrenomQuestion> _construireQuestions() {
    const oui = ['Oui', 'Non'];
    const images = {
      'A': 'un toit ouvert',
      'B': 'deux ventres ronds',
      'C': 'un croissant de lune',
      'D': 'un arc tendu',
      'E': 'trois branches',
      'F': 'un petit drapeau',
      'G': 'une spirale qui se referme',
      'H': 'un souffle, presque silencieux',
      'I': 'un trait de lumière',
      'J': 'un hameçon doré',
      'K': "deux chemins qui s'écartent",
      'L': 'un angle doux',
      'M': 'deux montagnes',
      'N': 'un éclair qui hésite',
      'O': 'un cercle parfait',
      'P': "une boucle en haut d'un trait",
      'Q': 'un cercle qui laisse traîner sa queue',
      'R': 'une lettre qui roule',
      'S': 'un serpent qui ondule',
      'T': 'une croix',
      'U': 'une coupe tournée vers le ciel',
      'V': 'une pointe tournée vers la terre',
      'W': 'deux pointes jumelles',
      'X': 'deux chemins qui se croisent',
      'Y': 'une branche qui se divise',
      'Z': 'un zigzag',
    };
    final q = <PrenomQuestion>[];
    for (final c in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')) {
      q
        ..add(
          PrenomQuestion(
            image: 'Je vois ${images[c]}…',
            question: 'Y a-t-il un $c dans son prénom ?',
            options: oui,
            repondre: (l, k) => l.contains(c) ? 0 : 1,
          ),
        )
        ..add(
          PrenomQuestion(
            image: 'Tout commence par ${images[c]}…',
            question: 'Son prénom commence-t-il par un $c ?',
            options: oui,
            repondre: (l, k) => l.isNotEmpty && l[0] == c ? 0 : 1,
          ),
        )
        ..add(
          PrenomQuestion(
            image: "Et tout s'achève sur ${images[c]}…",
            question: 'Son prénom se termine-t-il par un $c ?',
            options: oui,
            repondre: (l, k) => l.isNotEmpty && l[l.length - 1] == c ? 0 : 1,
          ),
        );
    }
    for (var n = 3; n <= 9; n++) {
      q.add(
        PrenomQuestion(
          image: 'Je compte les lettres, une à une…',
          question: 'Son prénom a-t-il plus de $n lettres ?',
          options: oui,
          repondre: (l, k) => l.length > n ? 0 : 1,
        ),
      );
    }
    q
      ..add(
        PrenomQuestion(
          image: 'Je vois un trait qui relie deux prénoms…',
          question: "Est-ce un prénom composé, avec un trait d'union ?",
          options: oui,
          repondre: (l, k) => k.contains('-') || k.contains(' ') ? 0 : 1,
        ),
      )
      ..add(
        PrenomQuestion(
          image: 'Deux lettres jumelles, côte à côte…',
          question: 'Y a-t-il une lettre doublée, comme le « nn » de Yann ?',
          options: oui,
          repondre: (l, k) => RegExp(r'(.)\1').hasMatch(l) ? 0 : 1,
        ),
      )
      ..add(
        PrenomQuestion(
          image: "Son prénom s'ouvre en douceur…",
          question: 'Commence-t-il par une voyelle ?',
          options: oui,
          repondre: (l, k) => l.isNotEmpty && 'AEIOUY'.contains(l[0]) ? 0 : 1,
        ),
      )
      ..add(
        PrenomQuestion(
          image: 'Je compte les lettres, une à une…',
          question: 'Combien de lettres a son prénom ?',
          options: const ['3 ou 4', '5', '6', '7', '8', '9 ou plus'],
          repondre: (l, k) => l.length <= 4 ? 0 : math.min(l.length - 4, 5),
        ),
      )
      ..add(
        PrenomQuestion(
          image: 'Je vois sa première lettre se dessiner…',
          question: 'Par quelle lettre commence son prénom ?',
          options: const [
            'A ou B',
            'C ou D',
            'E, F ou G',
            'H, I, J ou K',
            'L',
            'M',
            'N à R',
            'S à Z',
          ],
          repondre: (l, k) {
            if (l.isEmpty) return 7;
            final c = l[0];
            if (c.compareTo('B') <= 0) return 0;
            if (c.compareTo('D') <= 0) return 1;
            if (c.compareTo('G') <= 0) return 2;
            if (c.compareTo('K') <= 0) return 3;
            if (c == 'L') return 4;
            if (c == 'M') return 5;
            if (c.compareTo('R') <= 0) return 6;
            return 7;
          },
        ),
      )
      ..add(
        PrenomQuestion(
          image: 'Je sens la fin de son prénom…',
          question: 'Par quelle lettre se termine son prénom ?',
          options: const [
            'E',
            'A, I, O, U ou Y',
            'N',
            'S',
            'T ou D',
            'Une autre',
          ],
          repondre: (l, k) {
            if (l.isEmpty) return 5;
            final c = l[l.length - 1];
            if (c == 'E') return 0;
            if ('AIOUY'.contains(c)) return 1;
            if (c == 'N') return 2;
            if (c == 'S') return 3;
            if (c == 'T' || c == 'D') return 4;
            return 5;
          },
        ),
      );
    return q;
  }
}

class PrenomQuestion {
  const PrenomQuestion({
    required this.image,
    required this.question,
    required this.options,
    required this.repondre,
  });

  /// Phrase d'Auryel, mystérieuse (« Je vois un croissant de lune… »).
  final String image;
  final String question;
  final List<String> options;

  /// Index de la bonne option pour un prénom (lettres, clé normalisée).
  final int Function(String lettres, String cle) repondre;
}

class _Etat {
  _Etat(this.question, this.poids);
  final int question;
  final Float64List poids;
}
