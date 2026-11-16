// Onboarding interactif (cahier final du 16/11/2026, validé par Nathanyel) :
// trois petites expériences avant l'entrée habituelle (« Qu'est-ce qui occupe
// tes pensées ? » -> guide -> 18 ans -> compte -> conversation) :
//   1. le prénom : Auryel devine le prénom d'une personne qui a marqué sa vie ;
//   2. le nombre : un nombre de 1 à 31 retrouvé en 5 grilles ;
//   3. la carte : l'arcane `kTarotMajorArcana[n % 22]`, retournée devant elle.
// Chaque écran a un « Passer » discret ; tout est calculé sur le téléphone,
// rien du jeu n'est envoyé (ni prénom, ni nombre). Mesure : `onboarding_step`.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../analytics/first_party_analytics.dart';
import '../../../data/accueil_jeux.dart';
import '../../../data/prenom_engine.dart';
import '../../../data/tarot_deck.dart';
import '../../../theme/auryel_theme.dart';
import '../../../widgets/gold_button.dart';
import '../../../widgets/premium_decor.dart';
import '../../../widgets/tarot_card_back.dart';
import '../entree_screens.dart';

/// Les jeux ne se jouent qu'une fois par téléphone.
class JeuxOnboardingMemo {
  static const String cle = 'onboarding_jeux_faits_v1';

  static Future<bool> faits() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getBool(cle) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> marquer() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(cle, true);
    } catch (_) {}
  }
}

/// Grilles du jeu du nombre : la grille b contient les nombres dont le bit b
/// est à 1 (16 nombres chacune).
List<int> grilleNombre(int bit) => [
  for (var n = 1; n <= 31; n++)
    if (n & (1 << bit) != 0) n,
];

/// Textes plus doux pour l'onboarding (demande du 16/11/2026) ; les autres
/// cartes gardent leur interprétation habituelle.
const Map<String, String> _textesDouxOnboarding = {
  'la_mort': 'Une page se tourne doucement pour toi. Ce qui t\'a pesé s\'éloigne, et un vrai renouveau arrive.',
  'le_pendu': 'Un temps de pause s\'ouvre pour toi. Ce qui semble attendre se prépare en silence, et la suite arrive au bon moment.',
  'le_diable': 'Un lien fort t\'attire en ce moment. En le regardant en face, tu reprends la main et tu avances plus libre.',
  'la_maison_dieu': 'Un déclic se prépare. Ce qui ne te ressemblait plus laisse la place à quelque chose de plus solide pour toi.',
};

String texteCarteOnboarding(TarotArcana carte) =>
    _textesDouxOnboarding[carte.key] ?? carte.interpretation;

/// Carte tirée au hasard parmi les 22 arcanes majeurs (demande du 16/11/2026,
/// remplace la règle `n % 22`).
TarotArcana tirerCarte(Random rnd) =>
    kTarotMajorArcana[rnd.nextInt(kTarotMajorArcana.length)];

enum _Phase {
  prenomIntro,
  sexe,
  age,
  question,
  reflexion,
  revelation,
  revelationFin,
  transition,
  nombreIntro,
  grille,
  nombreRevelation,
  carteIntro,
  carte,
  theme,
}

class JeuxOnboardingScreen extends StatefulWidget {
  const JeuxOnboardingScreen({super.key, this.suite, this.random});

  /// Écran affiché après les jeux (test : remplaçable).
  final WidgetBuilder? suite;
  final Random? random;

  @override
  State<JeuxOnboardingScreen> createState() => _JeuxOnboardingScreenState();
}

class _JeuxOnboardingScreenState extends State<JeuxOnboardingScreen> {
  _Phase _phase = _Phase.prenomIntro;
  late final Random _rnd = widget.random ?? Random();

