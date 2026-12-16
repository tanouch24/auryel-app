import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../api/rewards_api.dart';
import '../data/tarot_deck.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/salle_commun.dart';

const String _dos = 'assets/images/tarot_card_back.webp';

/// Proportions des images d'arcanes (215 × 379).
const double _ratio = 215 / 379;

/// Le coffre en 3D : des calques rendus au même cadrage, superposés.
String _calque(String nom) => 'assets/images/jeux/coffre-$nom.webp';
const int _poses = 12;
String _poseCouvercle(int i) =>
    _calque('couvercle-${i.toString().padLeft(2, '0')}');

String _nomArcane(String cle) =>
    kTarotMajorArcana
        .where((a) => a.key == cle)
        .map((a) => a.name)
        .firstOrNull ??
    '';

/// Le Coffre aux Arcanes (Salle du Tarot).
///
/// Trois coffres de bois et de laiton. Un toucher choisit un coffre : le
/// choix part au serveur (un seul choix, les autres touchers sont ignorés),
/// puis le coffre retenu par le serveur ouvre son couvercle dans une lueur
/// dorée et son arcane monte. Les deux autres s'ouvrent ensuite, estompés,
/// avec leur carte. Le message du coffre choisi s'affiche enfin.
///
/// Le coffre `k` contient `resultat['cartes'][k]`. Le coffre mis en avant
/// est toujours `resultat['choix']`, jamais le dernier toucher local.
class SalleCoffreScreen extends StatefulWidget {
  const SalleCoffreScreen({
    super.key,
    required this.onJouer,
    this.partieDuJour,
    this.dureeOuverture = const Duration(milliseconds: 3400),
  });

  final SalleJouer onJouer;
  final SalleJeu? partieDuJour;

  /// Durée totale de l'ouverture des trois coffres.
  final Duration dureeOuverture;

  @override
  State<SalleCoffreScreen> createState() => _SalleCoffreScreenState();
}

enum _Etape { pret, attente, ouverture, erreur, fait }

