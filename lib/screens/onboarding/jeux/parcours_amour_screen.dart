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
// sans appel IA. Puis 3 précisions sur la personne imaginée, son portrait
// (généré par le serveur, jamais bloquant) et l'affiche « Avis de recherche »
// à enregistrer ou partager, sans obligation.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../analytics/jeux_mesure.dart';
import '../../../api/lecture_api.dart';
import '../../../api/portrait_api.dart';
import '../../../data/accueil_jeux.dart';
import '../../../data/cartes_amour.dart';
import '../../../data/mentalisme_amour.dart';
import '../../../data/portrait_amour.dart';
import '../../../data/portrait_store.dart';
import '../../../data/tarot_deck.dart';
import '../../../state/auth_controller.dart';
import '../../../theme/auryel_theme.dart';
import '../../../widgets/avis_de_recherche.dart';
import '../../../widgets/gold_button.dart';
import '../../../widgets/premium_decor.dart';
import '../../../widgets/tarot_card_back.dart';
import '../entree_screens.dart';
import 'jeux_onboarding_screen.dart';
import 'jeux_widgets.dart';

/// Les deux réponses en un appui de Séléna (cahier du 17/11/2026).
const List<(String, String)> kReponsesRapidesAmour = [
  (
    'Ma prochaine rencontre',
    'Qu’est-ce qui pourrait favoriser ma prochaine rencontre\u00a0?',
  ),
  ('Ce qui me retient en amour', 'Qu’est-ce qui me retient en amour\u00a0?'),
];

/// Nouvelle branche « Je cherche l'amour » (coupable en une ligne).
const bool kParcoursAmour = true;

/// Portrait + avis de recherche (coupable en une ligne : la révélation mène
/// alors directement au nombre).
const bool kPortraitActif = true;

/// Attente maximale du portrait avant de continuer sans lui.
/// Le guide commence sa lecture avant l'inscription (17/11/2026, idée de
/// Nathanyel validée avec ChatGPT et DeepSeek). À false : écran du guide
/// avec les questions, comme avant.
const bool kLectureAvantCompte = true;

const Duration kAttentePortrait = Duration(seconds: 45);

EntreeSujet _theme(String id) => kEntreeThemes.firstWhere((t) => t.id == id);

/// Les 4 raisons de venir, dans l'ordre de l'écran.
const List<(String, String)> kRaisonsArrivee = [
  ('manque', 'Une personne me manque'),
  ('couple', 'Je suis en couple'),
  ('amour', 'Je cherche l’amour'),
  ('avenir', 'Je m’interroge sur mon avenir'),
];

void _mesurer(BuildContext context, String etape) => mesurerJeu(context, etape);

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
  portraitSexe,
  portraitAge,
  portraitDetail,
  portraitConfirmation,
  portraitAttente,
  affiche,
  nombreIntro,
  grille,
  nombreRevelation,
  carteIntro,
  carte,
}

class ParcoursAmourScreen extends StatefulWidget {
  const ParcoursAmourScreen({
    super.key,
    this.suite,
    this.random,
    this.portraitApi,
    this.lectureApi,
    this.installationId,
    this.intervalle = const Duration(seconds: 2),
    this.attenteMax = kAttentePortrait,
  });

  /// Écran affiché à la fin (test : remplaçable).
  final WidgetBuilder? suite;
  final Random? random;
  final PortraitApi? portraitApi;

  /// Lecture commencée avant le compte (17/11/2026).
  final LectureApi? lectureApi;

  /// Identifiant d'installation (quota du portrait avant le compte).
  final Future<String?> Function()? installationId;

  /// Intervalle entre deux questions au serveur pendant l'attente.
  final Duration intervalle;

  /// Au-delà, on continue sans le portrait (il arrivera dans la discussion).
  final Duration attenteMax;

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

  // Lecture du guide préparée pendant la carte (17/11/2026).
  late final LectureApi _lectureApi = widget.lectureApi ?? LectureApi();
  LectureSuivi? _lecture;