  // Prénom
  PrenomEngine? _moteur;
  bool _chargement = false;
  int _question = -1;
  List<String> _proposes = const [];
  int _essai = 0; // 0 : 1er prénom proposé, 1 : 2e
  bool _trouve = false;
  String? _prenomTrouve; // prénom confirmé (« C'est bien ça ! »)
  bool? _femme;
  int? _tranche;
  bool _nombreTrouve = false;
  double _proche = 0; // barre « je me rapproche » (ne recule jamais)

  // Nombre
  int _grille = 0;
  int _nombre = 0;

  // Carte
  TarotArcana? _carte;

  void _mesure(String etape) {
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)
          ?.log('onboarding_step', properties: {'step': 'jeu_$etape'}),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _mesure('prenom_debut'),
    );
  }

  void _aller(_Phase p) => setState(() => _phase = p);

  // ---------------------------------------------------------------- prénom
  Future<void> _choisirSexe(bool femme) async {
    _femme = femme;
    setState(() => _chargement = true);
    try {
      final texte = await rootBundle.loadString(
        PrenomEngine.assetPour(femme: femme),
      );
      final brut = await compute(_decoder, texte);
      _moteur = PrenomEngine.fromRaw(brut);
    } catch (_) {
      _moteur = null;
    }
    if (!mounted) return;
    setState(() => _chargement = false);
    if (_moteur == null) {
      _aller(_Phase.transition);
    } else {
      _aller(_Phase.age);
    }
  }

  void _choisirAge(int index) {
    _tranche = index;
    final m = _moteur!;
    m.nouvellePartie(index < PrenomEngine.nbTranches ? index : -1);
    _questionSuivante();
  }

  void _questionSuivante() {
    final m = _moteur!;
    final q = m.doitSArreter ? -1 : m.meilleureQuestion();
    if (q < 0) {
      unawaited(_reflechir());
      return;
    }
    setState(() {
      _question = q;
      _proche = max(
        _proche,
        max(0.08, max(m.questionsPosees / 8, m.probabiliteMeilleur * 0.9)),
      );
      _phase = _Phase.question;
    });
  }

  void _repondre(int option) {
    _moteur!.repondre(_question, option);
    _questionSuivante();
  }

  Future<void> _reflechir() async {
    _proposes = _moteur!.meilleurs(2);
    _essai = 0;
    _aller(_Phase.reflexion);
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    if (!mounted) return;
    _aller(_Phase.revelation);
  }

  void _verdict(bool oui) {
    if (oui) {
      _trouve = true;
      _prenomTrouve = _proposes[_essai];
      _mesure('prenom_reussi');
      _aller(_Phase.revelationFin);
    } else if (_essai == 0 && _proposes.length > 1) {
      setState(() {
        _essai = 1;
        _phase = _Phase.reflexion;
      });
      Future<void>.delayed(const Duration(milliseconds: 1400), () {
        if (mounted) _aller(_Phase.revelation);
      });
    } else {
      _trouve = false;
      _mesure('prenom_rate');
      _aller(_Phase.revelationFin);
    }
  }

  // ---------------------------------------------------------------- nombre
  void _commencerNombre() {
    _mesure('nombre_debut');
    _nombreTrouve = false;
    setState(() {
      _grille = 0;
      _nombre = 0;
      _phase = _Phase.grille;
    });
  }

  void _repondreGrille(bool oui) {
    if (oui) _nombre += 1 << _grille;
    if (_grille < 4) {
      setState(() => _grille++);
      return;
    }
    if (_nombre == 0) {
      // Tout « non » : le nombre n'était pas entre 1 et 31.
      _aller(_Phase.nombreIntro);
      return;
    }
    _nombreTrouve = true;
    _mesure('nombre_fin');
    _aller(_Phase.nombreRevelation);
  }

  // ---------------------------------------------------------------- carte
  void _versCarte() {
    _carte = tirerCarte(_rnd);
    _aller(_Phase.carteIntro);
  }

  Future<void> _terminer([EntreeSujet? theme]) async {
    _mesure(theme == null ? 'fin' : 'theme_${theme.id}');
    // Réponses gardées pour le 1er message au guide (jamais envoyées seules).
    await AccueilJeuxStore.garder(
      AccueilJeux(
        sexe: _femme == null ? null : (_femme! ? 'femme' : 'homme'),
        tranche: _tranche,
        prenom: _prenomTrouve,
        prenomTrouve: _prenomTrouve != null,
        nombre: _nombreTrouve && _nombre > 0 ? _nombre : null,
        carte: _carte?.key,
        theme: theme?.id,
      ),
    );
    await JeuxOnboardingMemo.marquer();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (ctx, _, _) =>
            widget.suite?.call(ctx) ??
            EntreeQuestionScreen(
              theme: theme,
              questionInitiale: _prenomTrouve == null
                  ? null
                  : 'Que se passe-t-il avec $_prenomTrouve ?',
            ),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  /// « Passer » : on saute l'expérience en cours.
  void _passer() {
    switch (_phase) {
      case _Phase.prenomIntro:
      case _Phase.sexe:
      case _Phase.age:
      case _Phase.question:
      case _Phase.reflexion:
      case _Phase.revelation:
      case _Phase.revelationFin:
        _mesure('prenom_passe');
        _aller(_Phase.transition);
      case _Phase.transition:
      case _Phase.nombreIntro:
      case _Phase.grille:
      case _Phase.nombreRevelation:
        _mesure('nombre_passe');
        _versCarte();
      case _Phase.carteIntro:
      case _Phase.carte:
        _mesure('carte_passe');
        _aller(_Phase.theme);
      case _Phase.theme:
        unawaited(_terminer());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      body: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      key: const Key('jeux-passer'),
                      onPressed: _passer,
                      child: Text(
                        'Passer',
                        style: AuryelText.body(
                          fontSize: 14,
                          color: AuryelColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 380),
                      child: KeyedSubtree(
                        key: ValueKey(
                          '${_phase.name}-$_question-$_grille-$_essai',
                        ),
                        child: _contenu(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contenu() {
    switch (_phase) {
      case _Phase.prenomIntro:
        return _Ecran(
          surTitre: 'PREMIÈRE EXPÉRIENCE',
          titre: 'Et si Auryel pouvait deviner ce que tu gardes pour toi ?',
          texte: 'Pense à une personne qui a marqué ta vie. Garde son prénom secret.',
          bas: AuryelGoldButton(
            label: 'Je suis prêt(e)',
            onTap: () => _aller(_Phase.sexe),
          ),
        );
      case _Phase.sexe:
        return _Ecran(
          surTitre: 'LE PRÉNOM',
          titre: 'Cette personne est…',
          bas: _chargement
              ? const Center(
                  child: CircularProgressIndicator(color: AuryelColors.gold),
                )
              : Column(
                  children: [
                    _Choix(label: 'Un homme', onTap: () => _choisirSexe(false)),
                    const SizedBox(height: 12),
                    _Choix(label: 'Une femme', onTap: () => _choisirSexe(true)),
                  ],
                ),
        );
      case _Phase.age:
        return _Ecran(
          surTitre: 'LE PRÉNOM',
          titre: 'Quel âge a cette personne, à peu près ?',
          bas: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < PrenomEngine.tranchesAge.length; i++)
                _Pastille(
                  label: PrenomEngine.tranchesAge[i],
                  onTap: () => _choisirAge(i),
                ),
            ],
          ),
        );
      case _Phase.question:
        final q = _moteur!.questions[_question];
        final n = _moteur!.questionsPosees + 1;
        return _Ecran(
          surTitre: 'QUESTION $n',
          image: q.image,
          titre: q.question,
          progression: _Rapprochement(valeur: _proche),
          bas: q.options.length == 2
              ? Row(
                  children: [
                    Expanded(
                      child: _Choix(
                        label: q.options[0],
                        onTap: () => _repondre(0),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Choix(
                        label: q.options[1],
                        onTap: () => _repondre(1),
                      ),
                    ),
                  ],
                )
              : Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    for (var i = 0; i < q.options.length; i++)
                      _Pastille(label: q.options[i], onTap: () => _repondre(i)),
                  ],
                ),
        );
      case _Phase.reflexion:
        return const _Reflexion(texte: 'Je me concentre sur cette personne…');
      case _Phase.revelation:
        return _Ecran(
          surTitre: _essai == 0
              ? 'JE VOIS SON PRÉNOM'
              : 'ATTENDS… JE VOIS AUTRE CHOSE',
          centre: _PrenomRevele(prenom: _proposes[_essai]),
          bas: Column(
            children: [
              AuryelGoldButton(
                label: "C'est bien ça !",
                onTap: () => _verdict(true),
              ),
              const SizedBox(height: 10),
              _Choix(label: 'Pas cette fois', onTap: () => _verdict(false)),
            ],
          ),
        );
      case _Phase.revelationFin:
        return _Ecran(
          surTitre: _trouve ? 'JE L\'AI SENTI' : 'UN PRÉNOM BIEN GARDÉ',
          titre: _trouve
              ? 'Cette personne compte beaucoup pour toi.'
              : 'Ce prénom reste bien gardé.',
          texte: _trouve
              ? 'Je l\'ai ressenti dès tes premières réponses. Ce lien laisse une trace lumineuse.'
              : 'Mais je sens quand même ce que cette personne représente pour toi : un lien fort, qui compte encore.',
          bas: AuryelGoldButton(
            label: 'Continuer',
            onTap: () => _aller(_Phase.transition),
          ),
        );
      case _Phase.transition:
        return _Ecran(
          surTitre: 'DEUXIÈME EXPÉRIENCE',
          titre: 'Prêt(e) pour une deuxième expérience ?',
          texte: 'Cette fois, tu vas choisir un nombre que je ne connais pas.',
          bas: AuryelGoldButton(
            label: 'Continuer',
            onTap: () => _aller(_Phase.nombreIntro),
          ),
        );
      case _Phase.nombreIntro:
        return _Ecran(
          surTitre: 'LE NOMBRE',
          titre: 'Choisis un nombre entre 1 et 31.',
          texte: 'Garde-le pour toi. Je vais te montrer cinq grilles : dis-moi seulement s\'il y apparaît.',
          bas: AuryelGoldButton(label: "C'est fait", onTap: _commencerNombre),
        );
      case _Phase.grille:
        return _Ecran(
          surTitre: 'GRILLE ${_grille + 1} SUR 5',
          titre: 'Ton nombre est-il dans cette grille ?',
          progression: _Progression(fait: _grille + 1, total: 5),
          centre: _Grille(nombres: grilleNombre(_grille)),
          bas: Row(
            children: [
              Expanded(
                child: _Choix(
                  label: 'Non',
                  onTap: () => _repondreGrille(false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AuryelGoldButton(
                  label: 'Oui',
                  onTap: () => _repondreGrille(true),
                ),
              ),
            ],
          ),
        );
      case _Phase.nombreRevelation:
        return _Ecran(
          surTitre: 'TON NOMBRE EST',
          centre: Text(
            '$_nombre',
            key: const Key('jeux-nombre'),
            textAlign: TextAlign.center,
            style: _serif(fontSize: 120, color: AuryelColors.goldLight),
          ),
          bas: Column(
            children: [
              AuryelGoldButton(label: 'Exactement !', onTap: _versCarte),
              const SizedBox(height: 10),
              _Choix(
                label: 'Réessayer',
                onTap: () => _aller(_Phase.nombreIntro),
              ),
            ],
          ),
        );
      case _Phase.carteIntro:
        return _Ecran(
          surTitre: 'TROISIÈME EXPÉRIENCE',
          titre: 'Il reste une dernière chose à découvrir…',
          texte: 'Une carte s\'est glissée vers toi. Elle t\'attend.',
          centre: const SizedBox(height: 210, child: TarotCardBack()),
          bas: AuryelGoldButton(
            label: 'Révéler ma carte',
            onTap: () {
              _mesure('carte_revelee');
              _aller(_Phase.carte);
            },
          ),
        );
      case _Phase.carte:
        final carte = _carte ??= tirerCarte(_rnd);
        return _Ecran(
          surTitre: 'TA CARTE',
          centre: _CarteRetournee(carte: carte),
          texte:
              '${texteCarteOnboarding(carte)}\nGarde-la en tête : ton guide va t\'en dire plus.',
          bas: AuryelGoldButton(
            label: 'Continuer',
            onTap: () => _aller(_Phase.theme),
          ),
        );
      case _Phase.theme:
        return _Ecran(
          surTitre: 'TON GUIDE T’ATTEND',
          titre: 'Et si tu explorais ce qui te préoccupe vraiment ?',
          bas: Column(
            children: [
              for (final t in kEntreeThemes) ...[
                _Choix(
                  key: Key('jeux-theme-${t.id}'),
                  label: t.label,
                  onTap: () => unawaited(_terminer(t)),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        );
    }
  }
}

List<dynamic> _decoder(String texte) => jsonDecode(texte) as List<dynamic>;

// ------------------------------------------------------------------ widgets

class _Ecran extends StatelessWidget {
  const _Ecran({
    required this.surTitre,
    required this.bas,
    this.titre,
    this.texte,
    this.image,
    this.centre,
    this.progression,
  });

  final String surTitre;
  final String? titre;
  final String? texte;
  final String? image;
  final Widget? centre;
  final Widget? progression;
  final Widget bas;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (progression != null) ...[progression!, const SizedBox(height: 18)],
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    surTitre,
                    textAlign: TextAlign.center,
                    style: AuryelText.overline(color: AuryelColors.gold),
                  ),
                  if (image != null) ...[
                    const SizedBox(height: 18),
                    Text(
                      image!,
                      textAlign: TextAlign.center,
                      style: _serif(
                        fontSize: 21,
                        color: AuryelColors.goldLight,
                        height: 1.3,
                      ),
                    ),
                  ],
                  if (titre != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      titre!,
                      textAlign: TextAlign.center,
                      style: _serif(fontSize: 30, height: 1.15),
                    ),
                  ],
                  if (centre != null) ...[const SizedBox(height: 26), centre!],
                  if (texte != null) ...[
                    const SizedBox(height: 18),
                    Text(
                      texte!,
                      textAlign: TextAlign.center,
                      style: AuryelText.body(
                        fontSize: 16,
                        height: 1.5,
                        color: AuryelColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      bas,
    ],
  );
}

class _Choix extends StatelessWidget {
  const _Choix({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 54,
    width: double.infinity,
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: AuryelColors.hairlineGold),
        backgroundColor: AuryelColors.glassSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      child: Text(
        label,
        style: AuryelText.body(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AuryelColors.textCream,
        ),
      ),
    ),
  );
}

class _Pastille extends StatelessWidget {
  const _Pastille({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(22),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Text(
        label,
        style: AuryelText.body(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AuryelColors.textCream,
        ),
      ),
    ),
  );
}

/// Barre continue du prénom : elle avance selon ce que le moteur ressent,
/// sans annoncer un nombre de questions (souvent trouvé avant la 8e).
class _Rapprochement extends StatelessWidget {
  const _Rapprochement({required this.valeur});
  final double valeur;

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: 180,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: valeur.clamp(0, 1)),
          duration: const Duration(milliseconds: 600),
          builder: (_, v, _) => LinearProgressIndicator(
            key: const Key('jeux-rapprochement'),
            value: v,
            minHeight: 3,
            backgroundColor: AuryelColors.glassBorder,
            color: AuryelColors.gold,
          ),
        ),
      ),
    ),
  );
}

