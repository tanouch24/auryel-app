// Arrivée « Qu'est-ce qui t'amène aujourd'hui ? » et parcours « Je cherche
// l'amour » (demande de Nathanyel du 17/11/2026, plan
// audit/avis-de-recherche-2026-11-17/PLAN.md).
//
//   - « Une personne me manque » -> jeu du prénom -> carte -> guide (personne)
//   - « Je suis en couple »      -> jeu du prénom -> carte -> guide (amour)
//   - « Je cherche l'amour »     -> mentalisme -> [portrait] -> nombre -> carte
//                                   -> guide (amour)
//   - « Mon avenir »             -> carte -> guide (avenir)
//
// Le mentalisme est calculé sur le téléphone (lib/data/mentalisme_amour.dart),
// sans appel IA. Le portrait et l'avis de recherche arrivent au chantier 2 :
// tant que [kPortraitActif] est faux, la révélation mène au nombre.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../analytics/first_party_analytics.dart';
import '../../../data/accueil_jeux.dart';
import '../../../data/cartes_amour.dart';
import '../../../data/mentalisme_amour.dart';
import '../../../data/tarot_deck.dart';
import '../../../theme/auryel_theme.dart';
import '../../../widgets/gold_button.dart';
import '../../../widgets/premium_decor.dart';
import '../../../widgets/tarot_card_back.dart';
import '../entree_screens.dart';
import 'jeux_onboarding_screen.dart';
import 'jeux_widgets.dart';

/// Nouvelle branche « Je cherche l'amour » (coupable en une ligne).
const bool kParcoursAmour = true;

/// Portrait + avis de recherche (chantier 2, pas encore branché).
const bool kPortraitActif = false;

EntreeSujet _theme(String id) => kEntreeThemes.firstWhere((t) => t.id == id);

/// Les 4 raisons de venir, dans l'ordre de l'écran.
const List<(String, String)> kRaisonsArrivee = [
  ('manque', 'Une personne me manque'),
  ('couple', 'Je suis en couple'),
  ('amour', 'Je cherche l’amour'),
  ('avenir', 'Je m’interroge sur mon avenir'),
];

void _mesurer(BuildContext context, String etape) {
  unawaited(
    FirstPartyAnalyticsScope.maybeReadOf(context)
        ?.log('onboarding_step', properties: {'step': 'jeu_$etape'}),
  );
}

PageRouteBuilder<void> _fondu(WidgetBuilder builder) => PageRouteBuilder<void>(
  pageBuilder: (ctx, _, _) => builder(ctx),
  transitionsBuilder: (_, a, _, child) =>
      FadeTransition(opacity: a, child: child),
);

/// Cadre commun : ciel étoilé, « Passer » discret en haut à droite.
class _Cadre extends StatelessWidget {
  const _Cadre({required this.child, this.onPasser, this.cleContenu});

  final Widget child;
  final VoidCallback? onPasser;
  final Object? cleContenu;