class _SalleCoffreScreenState extends State<SalleCoffreScreen>
    with TickerProviderStateMixin {
  late final AnimationController _ouverture = AnimationController(
    vsync: this,
    duration: widget.dureeOuverture,
  );

  /// Le coffre touché frémit pendant l'attente de la réponse.
  late final AnimationController _attente = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  _Etape _etape = _Etape.pret;
  bool _verrou = false;
  String? _erreur;

  /// Dernier coffre touché (pour « Réessayer » et le frémissement).
  int? _touche;

  /// Coffre choisi, d'après le serveur.
  int _choix = 0;
  List<String> _cartes = const [];
  String _message = '';
  int _gain = 0;
  int _bonusSerie = 0;

  @override
  void initState() {
    super.initState();
    final p = widget.partieDuJour;
    if (p != null && p.joue) {
      _poserResultat(p.resultat ?? const {}, gain: p.gain, bonusSerie: 0);
      _etape = _Etape.fait;
      _ouverture.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final nom in [_calque('face'), _calque('fond')]) {
      precacheImage(AssetImage(nom), context);
    }
    for (var i = 0; i <= _poses; i++) {
      precacheImage(AssetImage(_poseCouvercle(i)), context);
    }
  }

  @override
  void dispose() {
    _ouverture.dispose();
    _attente.dispose();
    super.dispose();
  }

  void _poserResultat(
    Map<String, dynamic> r, {
    required int gain,
    required int bonusSerie,
  }) {
    final cartes = r['cartes'];
    _cartes = cartes is List
        ? [for (final c in cartes.take(3)) '$c']
        : const <String>[];
    final c = r['choix'];
    final n = c is num ? c.toInt() : int.tryParse('$c');
    _choix = (n ?? _touche ?? 0).clamp(0, 2);
    _message = '${r['message'] ?? ''}';
    _gain = gain;
    _bonusSerie = bonusSerie;
  }

  String _carte(int i) => i < _cartes.length ? _cartes[i] : '';

  // ---------------------------------------------------------------------------
  // Partie
  // ---------------------------------------------------------------------------

  String _texteErreur(Object? e) {
    if (e is ApiException && e.statusCode == 503) {
      return "Les coffres se reposent un instant. Ils t'attendent.";
    }
    if (e is ApiException && e.statusCode >= 400) {
      return 'Les coffres ne peuvent pas s’ouvrir pour le moment. '
          'Réessaie un peu plus tard.';
    }
    return "Connexion perdue. Ton coffre t'attend, réessaie dans un instant.";
  }

  Future<void> _choisir(int i) async {
    if (_verrou || _etape == _Etape.ouverture || _etape == _Etape.fait) return;
    _verrou = true;
    HapticFeedback.mediumImpact();
    final reduit = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _touche = i;
      _etape = _Etape.attente;
      _erreur = null;
    });
    if (!reduit) _attente.repeat();

    SallePartie? partie;
    Object? echec;
    try {
      partie = await widget.onJouer('coffre', i);
    } catch (e) {
      echec = e;
    }
    if (!mounted) return;
    _attente
      ..stop()
      ..value = 0;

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
    _poserResultat(
      partie.resultat,
      gain: partie.gain,
      bonusSerie: partie.bonusSerie,
    );
    for (final c in _cartes) {
      precacheImage(
        AssetImage('assets/images/tarot/$c.png'),
        context,
        onError: (_, _) {},
      );
    }
    if (reduit || deja) {
      _ouverture.value = 1;
      setState(() => _etape = _Etape.fait);
      _annoncer();
      return;
    }
    setState(() => _etape = _Etape.ouverture);
    HapticFeedback.heavyImpact();
    await _ouverture.forward(from: 0).orCancel.catchError((Object _) {});
    if (!mounted) return;
    setState(() => _etape = _Etape.fait);
    _annoncer();
  }

  void _annoncer() {
    final nom = _nomArcane(_carte(_choix));
    SemanticsService.sendAnnouncement(
      View.of(context),
      [
        if (nom.isNotEmpty) 'Ton coffre révèle $nom',
        if (_gain > 0) '+${salleJetonsLibelle(_gain)}',
        _message,
      ].join('. '),
      TextDirection.ltr,
    ).catchError((Object _) {});
  }

  // ---------------------------------------------------------------------------
  // Écran
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final fait = _etape == _Etape.fait;
    final nom = _nomArcane(_carte(_choix));
    return SalleJeuCadre(
      titre: 'Le Coffre aux Arcanes',
      pied: _etape == _Etape.erreur
          ? AuryelGoldButton(
              key: const Key('coffre-erreur'),
              label: 'Réessayer',
              onTap: () => _choisir(_touche ?? 0),
            )
          : fait
          ? SalleSortie.dansLeSalon(
              context,
              'Mon arcane du jour : $nom. « $_message »',
            )
          : null,
      child: Column(
        children: [
          const SizedBox(height: 4),
          _chapeau(),
          const SizedBox(height: 18),
          _rangee(),
          const SizedBox(height: 18),
          if (_etape == _Etape.erreur && _erreur != null)
            _ErreurDouce(cle: 'coffre-erreur-message', texte: _erreur!),
          if (fait)
            SalleResultat(
              titre: nom.isEmpty ? null : nom,
              message: _message,
              gain: _gain,
              bonusSerie: _bonusSerie,
            ),
        ],
      ),
    );
  }

  Widget _chapeau() {
    final String texte;
    final String? sous;
    switch (_etape) {
      case _Etape.pret:
      case _Etape.erreur:
        texte = 'Choisis ton coffre';
        sous = 'Chacun garde un arcane.';
      case _Etape.attente:
        texte = 'La serrure cède…';
        sous = null;
      case _Etape.ouverture:
      case _Etape.fait:
        texte = 'Ton arcane du jour';
        sous = null;
    }
    return Semantics(
      liveRegion: true,
      child: Column(
        children: [
          Text(
            texte,
            textAlign: TextAlign.center,
            style: AuryelText.displaySerif(
              fontSize: 26,
              weight: 600,
              color: AuryelColors.goldLight,
            ),
          ),
          SizedBox(
            height: 26,
            child: sous == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      sous,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.bodySecondary(),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// Deux coffres devant, un au-dessus : ils sont grands sur un téléphone.
  Widget _rangee() {
    return LayoutBuilder(
      builder: (context, c) {
        const ecart = 8.0;
        final largeur = math.min(c.maxWidth, 420.0);
        final geo = _Geo((largeur - ecart) / 2);
        return SizedBox(
          width: largeur,
          child: Column(
            children: [
              _coffre(0, geo),
              const SizedBox(height: ecart),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _coffre(1, geo),
                  const SizedBox(width: ecart),
                  _coffre(2, geo),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _coffre(int i, _Geo geo) {
    final ouvert = _etape == _Etape.ouverture || _etape == _Etape.fait;
    final choisi = ouvert && i == _choix;
    final actif =
        !_verrou && (_etape == _Etape.pret || _etape == _Etape.erreur);
    final cle = _carte(i);
    final nom = _nomArcane(cle);
    return Semantics(
      key: Key('coffre-$i'),
      container: true,
      button: actif,
      label: ouvert
          ? 'Coffre ${i + 1}${choisi ? ', ton coffre' : ''} : $nom'
          : 'Coffre ${i + 1}, fermé',
      hint: actif ? 'Touche deux fois pour l’ouvrir' : null,
      onTap: actif ? () => _choisir(i) : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: actif ? () => _choisir(i) : null,
        child: AnimatedBuilder(
          animation: Listenable.merge([_ouverture, _attente]),
          builder: (context, _) {
            final v = _ouverture.value;
            // Le coffre choisi d'abord, les deux autres ensuite.
            final double couvercle;
            final double lueur;
            final double montee;
            if (!ouvert) {
              couvercle = 0;
              lueur = 0;
              montee = 0;
            } else if (i == _choix) {
              couvercle = const Interval(
                0,
                0.28,
                curve: Curves.easeOutBack,
              ).transform(v);
              lueur = const Interval(
                0.06,
                0.34,
                curve: Curves.easeOut,
              ).transform(v);
              montee = const Interval(
                0.16,
                0.48,
                curve: Curves.easeOutCubic,
              ).transform(v);
            } else {
              couvercle = const Interval(
                0.56,
                0.78,
                curve: Curves.easeOutCubic,
              ).transform(v);
              lueur =
                  0.35 *
                  const Interval(0.6, 0.84, curve: Curves.easeOut).transform(v);
              montee = const Interval(
                0.64,
                0.92,
                curve: Curves.easeOutCubic,
              ).transform(v);
            }
            final estompe = ouvert && i != _choix
                ? const Interval(0.5, 0.7).transform(v)
                : 0.0;
            final fremit = _etape == _Etape.attente && _touche == i
                ? math.sin(_attente.value * 2 * math.pi * 2) * 0.035
                : 0.0;
            final enAttente = _etape == _Etape.attente && _touche == i;
            final scene = _Scene(
              geo: geo,
              couvercle: couvercle.clamp(0.0, 1.08),
              lueur: lueur,
              temps: v,
              choisi: choisi,
              eveil: enAttente ? 1 : 0,
            );
            return Opacity(
              opacity: 1 - 0.5 * estompe,
              child: SizedBox(
                width: geo.cw,
                child: Column(
                  children: [
                    Transform.rotate(
                      angle: fremit,
                      alignment: Alignment.bottomCenter,
                      child: SizedBox(
                        width: geo.cw,
                        height: geo.hauteur,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _peint(scene, _Plan.arriere),
                            if (scene.couvercleDerriere) _couvercle(scene),
                            _image(geo, _calque('fond')),
                            _peint(scene, _Plan.dedans),
                            if (montee > 0 && cle.isNotEmpty)
                              Positioned.fill(
                                child: ClipRect(
                                  clipper: _JusquA(geo.basCorps),
                                  child: Stack(
                                    children: [
                                      Positioned(
                                        left: (geo.cw - geo.carteW) / 2,
                                        top:
                                            geo.carteHautDepart +
                                            (geo.carteHautFin -
                                                    geo.carteHautDepart) *
                                                montee,
                                        width: geo.carteW,
                                        height: geo.carteH,
                                        child: _Carte(
                                          cle: cle,
                                          eclat: choisi ? lueur : 0,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            _image(geo, _calque('face')),
                            if (!scene.couvercleDerriere) _couvercle(scene),
                            _peint(scene, _Plan.devant),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 22,
                      child: Opacity(
                        opacity: montee.clamp(0.0, 1.0),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            nom,
                            maxLines: 1,
                            style: AuryelText.displaySerif(
                              fontSize: 16,
                              weight: 600,
                              color: i == _choix
                                  ? AuryelColors.goldLight
                                  : AuryelColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

Widget _peint(_Scene s, _Plan plan) =>
    Positioned.fill(child: CustomPaint(painter: _CoffreDessin(s, plan)));

/// Un calque du coffre : toile de 2,5 × 3 demi-largeurs, le bord avant haut
/// du corps à 1,9 du haut.
Widget _image(_Geo g, String nom) {
  final u = g.w / 2;
  return Positioned(
    left: g.cx - 1.25 * u,
    top: g.haut - 1.9 * u,
    width: 2.5 * u,
    height: 3 * u,
    child: Image.asset(
      nom,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
    ),
  );
}

Widget _couvercle(_Scene s) => _image(s.geo, _poseCouvercle(s.pose));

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

/// La carte qui monte du coffre.
class _Carte extends StatelessWidget {
  const _Carte({required this.cle, required this.eclat});

  final String cle;
  final double eclat;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AuryelColors.gold.withValues(alpha: 0.85)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
          if (eclat > 0)
            BoxShadow(
              color: const Color(0xFFFFC96B).withValues(alpha: 0.5 * eclat),
              blurRadius: 22,
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Image.asset(
          'assets/images/tarot/$cle.png',
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) =>
              const Image(image: AssetImage(_dos), fit: BoxFit.cover),
        ),
      ),
    );
  }
}

/// Coupe ce qui descend sous le pied du coffre (la carte cachée dedans).
class _JusquA extends CustomClipper<Rect> {
  const _JusquA(this.bas);

  final double bas;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-40, -200, size.width + 40, bas);

  @override
  bool shouldReclip(_JusquA old) => old.bas != bas;
}

// -----------------------------------------------------------------------------
// Géométrie et dessin du coffre
// -----------------------------------------------------------------------------

/// Mesures d'un coffre pour une colonne de largeur [cw]. Le coffre est vu
/// de face, un peu d'en haut ; x vers la droite, y vers le haut, z vers le
/// fond.
class _Geo {
  _Geo(this.cw) : w = cw * 0.9, d = cw * 0.9 * 0.5, hc = cw * 0.9 * 0.5 {
    carteW = w * 0.62;
    carteH = carteW / _ratio;
    carteHautFin = 6;
    // La carte finie a son bas à mi-hauteur de la face avant.
    haut = carteHautFin + carteH - hc * _cosE * 0.42;
    carteHautDepart = haut + 4;
    basCorps = haut + hc * _cosE;
    hauteur = basCorps + 8;
  }

  static const double e = 22 * math.pi / 180;
  static final double _cosE = math.cos(e);
  static final double _sinE = math.sin(e);

  final double cw;

  /// Largeur, profondeur, hauteur du corps.
  final double w, d, hc;
  late final double carteW, carteH, carteHautFin, carteHautDepart;

  /// Ordonnée écran du bord avant haut du corps, du pied, de la colonne.
  late final double haut, basCorps, hauteur;

  double get cx => cw / 2;

  Offset p(double x, double y, double z) =>
      Offset(cx + x, haut - y * _cosE - z * _sinE);
}

/// État d'un coffre à un instant donné.
class _Scene {
  const _Scene({
    required this.geo,
    required this.couvercle,
    required this.lueur,
    required this.temps,
    required this.choisi,
    required this.eveil,
  });

  final _Geo geo;

  /// 0 : fermé ; 1 : grand ouvert (105°).
  final double couvercle;
  final double lueur;
  final double temps;
  final bool choisi;

  /// 1 : coffre touché, en attente (serrure qui luit).
  final double eveil;

  /// Image du couvercle la plus proche de son ouverture.
  int get pose => (couvercle * _poses).round().clamp(0, _poses);

  bool get couvercleDerriere => pose * 105 / _poses > 62;
}

/// Lumières : derrière le coffre, dans le coffre, devant lui.
enum _Plan { arriere, dedans, devant }

class _CoffreDessin extends CustomPainter {
  _CoffreDessin(this.s, this.plan);

  final _Scene s;
  final _Plan plan;

  static const _or = Color(0xFFFFC96B);
  static const _creme = Color(0xFFFFF4D2);

  _Geo get g => s.geo;

  @override
  void paint(Canvas canvas, Size size) {
    switch (plan) {
      case _Plan.arriere:
        _ombre(canvas);
        if (s.lueur > 0) _rayons(canvas);
      case _Plan.dedans:
        if (s.lueur > 0) {
          _interieur(canvas);
          _paillettes(canvas);
        }
      case _Plan.devant:
        _serrure(canvas);
        if (s.lueur > 0) _rebord(canvas);
    }
  }

  // ---------------------------------------------------------------- arrière

  void _ombre(Canvas canvas) {
    final c = Offset(g.cx, g.basCorps + 1);
    canvas.drawOval(
      Rect.fromCenter(center: c, width: g.w * 1.15, height: g.w * 0.2),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    if (s.eveil > 0 || s.choisi) {
      canvas.drawOval(
        Rect.fromCenter(center: c, width: g.w * 1.5, height: g.w * 0.34),
        Paint()
          ..shader =
              RadialGradient(
                colors: [
                  _or.withValues(alpha: s.choisi ? 0.35 : 0.25),
                  _or.withValues(alpha: 0),
                ],
              ).createShader(
                Rect.fromCenter(
                  center: c,
                  width: g.w * 1.5,
                  height: g.w * 0.34,
                ),
              ),
      );
    }
  }

  Offset get _bouche => g.p(0, 0, g.d / 2);

  void _rayons(Canvas canvas) {
    final o = _bouche;
    final l = s.lueur;
    // Halo.
    final r = g.w * 1.05;
    canvas.drawCircle(
      o.translate(0, -g.w * 0.25),
      r,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                _creme.withValues(alpha: 0.55 * l),
                _or.withValues(alpha: 0.28 * l),
                const Color(0xFF6A44D0).withValues(alpha: 0.12 * l),
                const Color(0x006A44D0),
              ],
              stops: const [0, 0.3, 0.65, 1],
            ).createShader(
              Rect.fromCircle(center: o.translate(0, -g.w * 0.25), radius: r),
            ),
    );
    // Rayons en éventail, qui tournent à peine.
    final long = g.w * 1.25;
    final derive = math.sin(s.temps * math.pi * 2) * 0.06;
    for (var k = 0; k < 7; k++) {
      final a = -math.pi / 2 + (k - 3) * 0.22 + derive * (k.isEven ? 1 : -1);
      final demi = 0.045 + 0.02 * ((k * 37) % 3);
      final p1 = o + Offset(math.cos(a - demi), math.sin(a - demi)) * long;
      final p2 = o + Offset(math.cos(a + demi), math.sin(a + demi)) * long;
      final rayon = Path()
        ..moveTo(o.dx - g.w * 0.08, o.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(o.dx + g.w * 0.08, o.dy)
        ..close();
      canvas.drawPath(
        rayon,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(
            colors: [
              _creme.withValues(alpha: 0.42 * l),
              _or.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: o, radius: long)),
      );
    }
  }

  /// La lumière qui monte du fond de l'ouverture.
  void _interieur(Canvas canvas) {
    final a = g.p(-g.w / 2 + 4, 0, 1);
    final c = g.p(g.w / 2 - 4, 0, g.d - 1);
    final zone = Rect.fromLTRB(a.dx, c.dy, c.dx, a.dy);
    canvas.drawRect(
      zone,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _or.withValues(alpha: 0.2 * s.lueur),
            _creme.withValues(alpha: 0.7 * s.lueur),
          ],
        ).createShader(zone),
    );
  }

  void _paillettes(Canvas canvas) {
    final o = _bouche;
    final p = Paint()..blendMode = BlendMode.plus;
    for (var k = 0; k < 9; k++) {
      final graine = (k * 0.6180339) % 1;
      final cycle = (s.temps * 1.6 + graine) % 1;
      final x =
          (graine - 0.5) * g.w * 0.9 + math.sin((cycle + k) * math.pi * 2) * 4;
      final y = -cycle * g.w * 1.1;
      final vie = math.sin(cycle * math.pi);
      final c = o + Offset(x, y);
      final r = (1.2 + 1.6 * ((k * 7) % 3) / 2) * vie;
      p.color = _creme.withValues(alpha: 0.9 * vie * s.lueur);
      _etincelle(canvas, c, r * 2.2, p);
    }
  }

  void _etincelle(Canvas canvas, Offset c, double r, Paint p) {
    final e = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(e, p);
  }

  // ---------------------------------------------------------------- couvercle

  /// Couvercle bombé, découpé en lattes ; il pivote autour de la charnière
  /// (arrière du corps). Seules les faces tournées vers nous sont peintes :
  /// le couvercle est convexe, l'ordre ne compte pas.
  /// La serrure luit quand on a touché le coffre.
  void _serrure(Canvas canvas) {
    final lueur = math.max(s.eveil, s.lueur);
    if (lueur <= 0) return;
    final c = Offset(g.cx, g.haut + g.w * 0.125);
    final r = g.w * 0.17;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: [
            _creme.withValues(alpha: 0.8 * lueur),
            _or.withValues(alpha: 0.4 * lueur),
            _or.withValues(alpha: 0),
          ],
          stops: const [0, 0.35, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  /// Lumière qui déborde du rebord avant de l'ouverture.
  void _rebord(Canvas canvas) {
    final a = g.p(-g.w / 2, 0, 0);
    final b = g.p(g.w / 2, 0, 0);
    final zone = Rect.fromLTRB(a.dx, a.dy - 10, b.dx, a.dy + 6);
    canvas.drawRect(
      zone,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _or.withValues(alpha: 0),
            _creme.withValues(alpha: 0.4 * s.lueur),
            _or.withValues(alpha: 0),
          ],
        ).createShader(zone),
    );
  }

  @override
  bool shouldRepaint(_CoffreDessin old) =>
      old.plan != plan ||
      old.s.couvercle != s.couvercle ||
      old.s.lueur != s.lueur ||
      old.s.temps != s.temps ||
      old.s.choisi != s.choisi ||
      old.s.eveil != s.eveil ||
      old.s.geo.cw != s.geo.cw;
}