class _Progression extends StatelessWidget {
  const _Progression({required this.fait, required this.total});
  final int fait;
  final int total;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 1; i <= total; i++)
        Container(
          width: 22,
          height: 3,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: i <= fait ? AuryelColors.gold : AuryelColors.glassBorder,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ],
  );
}

class _Reflexion extends StatelessWidget {
  const _Reflexion({required this.texte});
  final String texte;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 46,
          height: 46,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AuryelColors.gold,
          ),
        ),
        const SizedBox(height: 26),
        Text(
          texte,
          textAlign: TextAlign.center,
          style: _serif(fontSize: 24, color: AuryelColors.goldLight),
        ),
      ],
    ),
  );
}

/// Prénom révélé lettre par lettre.
class _PrenomRevele extends StatefulWidget {
  const _PrenomRevele({required this.prenom});
  final String prenom;

  @override
  State<_PrenomRevele> createState() => _PrenomReveleState();
}

class _PrenomReveleState extends State<_PrenomRevele> {
  int _visibles = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 260), (t) {
      if (_visibles >= widget.prenom.length) {
        t.cancel();
        return;
      }
      setState(() => _visibles++);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
    widget.prenom.substring(0, _visibles),
    key: const Key('jeux-prenom'),
    textAlign: TextAlign.center,
    style: _serif(fontSize: 52, color: AuryelColors.goldLight),
  );
}