  // Portrait
  late final PortraitApi _api = widget.portraitApi ?? PortraitApi();
  String? _sexe;
  String? _age;
  String? _detail;
  String? _portraitId;
  Uint8List? _photo;
  bool _portraitEnRetard = false;
  final GlobalKey _cleAffiche = GlobalKey();
  bool _occupe = false;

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
    _aller(kPortraitActif ? _Etape.portraitSexe : _Etape.nombreIntro);
  }

  // --------------------------------------------------------------- portrait
  DemandePortrait get _demande => DemandePortrait(
    sexe: _sexe ?? 'surprise',
    age: _age ?? kPortraitAges.first.id,
    detail: _detail ?? kPortraitPeuImporte.id,
    choix: _choix,
  );

  FicheAvis get _fiche => FicheAvis.depuis(_demande);

  void _passerPortrait() {
    _mesurer(context, 'portrait_passe');
    _aller(_Etape.nombreIntro);
  }

  Future<String?> _installation() async {
    try {
      final f =
          widget.installationId ?? AuthScope.maybeOf(context)?.installationId;
      return await f?.call();
    } catch (_) {
      return null;
    }
  }

  Future<void> _lancerPortrait() async {
    _mesurer(context, 'portrait_demande');
    _aller(_Etape.portraitAttente);
    final debut = DateTime.now();
    final installation = await _installation();
    var etat = installation == null
        ? const PortraitEtat(PortraitStatut.indisponible)
        : await _api.demander(installationId: installation, demande: _demande);
    while (mounted &&
        installation != null &&
        etat.statut == PortraitStatut.enCours &&
        etat.id != null &&
        DateTime.now().difference(debut) < widget.attenteMax) {
      await Future<void>.delayed(widget.intervalle);
      if (!mounted) return;
      etat = await _api.etat(id: etat.id!, installationId: installation);
    }
    if (!mounted) return;
    _portraitId = etat.id;
    _photo = etat.statut == PortraitStatut.pret ? etat.image : null;
    _portraitEnRetard = etat.statut == PortraitStatut.enCours;
    _mesurer(context, _photo != null ? 'portrait_pret' : 'portrait_echec');
    await PortraitStore.garder(
      PortraitGarde(
        id: _portraitId,
        image: _photo,
        fiche: _fiche,
        enAttente: _portraitEnRetard,
      ),
    );
    if (!mounted) return;
    if (_photo != null) unawaited(HapticFeedback.mediumImpact());
    _aller(_Etape.affiche);
  }

  Future<void> _enregistrer() async {
    if (_occupe) return;
    setState(() => _occupe = true);
    final png = await AffichePartage.image(_cleAffiche);
    final ok = png != null && await AffichePartage.enregistrer(png);
    if (!mounted) return;
    setState(() => _occupe = false);
    if (ok) _mesurer(context, 'affiche_enregistree');
    _message(
      ok
          ? 'Ton affiche est dans ta galerie.'
          : 'Impossible d’enregistrer l’affiche pour le moment.',
    );
  }

  Future<void> _partager() async {
    if (_occupe) return;
    setState(() => _occupe = true);
    final png = await AffichePartage.image(_cleAffiche);
    if (png != null && mounted) {
      _mesurer(context, 'affiche_partagee');
      await AffichePartage.partager(png);
    }
    if (mounted) setState(() => _occupe = false);
  }

  void _message(String texte) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(texte)));

  Future<void> _signaler() async {
    final raison = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AuryelColors.backgroundDeep,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Signaler ce portrait',
                textAlign: TextAlign.center,
                style: jeuSerif(fontSize: 24),
              ),
              const SizedBox(height: 14),
              for (final (id, label) in const [
                ('choquant', 'Il est choquant ou déplacé'),
                ('personne_reelle', 'Il ressemble à une personne réelle'),
                ('autre', 'Autre raison'),
              ]) ...[
                JeuChoix(
                  key: Key('signaler-$id'),
                  label: label,
                  onTap: () => Navigator.of(ctx).pop(id),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
    );
    if (raison == null || !mounted) return;
    final id = _portraitId;
    final installation = await _installation();
    if (id != null && installation != null) {
      unawaited(
        _api.signaler(id: id, installationId: installation, raison: raison),
      );
    }
    await _retirerPhoto();
    if (!mounted) return;
    _mesurer(context, 'portrait_signale');
    _message('Merci. Ce portrait est retiré.');
  }

  Future<void> _supprimer() async {
    final oui = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AuryelColors.backgroundDeep,
        title: Text('Supprimer ton portrait ?', style: jeuSerif(fontSize: 24)),
        content: Text(
          'Il sera effacé de ton téléphone et de nos serveurs.',
          style: AuryelText.bodySecondary(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            key: const Key('portrait-supprimer-oui'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (oui != true || !mounted) return;
    final id = _portraitId;
    final installation = await _installation();
    if (id != null && installation != null) {
      unawaited(_api.supprimer(id: id, installationId: installation));
    }
    await _retirerPhoto();
    _message('Ton portrait est supprimé.');
  }

  Future<void> _retirerPhoto() async {
    if (!mounted) return;
    setState(() => _photo = null);
    await PortraitStore.garder(PortraitGarde(fiche: _fiche));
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
    _lancerLecture();
    _aller(_Etape.carteIntro);
  }

  int? get _nombreGarde => _nombreTrouve && _nombre > 0 ? _nombre : null;

  Map<String, String>? get _portraitGarde => _sexe == null
      ? null
      : {'sexe': _demande.sexe, 'age': _demande.age, 'detail': _demande.detail};

  /// La carte est tirée : le serveur prépare la lecture du guide pendant
  /// que la personne découvre sa carte (aucune attente sur l'écran du guide).
  void _lancerLecture() {
    if (!kLectureAvantCompte || _lecture != null || _carte == null) return;
    final theme = _theme('theme_amour');
    _lecture = LectureSuivi.lancer(
      api: _lectureApi,
      installationId: _installation,
      guide: theme.guideKey,
      accueil: AccueilJeux.amour(
        choix: _choix,
        portrait: _portraitGarde,
        nombre: _nombreGarde,
        carte: _carte!.key,
        theme: theme.id,
      ).toJson(),
      coupure: coupureLecture(
        nombre: _nombreGarde,
        carte: nomCarteLisible(_carte!),
      ),
      intervalle: widget.intervalle,
    );
  }

  Future<void> _terminer() async {
    _mesurer(context, 'amour_fin');
    _lancerLecture();
    final theme = _theme('theme_amour');
    await AccueilJeux.garderAmour(
      choix: _choix,
      portrait: _portraitGarde,
      nombre: _nombreGarde,
      carte: _carte?.key,
      theme: theme.id,
    );
    await JeuxOnboardingMemo.marquer();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      _fondu(
        (ctx) =>
            widget.suite?.call(ctx) ??
            EntreeQuestionScreen(
              theme: theme,
              phraseGuide: _phraseGuide(),
              reponsesRapides: kReponsesRapidesAmour,
              lecture: _lecture,
            ),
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
        // Sans les réponses, pas de portrait : directement le nombre.
        _mesurer(context, 'amour_mentalisme_passe');
        _aller(_Etape.nombreIntro);
      case _Etape.portraitSexe:
      case _Etape.portraitAge:
      case _Etape.portraitDetail:
      case _Etape.portraitConfirmation:
        _passerPortrait();
      case _Etape.portraitAttente:
        break; // jamais plus de 45 s, puis l'affiche
      case _Etape.affiche:
        _aller(_Etape.nombreIntro);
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
          boutonPrincipal: kPortraitActif ? 'Voir son portrait' : 'Continuer',
          onContinuer: _apresRevelation,
          secondaire: kPortraitActif ? 'Passer le portrait' : null,
          onSecondaire: _passerPortrait,
        );
      case _Etape.portraitSexe:
        return JeuEcran(
          surTitre: 'SON PORTRAIT',
          titre: kPortraitQuestionSexe,
          progression: const JeuProgression(fait: 1, total: 3),
          bas: _reponsesEnColonne([
            for (final o in kPortraitSexes)
              (
                'portrait-sexe-${o.id}',
                o.label,
                () {
                  HapticFeedback.selectionClick();
                  _sexe = o.id;
                  _detail = null;
                  _aller(_Etape.portraitAge);
                },
              ),
          ]),
        );
      case _Etape.portraitAge:
        return JeuEcran(
          surTitre: 'SON PORTRAIT',
          titre: kPortraitQuestionAge,
          progression: const JeuProgression(fait: 2, total: 3),
          bas: _reponsesEnColonne([
            for (final o in kPortraitAges)
              (
                'portrait-age-${o.id}',
                o.label,
                () {
                  HapticFeedback.selectionClick();
                  _age = o.id;
                  _aller(_Etape.portraitDetail);
                },
              ),
          ]),
        );
      case _Etape.portraitDetail:
        return JeuEcran(
          surTitre: 'SON PORTRAIT',
          titre: kPortraitQuestionDetail,
          progression: const JeuProgression(fait: 3, total: 3),
          // 17/11/2026 (relecture visuelle) : grille régulière à 2
          // colonnes égales, le dernier choix seul centré.
          bas: _grilleDeuxColonnes([
            for (final o in detailsPour(_sexe ?? 'surprise'))
              JeuPastille(
                key: Key('portrait-detail-${o.id}'),
                label: o.label,
                pleineLargeur: true,
                onTap: () {
                  HapticFeedback.selectionClick();
                  _detail = o.id;
                  _aller(_Etape.portraitConfirmation);
                },
              ),
          ]),
        );
      case _Etape.portraitConfirmation:
        return JeuEcran(
          surTitre: 'SON PORTRAIT',
          titre: 'Son portrait est prêt à se dévoiler.',
          centre: _ficheConfirmation(),
          bas: Column(
            children: [
              AuryelGoldButton(
                key: const Key('portrait-reveler'),
                label: 'Révéler son portrait',
                onTap: () => unawaited(_lancerPortrait()),
              ),
              TextButton(
                key: const Key('portrait-passer'),
                onPressed: _passerPortrait,
                child: Text(
                  'Passer cette étape',
                  style: AuryelText.body(
                    fontSize: 14,
                    color: AuryelColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        );
      case _Etape.portraitAttente:
        return const _AttentePortrait();
      case _Etape.affiche:
        return _ecranAffiche();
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
          centre: const SizedBox(height: 242, child: TarotCardBack()),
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

  Widget _ecranAffiche() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: Center(
          child: AvisDeRecherchePoster(
            fiche: _fiche,
            photo: _photo,
            boundaryKey: _cleAffiche,
          ),
        ),
      ),
      if (_portraitEnRetard && _photo == null) ...[
        const SizedBox(height: 10),
        Text(
          'Son portrait prend un peu plus de temps. Je te le garde précieusement : tu le retrouveras dans ta discussion.',
          key: const Key('portrait-en-retard'),
          textAlign: TextAlign.center,
          style: AuryelText.body(fontSize: 13, color: AuryelColors.textMuted),
        ),
      ],
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: JeuChoix(
              key: const Key('affiche-enregistrer'),
              label: 'Enregistrer',
              onTap: () => unawaited(_enregistrer()),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: JeuChoix(
              key: const Key('affiche-partager'),
              label: 'Partager',
              onTap: () => unawaited(_partager()),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      AuryelGoldButton(
        key: const Key('affiche-continuer'),
        label: 'Continuer',
        onTap: () => _aller(_Etape.nombreIntro),
      ),
      if (_photo != null)
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _lienDiscret(
              'portrait-signaler',
              'Signaler ce portrait',
              () => unawaited(_signaler()),
            ),
            Text('·', style: AuryelText.body(color: AuryelColors.textMuted)),
            _lienDiscret(
              'portrait-supprimer',
              'Supprimer mon portrait',
              () => unawaited(_supprimer()),
            ),
          ],
        ),
    ],
  );

  Widget _lienDiscret(String cle, String label, VoidCallback onTap) =>
      TextButton(
        key: Key(cle),
        onPressed: onTap,
        // 17/11/2026 (relecture visuelle) : 13,5, plus clair, 44 de haut.
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 6),
        ),
        child: Text(
          label,
          style: AuryelText.body(
            fontSize: 13.5,
            color: const Color(0xFFD5CFDF),
          ),
        ),
      );

  /// Choix sur 2 colonnes de même largeur ; un dernier choix seul est centré.
  Widget _grilleDeuxColonnes(List<Widget> choix) => Column(
    children: [
      for (var i = 0; i < choix.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 8),
        if (i + 1 < choix.length)
          Row(
            children: [
              Expanded(child: choix[i]),
              const SizedBox(width: 8),
              Expanded(child: choix[i + 1]),
            ],
          )
        else
          FractionallySizedBox(widthFactor: 0.6, child: choix[i]),
      ],
    ],
  );

  /// Confirmation : ce qui a été choisi, en fiche lisible.
  Widget _ficheConfirmation() {
    final traits = _choix?.reponses.map((r) => r.trait).toList() ?? const [];
    return Container(
      key: const Key('portrait-fiche'),
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        children: [
          Text(
            _demande.resume,
            textAlign: TextAlign.center,
            style: AuryelText.body(
              fontSize: 16,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: AuryelColors.textCream,
            ),
          ),
          if (traits.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final t in traits)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  t,
                  textAlign: TextAlign.center,
                  style: jeuSerif(
                    fontSize: 19,
                    height: 1.4,
                    color: AuryelColors.goldLight,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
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
    this.secondaire,
    this.onSecondaire,
  });

  final ChoixAmour choix;
  final String boutonPrincipal;
  final VoidCallback onContinuer;
  final String? secondaire;
  final VoidCallback? onSecondaire;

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
          child: Column(
            children: [
              AuryelGoldButton(
                key: const Key('amour-continuer'),
                label: widget.boutonPrincipal,
                onTap: widget.onContinuer,
              ),
              if (widget.secondaire != null)
                TextButton(
                  key: const Key('amour-passer-portrait'),
                  onPressed: widget.onSecondaire,
                  child: Text(
                    widget.secondaire!,
                    style: AuryelText.body(
                      fontSize: 14,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pendant la génération : trois phrases qui se relaient.
class _AttentePortrait extends StatefulWidget {
  const _AttentePortrait();

  @override
  State<_AttentePortrait> createState() => _AttentePortraitState();
}

class _AttentePortraitState extends State<_AttentePortrait> {
  static const List<String> _phrases = [
    'Je rassemble chaque détail…',
    'Son regard se précise…',
    'Encore un instant…',
  ];
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 2600), (_) {
      if (mounted && _i < _phrases.length - 1) setState(() => _i++);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 400),
    child: JeuReflexion(key: ValueKey(_i), texte: _phrases[_i]),
  );
}