  @override
  Widget build(BuildContext context) => Scaffold(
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
                SizedBox(
                  height: 48,
                  child: onPasser == null
                      ? null
                      : Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            key: const Key('jeux-passer'),
                            onPressed: onPasser,
                            child: Text(
                              'Passer',
                              style: AuryelText.body(
                                fontSize: 14,
                                color: AuryelColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 380),
                    child: KeyedSubtree(
                      key: ValueKey(cleContenu),
                      child: child,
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

// ------------------------------------------------------------------ arrivée

class AmeneScreen extends StatelessWidget {
  const AmeneScreen({super.key, this.random});

  final Random? random;

  void _choisir(BuildContext context, String id) {
    HapticFeedback.selectionClick();
    _mesurer(context, 'arrivee_$id');
    final Widget suite = switch (id) {
      'manque' => JeuxOnboardingScreen(
        random: random,
        parcours: id,
        themeImpose: _theme('theme_personne'),
      ),
      'couple' => JeuxOnboardingScreen(
        random: random,
        parcours: id,
        themeImpose: _theme('theme_amour'),
        introTexte:
            'Pense à la personne qui partage ta vie. Garde son prénom secret.',
      ),
      'amour' => ParcoursAmourScreen(random: random),
      _ => JeuxOnboardingScreen(
        random: random,
        parcours: id,
        departCarte: true,
        themeImpose: _theme('theme_avenir'),
      ),
    };
    Navigator.of(context).pushReplacement(_fondu((_) => suite));
  }

  @override
  Widget build(BuildContext context) => _Cadre(
    cleContenu: 'arrivee',
    child: JeuEcran(
      surTitre: 'BIENVENUE',
      titre: 'Qu’est-ce qui t’amène aujourd’hui ?',
      bas: Column(
        children: [
          for (final (id, label) in kRaisonsArrivee)
            if (id != 'amour' || kParcoursAmour) ...[
              JeuChoix(
                key: Key('arrivee-$id'),
                label: label,
                onTap: () => _choisir(context, id),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    ),
  );
}

// ------------------------------------------------------- « Je cherche l'amour »

enum _Etape {
  question,
  revelation,
  nombreIntro,
  grille,
  nombreRevelation,
  carteIntro,
  carte,
}

class ParcoursAmourScreen extends StatefulWidget {
  const ParcoursAmourScreen({super.key, this.suite, this.random});

  /// Écran affiché à la fin (test : remplaçable).
  final WidgetBuilder? suite;
  final Random? random;

  @override
  State<ParcoursAmourScreen> createState() => _ParcoursAmourScreenState();
}

class _ParcoursAmourScreenState extends State<ParcoursAmourScreen> {
  late final Random _rnd = widget.random ?? Random();
  _Etape _etape = _Etape.question;

  // Mentalisme : 0 = « qu'est-ce qui t'attire », puis les 3 de la branche.
  int _question = 0;
  BrancheAmour? _branche;
  final List<ReponseAmour> _reponses = [];

  // Nombre
  int _grille = 0;
  int _nombre = 0;
  bool _nombreTrouve = false;

  TarotArcana? _carte;

  ChoixAmour? get _choix => _branche != null && _reponses.length == 3
      ? ChoixAmour(_branche!, List.of(_reponses))
      : null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _mesurer(context, 'amour_debut'),
    );
  }

  void _aller(_Etape e) => setState(() => _etape = e);

  // ------------------------------------------------------------ mentalisme
  void _choisirBranche(BrancheAmour b) {
    HapticFeedback.selectionClick();
    setState(() {
      _branche = b;
      _reponses.clear();
      _question = 1;
    });
  }

  void _repondre(ReponseAmour r) {
    HapticFeedback.selectionClick();
    _reponses.add(r);
    if (_reponses.length < 3) {
      setState(() => _question++);
      return;
    }
    _mesurer(context, 'amour_mentalisme_fin');
    _aller(_Etape.revelation);
  }

  void _apresRevelation() {
    // Chantier 2 : portrait + avis de recherche avant le nombre.
    _aller(_Etape.nombreIntro);
  }

  // ---------------------------------------------------------------- nombre
  void _commencerNombre() {
    _mesurer(context, 'nombre_debut');
    setState(() {
      _grille = 0;
      _nombre = 0;
      _nombreTrouve = false;
      _etape = _Etape.grille;
    });
  }

  void _repondreGrille(bool oui) {
    if (oui) _nombre += 1 << _grille;
    if (_grille < 4) {
      setState(() => _grille++);
      return;
    }
    if (_nombre == 0) {
      _aller(_Etape.nombreIntro);
      return;
    }
    _nombreTrouve = true;
    _mesurer(context, 'nombre_fin');
    HapticFeedback.mediumImpact();
    _aller(_Etape.nombreRevelation);
  }

  // ---------------------------------------------------------------- carte
  void _versCarte() {
    _carte ??= tirerCarte(_rnd);
    _aller(_Etape.carteIntro);
  }

  Future<void> _terminer() async {
    _mesurer(context, 'amour_fin');
    final theme = _theme('theme_amour');
    await AccueilJeux.garderAmour(
      choix: _choix,
      nombre: _nombreTrouve && _nombre > 0 ? _nombre : null,
      carte: _carte?.key,
      theme: theme.id,
    );
    await JeuxOnboardingMemo.marquer();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      _fondu(
        (ctx) =>
            widget.suite?.call(ctx) ??
            EntreeQuestionScreen(theme: theme, phraseGuide: _phraseGuide()),
      ),
    );
  }

  /// Phrase de Séléna sur l'écran guide, calculée ici (sans IA).
  String? _phraseGuide() {
    final choix = _choix;
    final carte = _carte == null ? null : nomCarteLisible(_carte!);
    if (choix == null) {
      return carte == null
          ? null
          : '$carte ouvre une piste intéressante pour ton cœur. Dis-moi, aimerais-tu découvrir ce qui pourrait favoriser ta prochaine rencontre ?';
    }
    return phraseGuideAmour(choix, carte);
  }

  void _passer() {
    switch (_etape) {
      case _Etape.question:
      case _Etape.revelation:
        _mesurer(context, 'amour_mentalisme_passe');
        _apresRevelation();
      case _Etape.nombreIntro:
      case _Etape.grille:
      case _Etape.nombreRevelation:
        _mesurer(context, 'nombre_passe');
        _versCarte();
      case _Etape.carteIntro:
      case _Etape.carte:
        unawaited(_terminer());
    }
  }

  @override
  Widget build(BuildContext context) => _Cadre(
    onPasser: _passer,
    cleContenu: '${_etape.name}-$_question-$_grille',
    child: _contenu(),
  );

  Widget _contenu() {
    switch (_etape) {
      case _Etape.question:
        if (_question == 0) {
          return JeuEcran(
            surTitre: 'JE CHERCHE L’AMOUR',
            image: kMentalismeTitre,
            titre: kMentalismeQuestion1,
            progression: const JeuProgression(fait: 1, total: 4),
            bas: _reponsesEnColonne([
              for (final b in kBranchesAmour)
                ('amour-${b.id}', b.label, () => _choisirBranche(b)),
            ]),
          );
        }
        final q = _branche!.questions[_question - 1];
        return JeuEcran(
          surTitre: 'JE CHERCHE L’AMOUR',
          titre: q.question,
          progression: JeuProgression(fait: _question + 1, total: 4),
          bas: _reponsesEnColonne([
            for (final r in q.reponses)
              ('amour-${r.id}', r.label, () => _repondre(r)),
          ]),
        );
      case _Etape.revelation:
        return _RevelationAmour(
          choix: _choix!,
          boutonPrincipal: 'Continuer',
          onContinuer: _apresRevelation,
        );
      case _Etape.nombreIntro:
        return JeuEcran(
          surTitre: 'LE NOMBRE MYSTÈRE',
          titre: 'Encore une chose. Pense à un nombre entre 1 et 31.',
          texte: 'Garde-le pour toi. Je vais te montrer cinq grilles : dis-moi seulement s’il y apparaît.',
          bas: AuryelGoldButton(label: 'C’est fait', onTap: _commencerNombre),
        );
      case _Etape.grille:
        return JeuEcran(
          surTitre: 'GRILLE ${_grille + 1} SUR 5',
          titre: 'Ton nombre est-il dans cette grille ?',
          progression: JeuProgression(fait: _grille + 1, total: 5),
          centre: JeuGrille(nombres: grilleNombre(_grille)),
          bas: Row(
            children: [
              Expanded(
                child: JeuChoix(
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
      case _Etape.nombreRevelation:
        return JeuEcran(
          surTitre: 'TON NOMBRE EST',
          centre: Text(
            '$_nombre',
            key: const Key('jeux-nombre'),
            textAlign: TextAlign.center,
            style: jeuSerif(fontSize: 120, color: AuryelColors.goldLight),
          ),
          bas: Column(
            children: [
              AuryelGoldButton(label: 'Exactement !', onTap: _versCarte),
              const SizedBox(height: 10),
              JeuChoix(
                label: 'Réessayer',
                onTap: () => _aller(_Etape.nombreIntro),
              ),
            ],
          ),
        );
      case _Etape.carteIntro:
        return JeuEcran(
          surTitre: 'UNE CARTE POUR TON CŒUR',
          titre: 'Une carte attend de se révéler…',
          centre: const SizedBox(height: 210, child: TarotCardBack()),
          bas: AuryelGoldButton(
            label: 'Révéler ma carte',
            onTap: () {
              _mesurer(context, 'carte_revelee');
              _aller(_Etape.carte);
            },
          ),
        );
      case _Etape.carte:
        final carte = _carte ??= tirerCarte(_rnd);
        return JeuEcran(
          surTitre: 'UNE CARTE POUR TON CŒUR',
          centre: CarteRetournee(carte: carte),
          texte: texteCarteAmour(carte),
          bas: JeuApparition(
            retard: const Duration(milliseconds: 1500),
            child: Column(
              children: [
                Text(
                  'Maintenant, ton guide aimerait aller plus loin avec toi…',
                  textAlign: TextAlign.center,
                  style: jeuSerif(fontSize: 22, color: AuryelColors.textCream),
                ),
                const SizedBox(height: 14),
                AuryelGoldButton(
                  key: const Key('jeux-decouvrir-guide'),
                  label: 'Découvrir mon guide',
                  onTap: () => unawaited(_terminer()),
                ),
              ],
            ),
          ),
        );
    }
  }

  Widget _reponsesEnColonne(List<(String, String, VoidCallback)> reponses) =>
      Column(
        children: [
          for (final (cle, label, onTap) in reponses) ...[
            JeuChoix(key: Key(cle), label: label, onTap: onTap),
            if (cle != reponses.last.$1) const SizedBox(height: 10),
          ],
        ],
      );
}

/// « Je vois que tu rêves d'une complicité naturelle, avec un sourire
/// lumineux… Et L'Étoile ouvre une piste intéressante. Dis-moi, aimerais-tu
/// découvrir ce qui pourrait favoriser ta prochaine rencontre ? »
String phraseGuideAmour(ChoixAmour choix, String? carte) {
  final envie = choix.reponses[1].fragment;
  final de = RegExp(r'^[aeiouyéèêàâîôûœ]', caseSensitive: false).hasMatch(envie)
      ? 'd’'
      : 'de ';
  final debut =
      'Je vois que tu rêves $de$envie, avec ${choix.reponses[0].fragment}…';
  final suite = carte == null
      ? ' Ta carte ouvre une piste intéressante.'
      : ' Et $carte ouvre une piste intéressante.';
  return '$debut$suite Dis-moi, aimerais-tu découvrir ce qui pourrait favoriser ta prochaine rencontre ?';
}

/// Révélation du mentalisme : le titre, puis les trois morceaux de la phrase
/// un à un (tic léger), vibration plus marquée à la fin, bouton 1,2 s après.
class _RevelationAmour extends StatefulWidget {
  const _RevelationAmour({
    required this.choix,
    required this.boutonPrincipal,
    required this.onContinuer,
  });

  final ChoixAmour choix;
  final String boutonPrincipal;
  final VoidCallback onContinuer;

  @override
  State<_RevelationAmour> createState() => _RevelationAmourState();
}

class _RevelationAmourState extends State<_RevelationAmour> {
  int _morceaux = 0;
  bool _bouton = false;
  final List<Timer> _timers = [];

  List<String> get _phrase {
    final r = widget.choix.reponses;
    final premier = r[0].fragment;
    return [
      '${premier[0].toUpperCase()}${premier.substring(1)},',
      '${r[1].fragment},',
      '${r[2].fragment}.',
    ];
  }

  @override
  void initState() {
    super.initState();
    _timers.add(
      Timer.periodic(const Duration(milliseconds: 900), (t) {
        if (!mounted) return t.cancel();
        if (_morceaux >= 3) {
          t.cancel();
          return;
        }
        setState(() => _morceaux++);
        if (_morceaux < 3) {
          unawaited(HapticFeedback.selectionClick());
        } else {
          unawaited(HapticFeedback.mediumImpact());
          _timers.add(
            Timer(const Duration(milliseconds: 1200), () {
              if (mounted) setState(() => _bouton = true);
            }),
          );
        }
      }),
    );
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final morceaux = _phrase;
    return JeuEcran(
      surTitre: 'CE QUE TON CŒUR RECHERCHE',
      titre: 'Je commence à voir ce qui t’attire…',
      centre: Column(
        key: const Key('amour-revelation'),
        children: [
          for (var i = 0; i < 3; i++)
            AnimatedOpacity(
              opacity: i < _morceaux ? 1 : 0,
              duration: const Duration(milliseconds: 600),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  morceaux[i],
                  textAlign: TextAlign.center,
                  style: jeuSerif(
                    fontSize: 23,
                    color: AuryelColors.goldLight,
                    height: 1.3,
                  ),
                ),
              ),
            ),
        ],
      ),
      bas: AnimatedOpacity(
        opacity: _bouton ? 1 : 0,
        duration: const Duration(milliseconds: 400),
        child: IgnorePointer(
          ignoring: !_bouton,
          child: AuryelGoldButton(
            key: const Key('amour-continuer'),
            label: widget.boutonPrincipal,
            onTap: widget.onContinuer,
          ),
        ),
      ),
    );
  }
}
