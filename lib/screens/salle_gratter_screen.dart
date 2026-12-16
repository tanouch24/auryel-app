import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../api/rewards_api.dart';
import '../data/tarot_deck.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/salle_commun.dart';

/// Part du voile à gratter au-delà de laquelle la carte se dévoile seule.
const double kGratterSeuil = 0.45;

const String _dos = 'assets/images/tarot_card_back.webp';

/// Proportions des images d'arcanes (215 × 379).
const double _ratio = 215 / 379;
const _cadre = 'assets/images/jeux/gratter-cadre.webp';
const _feuille = 'assets/images/jeux/gratter-or.webp';

String _nomArcane(String cle) =>
    kTarotMajorArcana
        .where((a) => a.key == cle)
        .map((a) => a.name)
        .firstOrNull ??
    '';

/// Les Cartes à gratter (Salle du Tarot).
///
/// « Recevoir mes cartes » : l'appel au serveur part, puis trois arcanes se
/// retournent, recouverts d'un voile d'or. On gratte au doigt : le voile
/// s'efface sous le geste et, passé [kGratterSeuil], la carte se dévoile
/// entière avec son mot. « Tout dévoiler » dévoile les trois sans gratter
/// (accessibilité). Quand les trois sont dévoilées, le message du jour
/// s'affiche.
///
/// [partieDuJour] déjà joué, ou réponse `deja_joue` : les cartes arrivent
/// déjà dévoilées, sans fête. Mouvement réduit : pas d'animation, un
/// toucher dévoile une carte.
class SalleGratterScreen extends StatefulWidget {
  const SalleGratterScreen({
    super.key,
    required this.onJouer,
    this.partieDuJour,
  });

  final SalleJouer onJouer;
  final SalleJeu? partieDuJour;

  @override
  State<SalleGratterScreen> createState() => _SalleGratterScreenState();
}

enum _Etape { pret, attente, grattage, erreur, fait }