class _Grille extends StatelessWidget {
  const _Grille({required this.nombres});
  final List<int> nombres;

  @override
  Widget build(BuildContext context) => GridView.count(
    crossAxisCount: 4,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    childAspectRatio: 1.25,
    children: [
      for (final n in nombres)
        Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AuryelColors.glassSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AuryelColors.glassBorder),
          ),
          child: Text(
            '$n',
            style: _serif(fontSize: 24, color: AuryelColors.textCream),
          ),
        ),
    ],
  );
}

/// La carte apparaît de dos, puis se retourne.
class _CarteRetournee extends StatefulWidget {
  const _CarteRetournee({required this.carte});
  final TarotArcana carte;

  @override
  State<_CarteRetournee> createState() => _CarteRetourneeState();
}

class _CarteRetourneeState extends State<_CarteRetournee>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final a = _c.value * pi;
          final face = a > pi / 2;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateY(face ? a - pi : a),
            child: SizedBox(
              height: 250,
              child: face
                  ? Image.asset(widget.carte.assetPath, fit: BoxFit.contain)
                  : const TarotCardBack(),
            ),
          );
        },
      ),
      const SizedBox(height: 18),
      Text(
        widget.carte.name,
        key: const Key('jeux-carte-nom'),
        textAlign: TextAlign.center,
        style: _serif(fontSize: 28, color: AuryelColors.goldLight),
      ),
    ],
  );
}

/// Entrée du parcours : les jeux la première fois, puis directement
/// « Qu'est-ce qui occupe tes pensées ? » (jeux déjà faits ou passés).
class JeuxOuEntreeScreen extends StatelessWidget {
  const JeuxOuEntreeScreen({super.key});

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: JeuxOnboardingMemo.faits(),
    builder: (context, snap) {
      if (!snap.hasData) {
        return const Scaffold(
          backgroundColor: AuryelColors.backgroundDeep,
          body: NightSkyBackground(),
        );
      }
      return snap.data!
          ? const EntreeQuestionScreen()
          : const JeuxOnboardingScreen();
    },
  );
}

/// Police dorée avec des chiffres « droits » (1 et 11 lisibles, pas « I » / « II »).
TextStyle _serif({
  double fontSize = 36,
  Color color = AuryelColors.textCream,
  double? height,
}) => AuryelText.displaySerif(
  fontSize: fontSize,
  color: color,
  height: height,
).copyWith(fontFeatures: const [FontFeature.liningFigures()]);