class _SalleGratterScreenState extends State<SalleGratterScreen>
    with SingleTickerProviderStateMixin {
  /// Donne des cartes : elles se retournent l'une après l'autre, puis un
  /// reflet passe sur leur voile d'or.
  late final AnimationController _donne = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );

  _Etape _etape = _Etape.pret;
  bool _verrou = false;
  String? _erreur;

  List<String> _cartes = const [];
  List<String> _mots = const [];
  List<bool> _devoilees = const [];
  String _message = '';
  int _gain = 0;
  int _bonusSerie = 0;

  /// Lueur finale (pas pour une partie déjà jouée ni en mouvement réduit).
  bool _fete = false;

  @override
  void initState() {
    super.initState();
    final p = widget.partieDuJour;
    if (p != null && p.joue) {
      _poserResultat(
        p.resultat ?? const {},
        gain: p.gain,
        bonusSerie: 0,
        devoilees: true,
      );
      _donne.value = 1;
    }
  }

  @override
  void dispose() {
    _donne.dispose();
    super.dispose();
  }

  void _poserResultat(
    Map<String, dynamic> r, {
    required int gain,
    required int bonusSerie,
    required bool devoilees,
  }) {
    List<String> liste(Object? v) =>
        v is List ? [for (final e in v.take(3)) '$e'] : const <String>[];
    _cartes = liste(r['cartes']);
    _mots = liste(r['mots']);
    _devoilees = List<bool>.filled(_cartes.length, devoilees);
    _message = '${r['message'] ?? ''}';
    _gain = gain;
    _bonusSerie = bonusSerie;
    _etape = devoilees || _cartes.isEmpty ? _Etape.fait : _Etape.grattage;
  }

  String _mot(int i) => i < _mots.length ? _mots[i] : '';

  // ---------------------------------------------------------------------------
  // Partie
  // ---------------------------------------------------------------------------

  static const String _connexionPerdue =
      "Connexion perdue. Tes cartes t'attendent, réessaie dans un instant.";

  /// 503 : les cartes se reposent ; autre réponse du serveur (400, 429…) :
  /// message neutre ; sinon (pas de réponse) : connexion perdue.
  String _texteErreur(Object? e) {
    if (e is ApiException && e.statusCode == 503) {
      return "Les cartes se reposent un instant. Elles t'attendent.";
    }
    if (e is ApiException && e.statusCode >= 400) {
      return 'Les cartes ne peuvent pas être distribuées pour le moment. '
          'Réessaie un peu plus tard.';
    }
    return _connexionPerdue;
  }

  Future<void> _commencer() async {
    if (_verrou || _etape == _Etape.grattage || _etape == _Etape.fait) return;
    _verrou = true;
    HapticFeedback.mediumImpact();
    final reduit = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _etape = _Etape.attente;
      _erreur = null;
    });

    SallePartie? partie;
    Object? echec;
    try {
      partie = await widget.onJouer('gratter', null);
    } catch (e) {
      echec = e;
    }
    if (!mounted) return;

    if (echec is ApiException && echec.statusCode == 403) {
      if (ModalRoute.of(context)?.isCurrent ?? true) {
        Navigator.of(context).maybePop();
      }
      return;
    }

    if (partie == null) {
      setState(() {
        _etape = _Etape.erreur;
        _erreur = _texteErreur(echec);
        _verrou = false;
      });
      return;
    }

    final deja = partie.dejaJoue;
    setState(() {
      _poserResultat(
        partie!.resultat,
        gain: partie.gain,
        bonusSerie: partie.bonusSerie,
        devoilees: deja,
      );
      _verrou = false;
    });
    if (reduit || deja) {
      _donne.value = 1;
    } else {
      _donne.forward(from: 0);
    }
    if (_etape == _Etape.fait) {
      _annoncerFin();
    } else {
      _annoncer(
        reduit
            ? 'Tes trois cartes sont là. Touche chacune pour la dévoiler.'
            : 'Tes trois cartes sont là. Gratte-les pour les dévoiler.',
      );
    }
  }

  void _devoiler(int i) {
    if (_etape != _Etape.grattage || i >= _devoilees.length || _devoilees[i]) {
      return;
    }
    HapticFeedback.lightImpact();
    setState(() => _devoilees[i] = true);
    if (_devoilees.every((d) => d)) {
      _terminer();
    } else {
      _annoncer('Carte ${i + 1} : ${_nomArcane(_cartes[i])}. ${_mot(i)}');
    }
  }

  void _toutDevoiler() {
    if (_etape != _Etape.grattage) return;
    HapticFeedback.lightImpact();
    setState(() {
      for (var i = 0; i < _devoilees.length; i++) {
        _devoilees[i] = true;
      }
    });
    _terminer();
  }

  void _terminer() {
    final reduit = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _etape = _Etape.fait;
      _fete = !reduit;
    });
    if (_fete) HapticFeedback.heavyImpact();
    _annoncerFin();
  }

  void _annoncer(String texte) {
    SemanticsService.sendAnnouncement(
      View.of(context),
      texte,
      TextDirection.ltr,
    ).catchError((Object _) {});
  }

  void _annoncerFin() {
    _annoncer(
      [
        for (var i = 0; i < _cartes.length; i++)
          '${_nomArcane(_cartes[i])} : ${_mot(i)}',
        if (_gain > 0) '+${salleJetonsLibelle(_gain)}',
        _message,
      ].join('. '),
    );
  }

  // ---------------------------------------------------------------------------
  // Écran
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final fait = _etape == _Etape.fait;
    return SalleJeuCadre(
      titre: 'Les Cartes à gratter',
      pied: _pied(),
      child: Column(
        children: [
          const SizedBox(height: 4),
          _chapeau(),
          const SizedBox(height: 22),
          _table(),
          const SizedBox(height: 14),
          if (_etape == _Etape.erreur && _erreur != null)
            _ErreurDouce(cle: 'gratter-erreur-message', texte: _erreur!),
          if (fait)
            SalleResultat(
              message: _message,
              gain: _gain,
              bonusSerie: _bonusSerie,
            ),
        ],
      ),
    );
  }

  Widget _chapeau() {
    final reduit = MediaQuery.disableAnimationsOf(context);
    final String texte;
    switch (_etape) {
      case _Etape.pret:
      case _Etape.erreur:
        texte = 'Trois arcanes t’attendent sous leur voile d’or.';
      case _Etape.attente:
        texte = 'Tes cartes arrivent…';
      case _Etape.grattage:
        texte = reduit
            ? 'Touche chaque carte pour la dévoiler.'
            : 'Gratte chaque carte du bout du doigt.';
      case _Etape.fait:
        texte = 'Tes trois mots du jour';
    }
    return Semantics(
      liveRegion: true,
      child: Text(
        texte,
        textAlign: TextAlign.center,
        style: _etape == _Etape.fait
            ? AuryelText.displaySerif(
                fontSize: 24,
                weight: 600,
                color: AuryelColors.goldLight,
              )
            : AuryelText.bodySecondary(),
      ),
    );
  }

  Widget _table() {
    final reduit = MediaQuery.disableAnimationsOf(context);
    final distribuees = _etape == _Etape.grattage || _etape == _Etape.fait;
    return LayoutBuilder(
      builder: (context, c) {
        const ecart = 34.0;
        final largeur = math.min(c.maxWidth, 396.0);
        // Une carte en haut, deux en bas : de grandes cartes, faciles à gratter.
        // Sur un écran court, et une fois le résultat affiché (il faut la place
        // du message et du gain), les trois tiennent côte à côte.
        final enLigne =
            _etape == _Etape.fait || MediaQuery.sizeOf(context).height < 820;
        const ecartLigne = 22.0; // le cadre doré déborde de la carte
        final w = enLigne
            ? math.min((largeur - 2 * ecartLigne) / 3, 136.0)
            : math.min((largeur - ecart) / 2, 136.0);
        final h = w / _ratio;
        final n = distribuees ? _cartes.length : 3;
        Widget place(int i) => SizedBox(
          width: w,
          child: Column(
            children: [
              SizedBox(
                width: w,
                height: h,
                child: distribuees
                    ? _carteDistribuee(i, n, w, h, reduit)
                    : _dosEnEventail(i, n),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 28,
                child: distribuees
                    ? AnimatedOpacity(
                        opacity: _devoilees[i] ? 1 : 0,
                        duration: reduit
                            ? Duration.zero
                            : const Duration(milliseconds: 500),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _mot(i),
                            maxLines: 1,
                            style: AuryelText.displaySerif(
                              fontSize: 21,
                              weight: 600,
                              color: AuryelColors.goldLight,
                            ),
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        );
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            // Lueur dorée derrière les cartes, une fois les trois dévoilées.
            Positioned(
              left: -20,
              right: -20,
              top: -30,
              bottom: -10,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _fete ? 1 : 0,
                  duration: reduit
                      ? Duration.zero
                      : const Duration(milliseconds: 900),
                  curve: Curves.easeOut,
                  child: const CustomPaint(painter: _LueurTable()),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: SizedBox(
                width: largeur,
                child: Column(
                  children: [
                    if (!enLigne) ...[place(0), const SizedBox(height: 20)],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = enLigne ? 0 : 1; i < n; i++) ...[
                          if (i > (enLigne ? 0 : 1))
                            SizedBox(width: enLigne ? ecartLigne : ecart),
                          place(i),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  double _decal(int i) => i == 0 ? 0 : (i == 1 ? -0.6 : 0.6);

  /// Avant la donne : trois dos de carte en léger éventail.
  Widget _dosEnEventail(int i, int n) {
    final decal = _decal(i);
    return Transform.translate(
      offset: Offset(0, decal.abs() * 8),
      child: Transform.rotate(
        angle: decal * 0.07,
        child: const ExcludeSemantics(child: _Encadree(child: _DosCarte())),
      ),
    );
  }

  /// Pendant la donne : la carte se retourne (dos → voile d'or) puis se
  /// redresse ; un reflet passe ensuite sur le voile.
  Widget _carteDistribuee(int i, int n, double w, double h, bool reduit) {
    final decal = _decal(i);
    final debut = i * 0.12;
    final retour = Interval(debut, debut + 0.4, curve: Curves.easeInOutCubic);
    final reflet = Interval(0.5 + i * 0.1, 0.8 + i * 0.1);
    return AnimatedBuilder(
      animation: _donne,
      builder: (context, _) {
        final v = _donne.value;
        final p = retour.transform(v);
        final angle = p * math.pi;
        final dos = angle < math.pi / 2;
        final face = Matrix4.identity()
          ..setEntry(3, 2, 0.0016)
          ..rotateY(dos ? angle : angle - math.pi);
        final r = v >= 1 ? 0.0 : reflet.transform(v);
        return Transform.translate(
          offset: Offset(0, decal.abs() * 8 * (1 - p)),
          child: Transform.rotate(
            angle: decal * 0.07 * (1 - p),
            child: Transform(
              alignment: Alignment.center,
              transform: face,
              child: dos
                  ? const ExcludeSemantics(child: _Encadree(child: _DosCarte()))
                  : _Encadree(
                      child: _CarteAGratter(
                        key: Key('gratter-carte-$i'),
                        index: i,
                        cle: _cartes[i],
                        mot: _mot(i),
                        devoilee: _devoilees[i],
                        actif: _etape == _Etape.grattage,
                        reduit: reduit,
                        fete: _fete,
                        reflet: (r > 0 && r < 1) ? r : null,
                        onDevoilee: () => _devoiler(i),
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget? _pied() {
    switch (_etape) {
      case _Etape.pret:
      case _Etape.attente:
        final enCours = _etape == _Etape.attente;
        return AuryelGoldButton(
          key: const Key('gratter-commencer'),
          label: enCours ? 'Les cartes arrivent…' : 'Recevoir mes cartes',
          enabled: !enCours,
          onTap: _commencer,
        );
      case _Etape.erreur:
        return AuryelGoldButton(
          key: const Key('gratter-erreur'),
          label: 'Réessayer',
          onTap: _commencer,
        );
      case _Etape.grattage:
        return Center(
          child: Semantics(
            hint: 'Dévoile les trois cartes sans gratter',
            child: TextButton.icon(
              key: const Key('gratter-tout'),
              onPressed: _toutDevoiler,
              style: TextButton.styleFrom(
                foregroundColor: AuryelColors.goldLight,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                  side: const BorderSide(color: AuryelColors.hairlineGold),
                ),
              ),
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: Text(
                'Tout dévoiler',
                style: AuryelText.body(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          ),
        );
      case _Etape.fait:
        return SalleSortie.dansLeSalon(
          context,
          'Mes cartes du jour : ${_cartes.map(_nomArcane).join(', ')}. '
          '« $_message »',
        );
    }
  }
}

/// Le dos d'une carte, cerclé d'or.
class _DosCarte extends StatelessWidget {
  const _DosCarte();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AuryelColors.gold.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: AuryelColors.haloViolet.withValues(alpha: 0.6),
            blurRadius: 22,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: const SizedBox.expand(
          child: Image(image: AssetImage(_dos), fit: BoxFit.cover),
        ),
      ),
    );
  }
}

/// Le cadre d'or en relief, posé autour d'une carte sans gêner le doigt.
class _Encadree extends StatelessWidget {
  const _Encadree({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final m = c.maxWidth * 0.075;
        return Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            child,
            Positioned(
              left: -m,
              right: -m,
              top: -m,
              bottom: -m,
              child: const IgnorePointer(
                child: ExcludeSemantics(
                  child: Image(image: AssetImage(_cadre), fit: BoxFit.fill),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Un message d'erreur doux, sans alarme.
class _ErreurDouce extends StatelessWidget {
  const _ErreurDouce({required this.cle, required this.texte});

  final String cle;
  final String texte;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key(cle),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: AuryelColors.haloViolet.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Text(
        texte,
        textAlign: TextAlign.center,
        style: AuryelText.bodyText(),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// La carte à gratter
// -----------------------------------------------------------------------------

/// Reconnaît le grattage dès que le doigt se pose : la zone de jeu défile,
/// mais un geste commencé sur une carte gratte, il ne fait pas défiler.
class _GrattageRecognizer extends PanGestureRecognizer {
  _GrattageRecognizer({super.debugOwner});

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _Paillette {
  _Paillette(this.p, this.v, this.taille, this.teinte, this.rotation);

  Offset p;
  Offset v;
  final double taille;
  final Color teinte;
  double rotation;
  double age = 0;
  static const double vie = 0.75;
}

/// Tout ce que le peintre du voile doit savoir.
class _Voile extends ChangeNotifier {
  /// Traits de grattage, en coordonnées relatives (0..1).
  final List<List<Offset>> traits = [];

  /// 0 : voile intact ; 1 : voile parti.
  double efface = 0;

  final List<_Paillette> paillettes = [];

  void maj() => notifyListeners();
}

class _CarteAGratter extends StatefulWidget {
  const _CarteAGratter({
    super.key,
    required this.index,
    required this.cle,
    required this.mot,
    required this.devoilee,
    required this.actif,
    required this.reduit,
    required this.fete,
    required this.reflet,
    required this.onDevoilee,
  });

  final int index;
  final String cle;
  final String mot;
  final bool devoilee;
  final bool actif;
  final bool reduit;
  final bool fete;

  /// Avancée du reflet qui passe sur le voile (null : aucun).
  final double? reflet;
  final VoidCallback onDevoilee;

  @override
  State<_CarteAGratter> createState() => _CarteAGratterState();
}

class _CarteAGratterState extends State<_CarteAGratter>
    with TickerProviderStateMixin {
  static const int _colonnes = 10;
  static const int _lignes = 17;

  final _Voile _voile = _Voile();
  late final AnimationController _effacement = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..addListener(_suivreEffacement);
  late final Ticker _ticker = createTicker(_tic);
  final math.Random _alea = math.Random();

  final List<bool> _cases = List<bool>.filled(_colonnes * _lignes, false);
  int _grattees = 0;
  int _palier = 0;
  Duration _precedent = Duration.zero;

  @override
  void initState() {
    super.initState();
    if (widget.devoilee) {
      _effacement.value = 1;
      _voile.efface = 1;
    }
  }

  ImageStream? _flux;
  late final ImageStreamListener _ecoute = ImageStreamListener(
    (info, _) {
      _VoileDessin.poser(info.image.clone());
      info.dispose();
      if (mounted) _voile.maj();
    },
    onError: (_, _) {}, // le voile peint reste en place
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final flux = const AssetImage(_feuille)
        .resolve(createLocalImageConfiguration(context));
    if (flux.key == _flux?.key) return;
    _flux?.removeListener(_ecoute);
    _flux = flux..addListener(_ecoute);
  }

  @override
  void didUpdateWidget(_CarteAGratter old) {
    super.didUpdateWidget(old);
    if (widget.devoilee && !old.devoilee && _effacement.value < 1) {
      if (widget.reduit) {
        _effacement.value = 1;
      } else {
        // La taille de la carte ne se lit qu'une fois la carte posée.
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted) _eclater();
        });
        _effacement.forward();
      }
    }
  }

  @override
  void dispose() {
    _flux?.removeListener(_ecoute);
    _ticker.dispose();
    _effacement.dispose();
    _voile.dispose();
    super.dispose();
  }

  void _suivreEffacement() {
    _voile.efface = _effacement.value;
    _voile.maj();
  }

  double get _part => _grattees / _cases.length;

  Size get _taille => context.size ?? Size.zero;

  double _rayon(Size s) => math.max(12.0, s.width * 0.14);

  void _debut(DragStartDetails d) {
    if (!widget.actif || widget.devoilee) return;
    if (widget.reduit) {
      widget.onDevoilee();
      return;
    }
    final s = _taille;
    if (s.isEmpty) return;
    final p = d.localPosition;
    _voile.traits.add([Offset(p.dx / s.width, p.dy / s.height)]);
    _marquer(p, p, s);
    _semer(p, 2);
    _voile.maj();
    _verifier();
  }

  void _suite(DragUpdateDetails d) {
    if (!widget.actif || widget.devoilee || widget.reduit) return;
    final s = _taille;
    if (s.isEmpty || _voile.traits.isEmpty) return;
    final dernier = _voile.traits.last.last;
    final a = Offset(dernier.dx * s.width, dernier.dy * s.height);
    final b = d.localPosition;
    _voile.traits.last.add(Offset(b.dx / s.width, b.dy / s.height));
    _marquer(a, b, s);
    _semer(b, 2);
    _voile.maj();
    _verifier();
  }

  /// Coche les cases de la grille couvertes par le trait de a à b.
  void _marquer(Offset a, Offset b, Size s) {
    final r = _rayon(s);
    final cw = s.width / _colonnes;
    final ch = s.height / _lignes;
    final pas = math.max(1, ((b - a).distance / (r * 0.5)).ceil());
    for (var k = 0; k <= pas; k++) {
      final p = Offset.lerp(a, b, k / pas)!;
      final c0 = ((p.dx - r) / cw).floor().clamp(0, _colonnes - 1);
      final c1 = ((p.dx + r) / cw).floor().clamp(0, _colonnes - 1);
      final l0 = ((p.dy - r) / ch).floor().clamp(0, _lignes - 1);
      final l1 = ((p.dy + r) / ch).floor().clamp(0, _lignes - 1);
      for (var l = l0; l <= l1; l++) {
        for (var c = c0; c <= c1; c++) {
          final i = l * _colonnes + c;
          if (_cases[i]) continue;
          final centre = Offset((c + 0.5) * cw, (l + 0.5) * ch);
          if ((centre - p).distance <= r) {
            _cases[i] = true;
            _grattees++;
          }
        }
      }
    }
  }

  void _verifier() {
    final palier = (_part * 10).floor();
    if (palier > _palier) {
      _palier = palier;
      HapticFeedback.selectionClick();
    }
    if (_part >= kGratterSeuil) widget.onDevoilee();
  }

  static const List<Color> _teintes = [
    Color(0xFFFFF0C2),
    Color(0xFFE4CE88),
    Color(0xFFC6A24E),
    Color(0xFFA9863A),
  ];

  /// Paillettes d'or arrachées par le doigt.
  void _semer(Offset p, int n) {
    if (widget.reduit) return;
    for (var k = 0; k < n; k++) {
      _voile.paillettes.add(
        _Paillette(
          p,
          Offset(
            (_alea.nextDouble() - 0.5) * 120,
            -40 - _alea.nextDouble() * 90,
          ),
          1.2 + _alea.nextDouble() * 1.8,
          _teintes[_alea.nextInt(_teintes.length)],
          _alea.nextDouble() * math.pi,
        ),
      );
    }
    if (_voile.paillettes.length > 90) {
      _voile.paillettes.removeRange(0, _voile.paillettes.length - 90);
    }
    if (!_ticker.isActive) {
      _precedent = Duration.zero;
      _ticker.start();
    }
  }

  /// Gerbe de paillettes quand le voile part d'un coup.
  void _eclater() {
    final s = _taille;
    if (s.isEmpty) return;
    for (var k = 0; k < 22; k++) {
      final a = _alea.nextDouble() * 2 * math.pi;
      final v = 60 + _alea.nextDouble() * 110;
      _voile.paillettes.add(
        _Paillette(
          Offset(
            s.width * (0.2 + _alea.nextDouble() * 0.6),
            s.height * (0.2 + _alea.nextDouble() * 0.6),
          ),
          Offset(math.cos(a), math.sin(a) - 0.6) * v,
          1.4 + _alea.nextDouble() * 2.2,
          _teintes[_alea.nextInt(_teintes.length)],
          a,
        ),
      );
    }
    if (!_ticker.isActive) {
      _precedent = Duration.zero;
      _ticker.start();
    }
  }

  void _tic(Duration ecoule) {
    final dt = ((ecoule - _precedent).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _precedent = ecoule;
    for (final p in _voile.paillettes) {
      p.age += dt;
      p.v = p.v + Offset(0, 320 * dt);
      p.p = p.p + p.v * dt;
      p.rotation += dt * 6;
    }
    _voile.paillettes.removeWhere((p) => p.age >= _Paillette.vie);
    _voile.maj();
    if (_voile.paillettes.isEmpty) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    final nom = _nomArcane(widget.cle);
    final rang = widget.index + 1;
    final duree = widget.reduit
        ? Duration.zero
        : const Duration(milliseconds: 500);
    return Semantics(
      container: true,
      button: !widget.devoilee,
      label: widget.devoilee
          ? 'Carte $rang : $nom. ${widget.mot}'
          : 'Carte $rang, sous son voile d’or',
      hint: widget.devoilee ? null : 'Touche deux fois pour la dévoiler',
      onTap: widget.devoilee || !widget.actif ? null : widget.onDevoilee,
      excludeSemantics: true,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          if (widget.actif && !widget.devoilee)
            _GrattageRecognizer:
                GestureRecognizerFactoryWithHandlers<_GrattageRecognizer>(
                  () => _GrattageRecognizer(debugOwner: this),
                  (r) => r
                    ..onStart = _debut
                    ..onUpdate = _suite,
                ),
        },
        child: AnimatedContainer(
          duration: duree,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: AuryelColors.gold.withValues(
                alpha: widget.devoilee ? 0.95 : 0.7,
              ),
              width: widget.devoilee ? 1.4 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color:
                    (widget.devoilee
                            ? const Color(0xFFFFC96B)
                            : AuryelColors.haloViolet)
                        .withValues(
                          alpha: widget.devoilee
                              ? (widget.fete ? 0.55 : 0.32)
                              : 0.6,
                        ),
                blurRadius: widget.devoilee ? 24 : 20,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/images/tarot/${widget.cle}.png',
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) =>
                      const Image(image: AssetImage(_dos), fit: BoxFit.cover),
                ),
                RepaintBoundary(
                  child: CustomPaint(
                    painter: _VoileDessin(_voile, widget.reflet),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Dessin du voile d'or
// -----------------------------------------------------------------------------

/// Nombre de fonds de voile gardés en cache (tests).
@visibleForTesting
int salleGratterFondsEnCache() => _VoileDessin._fonds.length;

class _VoileDessin extends CustomPainter {
  _VoileDessin(this.voile, this.reflet) : super(repaint: voile);

  final _Voile voile;
  final double? reflet;

  /// Le voile intact (guilloché, médaillon) ne dépend que de la taille :
  /// il est dessiné une fois puis rejoué. Le cache garde au plus
  /// [_fondsMax] tailles ; la plus ancienne est libérée au-delà.
  static final Map<Size, ui.Picture> _fonds = {};
  static const int _fondsMax = 4;

  static ui.Image? _or;

  /// La feuille d'or est arrivée : les voiles en cache sont à refaire.
  static void poser(ui.Image image) {
    for (final f in _fonds.values) {
      f.dispose();
    }
    _fonds.clear();
    _or?.dispose();
    _or = image;
  }

  static ui.Picture _fondSculpte(ui.Image or, Size size) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final w = size.width;
    final h = size.height;
    final zone = Offset.zero & size;
    canvas.clipRRect(RRect.fromRectAndRadius(zone, const Radius.circular(8)));
    canvas.drawImageRect(
      or,
      Rect.fromLTWH(0, 0, or.width.toDouble(), or.height.toDouble()),
      zone,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: 'À GRATTER',
        style: AuryelText.displaySerif(
          fontSize: (w * 0.11).clamp(9.0, 15.0),
          weight: 700,
          color: const Color(0xFFFFF0C2),
          letterSpacing: 1.6,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final plaque = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w / 2, h * 0.765),
        width: tp.width + 18,
        height: tp.height + 6,
      ),
      const Radius.circular(20),
    );
    canvas.drawRRect(plaque, Paint()..color = const Color(0xF01C0D4E));
    canvas.drawRRect(
      plaque,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFFF2CC72),
    );
    tp.paint(canvas, Offset((w - tp.width) / 2, h * 0.765 - tp.height / 2));
    return rec.endRecording();
  }

  static ui.Picture _fondPour(Size size) {
    final deja = _fonds.remove(size);
    if (deja != null) return _fonds[size] = deja;
    while (_fonds.length >= _fondsMax) {
      final ancienne = _fonds.keys.first;
      _fonds.remove(ancienne)!.dispose();
    }
    return _fonds[size] = _fond(size);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final e = voile.efface;
    final zone = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(zone, const Radius.circular(8));

    if (e < 1) {
      final t = Curves.easeIn.transform(e);
      canvas.saveLayer(
        zone.inflate(4),
        Paint()..color = Colors.white.withValues(alpha: 1 - t),
      );
      // Le voile se soulève un peu en partant.
      canvas.translate(size.width / 2, size.height / 2);
      canvas.scale(1 + 0.06 * t);
      canvas.translate(-size.width / 2, -size.height / 2 - 6 * t);
      canvas.drawPicture(_fondPour(size));

      final r = reflet;
      if (r != null) _reflet(canvas, size, rr, r);

      final rayon = math.max(12.0, size.width * 0.14);
      // Bord des zones grattées : l'or s'assombrit là où il est entamé.
      final bord = Paint()
        ..blendMode = BlendMode.srcATop
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2 * rayon + 4
        ..color = const Color(0xFF5A3F12).withValues(alpha: 0.55);
      final gomme = Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2 * rayon;
      for (final passe in [bord, gomme]) {
        for (final trait in voile.traits) {
          final points = [
            for (final p in trait)
              Offset(p.dx * size.width, p.dy * size.height),
          ];
          if (points.length == 1) {
            canvas.drawCircle(
              points.first,
              passe.strokeWidth / 2,
              Paint()
                ..blendMode = passe.blendMode
                ..color = passe.color,
            );
          } else {
            final chemin = Path()..moveTo(points.first.dx, points.first.dy);
            for (final p in points.skip(1)) {
              chemin.lineTo(p.dx, p.dy);
            }
            canvas.drawPath(chemin, passe);
          }
        }
      }
      canvas.restore();
    }

    // Éclair doré pendant que le voile part.
    if (e > 0 && e < 1) {
      final f = math.sin(e * math.pi);
      canvas.drawRRect(
        rr,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFF4D2).withValues(alpha: 0.55 * f),
              const Color(0xFFFFC96B).withValues(alpha: 0.2 * f),
              const Color(0x00FFC96B),
            ],
            stops: const [0, 0.5, 1],
          ).createShader(zone),
      );
    }

    // Paillettes.
    final p = Paint();
    for (final pa in voile.paillettes) {
      final vie = 1 - pa.age / _Paillette.vie;
      p.color = pa.teinte.withValues(alpha: vie.clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(pa.p.dx, pa.p.dy);
      canvas.rotate(pa.rotation);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: pa.taille * 1.6,
          height: pa.taille,
        ),
        p,
      );
      canvas.restore();
    }
  }

  void _reflet(Canvas canvas, Size size, RRect rr, double r) {
    final x = -size.width + r * 3 * size.width;
    final bande = Rect.fromLTWH(
      x,
      -size.height * 0.2,
      size.width,
      size.height * 1.4,
    );
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..blendMode = BlendMode.srcATop
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.7),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0.35, 0.5, 0.65],
        ).createShader(bande),
    );
    canvas.restore();
  }

  /// Le voile d'or intact : feuille métallique, guilloché en rosace, double
  /// filet gravé, médaillon à l'étoile et mention « à gratter ».
  static ui.Picture _fond(Size size) {
    final or = _or;
    if (or != null) return _fondSculpte(or, size);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final w = size.width;
    final h = size.height;
    final zone = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(zone, const Radius.circular(8));
    canvas.clipRRect(rr);

    // Feuille d'or.
    canvas.drawRect(
      zone,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF8A6A2A),
            Color(0xFFD9B865),
            Color(0xFFFFF0C2),
            Color(0xFFCFA650),
            Color(0xFF8C6A28),
            Color(0xFFE6C877),
            Color(0xFFA07A30),
          ],
          stops: [0, .18, .34, .5, .68, .86, 1],
        ).createShader(zone),
    );

    // Guilloché : anneaux ondulés autour du centre.
    final centre = Offset(w / 2, h / 2);
    final rMax = math.sqrt(w * w + h * h) / 2;
    final clair = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = const Color(0xFFFFF6DA).withValues(alpha: 0.22);
    final sombre = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = const Color(0xFF5A3F12).withValues(alpha: 0.2);
    var k = 0;
    for (var r = 6.0; r < rMax; r += 3.4, k++) {
      final chemin = Path();
      const n = 96;
      for (var j = 0; j <= n; j++) {
        final a = j * 2 * math.pi / n;
        final rr2 = r + 1.5 * math.sin(a * 12 + r * 0.15);
        final p = centre + Offset(math.cos(a), math.sin(a)) * rr2;
        j == 0 ? chemin.moveTo(p.dx, p.dy) : chemin.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(chemin, k.isEven ? clair : sombre);
    }

    // Vignettage des bords.
    canvas.drawRect(
      zone,
      Paint()
        ..shader = RadialGradient(
          radius: 0.85,
          colors: [
            const Color(0x00000000),
            const Color(0xFF3A2608).withValues(alpha: 0.35),
          ],
          stops: const [0.6, 1],
        ).createShader(zone),
    );

    // Double filet gravé.
    final filet = RRect.fromRectAndRadius(
      zone.deflate(5),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      filet.shift(const Offset(0.8, 0.8)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFFFF6DA).withValues(alpha: 0.6),
    );
    canvas.drawRRect(
      filet,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF6E531E).withValues(alpha: 0.85),
    );
    // Losanges aux coins.
    for (final c in [
      Offset(11, 11),
      Offset(w - 11, 11),
      Offset(11, h - 11),
      Offset(w - 11, h - 11),
    ]) {
      _losange(canvas, c, 3.2);
    }

    // Médaillon central à l'étoile.
    final m = Offset(w / 2, h * 0.44);
    final rm = w * 0.24;
    canvas.drawCircle(
      m,
      rm,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          colors: const [
            Color(0xFFFFF3CF),
            Color(0xFFD9B865),
            Color(0xFF9C7830),
          ],
        ).createShader(Rect.fromCircle(center: m, radius: rm)),
    );
    canvas.drawCircle(
      m.translate(0.8, 0.8),
      rm,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFFFFF6DA).withValues(alpha: 0.7),
    );
    canvas.drawCircle(
      m,
      rm,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF6E531E),
    );
    canvas.drawCircle(
      m,
      rm - 4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = const Color(0xFF6E531E).withValues(alpha: 0.6),
    );
    final etoile = _etoile(m, rm * 0.68, rm * 0.24, 8);
    canvas.drawPath(
      etoile.shift(const Offset(0.9, 0.9)),
      Paint()..color = const Color(0xFFFFF6DA).withValues(alpha: 0.75),
    );
    canvas.drawPath(
      etoile,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF8A6A2A), Color(0xFF5A3F12)],
        ).createShader(Rect.fromCircle(center: m, radius: rm)),
    );
    canvas.drawCircle(m, rm * 0.12, Paint()..color = const Color(0xFFFFF3CF));

    // « À GRATTER », gravé.
    final taille = (w * 0.105).clamp(8.5, 13.0);
    final tp = TextPainter(
      text: TextSpan(
        text: 'À GRATTER',
        style: AuryelText.displaySerif(
          fontSize: taille,
          weight: 700,
          color: const Color(0xFF5A3F12),
          letterSpacing: 1.6,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final o = Offset((w - tp.width) / 2, h * 0.73);
    final relief = TextPainter(
      text: TextSpan(
        text: 'À GRATTER',
        style: AuryelText.displaySerif(
          fontSize: taille,
          weight: 700,
          color: const Color(0xFFFFF6DA).withValues(alpha: 0.7),
          letterSpacing: 1.6,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    relief.paint(canvas, o.translate(0.8, 0.8));
    tp.paint(canvas, o);

    return rec.endRecording();
  }

  static void _losange(Canvas canvas, Offset c, double r) {
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r, c.dy)
      ..close();
    canvas.drawPath(p, Paint()..color = const Color(0xFF6E531E));
  }

  static Path _etoile(Offset c, double rExt, double rInt, int branches) {
    final p = Path();
    for (var i = 0; i < branches * 2; i++) {
      final r = i.isEven ? rExt : rInt;
      final a = -math.pi / 2 + i * math.pi / branches;
      final q = c + Offset(math.cos(a), math.sin(a)) * r;
      i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
    }
    return p..close();
  }

  @override
  bool shouldRepaint(_VoileDessin old) =>
      old.voile != voile || old.reflet != reflet;
}

/// Halo d'or et de violet derrière les trois cartes dévoilées.
class _LueurTable extends CustomPainter {
  const _LueurTable();

  @override
  void paint(Canvas canvas, Size size) {
    final zone = Offset.zero & size;
    canvas.drawOval(
      zone,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFC96B).withValues(alpha: 0.32),
            const Color(0xFF6A44D0).withValues(alpha: 0.22),
            const Color(0x006A44D0),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(zone),
    );
  }

  @override
  bool shouldRepaint(_LueurTable oldDelegate) => false;
}
