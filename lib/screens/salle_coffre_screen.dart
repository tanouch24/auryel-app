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

  Widget _rangee() {
    return LayoutBuilder(
      builder: (context, c) {
        const ecart = 8.0;
        final largeur = math.min(c.maxWidth, 420.0);
        final cw = (largeur - 2 * ecart) / 3;
        final geo = _Geo(cw);
        return SizedBox(
          width: largeur,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: ecart),
                _coffre(i, geo),
              ],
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
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _CoffreDessin(scene, avant: false),
                              ),
                            ),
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
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _CoffreDessin(scene, avant: true),
                              ),
                            ),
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
  _Geo(this.cw)
    : w = cw * 0.9,
      d = cw * 0.9 * 0.5,
      hc = cw * 0.9 * 0.5,
      hk = cw * 0.9 * 0.26 {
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

  /// Largeur, profondeur, hauteur du corps, hauteur du couvercle.
  final double w, d, hc, hk;
  late final double carteW, carteH, carteHautFin, carteHautDepart;

  /// Ordonnée écran du bord avant haut du corps, du pied, de la colonne.
  late final double haut, basCorps, hauteur;

  double get cx => cw / 2;

  Offset p(double x, double y, double z) {
    final k = 1 - 0.12 * (z / d).clamp(-0.5, 2.5);
    return Offset(cx + x * k, haut - y * _cosE - z * _sinE);
  }

  Offset get vue => Offset(_sinE, -_cosE);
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

  double get angle => couvercle * 105 * math.pi / 180;
}

class _CoffreDessin extends CustomPainter {
  _CoffreDessin(this.s, {required this.avant});

  final _Scene s;

  /// Calque avant (face du coffre, couvercle fermé) ou arrière (ombre,
  /// intérieur, lueur, couvercle ouvert). La carte passe entre les deux.
  final bool avant;

  // Bois teinté violet, laiton.
  static const _boisClair = Color(0xFF6A4785);
  static const _bois = Color(0xFF4A2F5E);
  static const _boisSombre = Color(0xFF2E1D3D);
  static const _boisNoir = Color(0xFF1A1024);
  static const _laitonOmbre = Color(0xFF6E531E);
  static const _laiton = Color(0xFFC6A24E);
  static const _laitonClair = Color(0xFFF6E3A6);
  static const _or = Color(0xFFFFC96B);
  static const _creme = Color(0xFFFFF4D2);

  _Geo get g => s.geo;

  bool get _couvercleDerriere => s.angle > 62 * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    if (avant) {
      _face(canvas);
      if (!_couvercleDerriere) _couvercle(canvas);
      _serrure(canvas);
      if (s.lueur > 0) _rebord(canvas);
    } else {
      _ombre(canvas);
      if (s.lueur > 0) _rayons(canvas);
      if (_couvercleDerriere) _couvercle(canvas);
      _interieur(canvas);
      if (s.lueur > 0) _paillettes(canvas);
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

  void _interieur(Canvas canvas) {
    final w2 = g.w / 2 - 2;
    final a = g.p(-w2, 0, 1);
    final b = g.p(w2, 0, 1);
    final c = g.p(w2, 0, g.d - 1);
    final d = g.p(-w2, 0, g.d - 1);
    final bouche = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy)
      ..lineTo(d.dx, d.dy)
      ..close();
    final zone = bouche.getBounds();
    canvas.drawPath(bouche, Paint()..color = _boisNoir);
    // Paroi du fond, éclairée de l'intérieur.
    canvas.drawPath(
      bouche,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(_boisSombre, _or, 0.55 * s.lueur)!,
            Color.lerp(_boisNoir, _creme, 0.75 * s.lueur)!,
          ],
        ).createShader(zone),
    );
    // Rebord de laiton de l'ouverture.
    canvas.drawPath(
      bouche,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = _laiton,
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
  void _couvercle(Canvas canvas) {
    const n = 12;
    final a = s.angle;
    final ca = math.cos(a);
    final sa = math.sin(a);
    final d = g.d;
    final h = g.hk;

    // Profil (y, z) du couvercle fermé, de l'avant vers l'arrière.
    Offset tourne(double y, double z) =>
        Offset(y * ca + (d - z) * sa, d + y * sa - (d - z) * ca);
    Offset normale(double ny, double nz) =>
        Offset(ny * ca - nz * sa, ny * sa + nz * ca);

    final profil = <Offset>[
      for (var j = 0; j <= n; j++)
        Offset(
          h * math.sin(math.pi * j / n),
          d * (1 - math.cos(math.pi * j / n)) / 2,
        ),
    ];
    final vue = g.vue;
    const lumiere = Offset(0.8, -0.6);

    Path quad(Offset p0, Offset p1, double x0, double x1) {
      final a0 = g.p(x0, p0.dx, p0.dy);
      final a1 = g.p(x1, p0.dx, p0.dy);
      final b1 = g.p(x1, p1.dx, p1.dy);
      final b0 = g.p(x0, p1.dx, p1.dy);
      return Path()
        ..moveTo(a0.dx, a0.dy)
        ..lineTo(a1.dx, a1.dy)
        ..lineTo(b1.dx, b1.dy)
        ..lineTo(b0.dx, b0.dy)
        ..close();
    }

    final w2 = g.w / 2;

    // Dessous du couvercle (visible une fois ouvert).
    final nDessous = normale(-1, 0);
    if (nDessous.dx * vue.dx + nDessous.dy * vue.dy > 0) {
      final p0 = tourne(0, 0);
      final p1 = tourne(0, d);
      final dessous = quad(p0, p1, -w2, w2);
      final zone = dessous.getBounds();
      canvas.drawPath(
        dessous,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Color.lerp(_boisSombre, _or, 0.6 * s.lueur)!,
              Color.lerp(_boisNoir, _bois, 0.5 + 0.5 * s.lueur)!,
            ],
          ).createShader(zone),
      );
      // Velours violet bordé de laiton.
      final interieur = quad(
        Offset.lerp(p0, p1, 0.12)!,
        Offset.lerp(p0, p1, 0.88)!,
        -w2 * 0.84,
        w2 * 0.84,
      );
      canvas.drawPath(
        interieur,
        Paint()
          ..color = Color.lerp(
            const Color(0xFF2A1858),
            const Color(0xFF8E6BFF),
            0.35 * s.lueur,
          )!,
      );
      canvas.drawPath(
        interieur,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = _laiton.withValues(alpha: 0.8),
      );
      canvas.drawPath(
        dessous,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = _laitonOmbre,
      );
    }

    // Lattes du dessus.
    for (var j = 0; j < n; j++) {
      final q0 = profil[j];
      final q1 = profil[j + 1];
      final mid = Offset.lerp(q0, q1, 0.5)!;
      var ny = mid.dx - h * 0.1;
      var nz = mid.dy - d / 2;
      final l = math.sqrt(ny * ny + nz * nz);
      ny /= l;
      nz /= l;
      final nr = normale(ny, nz);
      if (nr.dx * vue.dx + nr.dy * vue.dy <= 0) continue;
      final p0 = tourne(q0.dx, q0.dy);
      final p1 = tourne(q1.dx, q1.dy);
      final eclaire =
          (0.45 + 0.55 * math.max(0, nr.dx * lumiere.dx + nr.dy * lumiere.dy))
              .clamp(0.0, 1.0);
      final bois = Color.lerp(_boisSombre, _boisClair, eclaire)!;
      final laiton = Color.lerp(_laitonOmbre, _laitonClair, eclaire)!;
      final bord = j == 0 || j == n - 1;
      canvas.drawPath(
        quad(p0, p1, -w2, w2),
        Paint()..color = bord ? laiton : bois,
      );
      if (!bord) {
        // Joints des lattes.
        if (j.isEven) {
          final a0 = g.p(-w2, p0.dx, p0.dy);
          final a1 = g.p(w2, p0.dx, p0.dy);
          canvas.drawLine(
            a0,
            a1,
            Paint()
              ..strokeWidth = 0.6
              ..color = _boisNoir.withValues(alpha: 0.6),
          );
        }
        // Sangles et embouts de laiton.
        for (final (x0, x1) in [
          (-w2, -w2 * 0.9),
          (-w2 * 0.62, -w2 * 0.46),
          (w2 * 0.46, w2 * 0.62),
          (w2 * 0.9, w2),
        ]) {
          canvas.drawPath(quad(p0, p1, x0, x1), Paint()..color = laiton);
        }
      }
    }
    // Rivets sur les sangles, sur la latte la plus tournée vers nous.
    var meilleure = -1.0;
    var jm = 1;
    for (var j = 1; j < n - 1; j++) {
      final mid = Offset.lerp(profil[j], profil[j + 1], 0.5)!;
      final nr = normale(mid.dx - h * 0.1, mid.dy - d / 2);
      final dot = nr.dx * vue.dx + nr.dy * vue.dy;
      if (dot > meilleure) {
        meilleure = dot;
        jm = j;
      }
    }
    final pm = tourne(profil[jm].dx, profil[jm].dy);
    for (final x in [-w2 * 0.54, w2 * 0.54]) {
      _rivet(canvas, g.p(x, pm.dx, pm.dy), g.w * 0.025);
    }
  }

  // ---------------------------------------------------------------- avant

  void _face(Canvas canvas) {
    final w2 = g.w / 2;
    final rect = Rect.fromLTRB(g.cx - w2, g.haut, g.cx + w2, g.basCorps);
    final rr = RRect.fromRectAndCorners(
      rect,
      bottomLeft: const Radius.circular(3),
      bottomRight: const Radius.circular(3),
    );
    // Bois.
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_boisClair, _bois, _boisSombre],
          stops: [0, 0.45, 1],
        ).createShader(rect),
    );
    // Planches et veinage.
    final joint = Paint()
      ..strokeWidth = 0.8
      ..color = _boisNoir.withValues(alpha: 0.7);
    final reflet = Paint()
      ..strokeWidth = 0.6
      ..color = _boisClair.withValues(alpha: 0.5);
    for (final f in [0.36, 0.68]) {
      final y = rect.top + rect.height * f;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), joint);
      canvas.drawLine(
        Offset(rect.left, y + 1),
        Offset(rect.right, y + 1),
        reflet,
      );
    }
    final veine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..color = _boisNoir.withValues(alpha: 0.35);
    for (var k = 0; k < 5; k++) {
      final y = rect.top + rect.height * (0.12 + k * 0.19);
      final chemin = Path()..moveTo(rect.left, y);
      for (var x = 0.0; x <= rect.width; x += 4) {
        chemin.lineTo(
          rect.left + x,
          y + math.sin(x / rect.width * math.pi * (2 + k % 2) + k) * 1.4,
        );
      }
      canvas.drawPath(chemin, veine);
    }

    // Bandeaux de laiton haut et bas.
    final bande = rect.height * 0.13;
    _laitonRect(
      canvas,
      Rect.fromLTRB(
        rect.left - 1,
        rect.top - 0.5,
        rect.right + 1,
        rect.top + bande,
      ),
    );
    _laitonRect(
      canvas,
      Rect.fromLTRB(
        rect.left - 1,
        rect.bottom - bande,
        rect.right + 1,
        rect.bottom,
      ),
    );
    // Sangles verticales, dans le prolongement de celles du couvercle.
    for (final (x0, x1) in [(-w2 * 0.62, -w2 * 0.46), (w2 * 0.46, w2 * 0.62)]) {
      _laitonRect(
        canvas,
        Rect.fromLTRB(g.cx + x0, rect.top, g.cx + x1, rect.bottom),
      );
    }
    // Équerres d'angle.
    final eq = g.w * 0.13;
    for (final (cx, cy, sx, sy) in [
      (rect.left, rect.top, 1.0, 1.0),
      (rect.right, rect.top, -1.0, 1.0),
      (rect.left, rect.bottom, 1.0, -1.0),
      (rect.right, rect.bottom, -1.0, -1.0),
    ]) {
      final equerre = Path()
        ..moveTo(cx, cy)
        ..lineTo(cx + sx * eq, cy)
        ..lineTo(cx + sx * eq, cy + sy * eq * 0.3)
        ..lineTo(cx + sx * eq * 0.3, cy + sy * eq * 0.3)
        ..lineTo(cx + sx * eq * 0.3, cy + sy * eq)
        ..lineTo(cx, cy + sy * eq)
        ..close();
      _laitonPath(canvas, equerre);
      _rivet(
        canvas,
        Offset(cx + sx * eq * 0.17, cy + sy * eq * 0.17),
        g.w * 0.022,
      );
    }
    // Rivets des bandeaux.
    for (final f in [0.2, 0.8]) {
      for (final y in [rect.top + bande / 2, rect.bottom - bande / 2]) {
        _rivet(canvas, Offset(rect.left + rect.width * f, y), g.w * 0.02);
      }
    }
    // Liseré sombre.
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _boisNoir,
    );
  }

  void _serrure(Canvas canvas) {
    final rw = g.w * 0.2;
    final rh = g.hc * _Geo._cosE * 0.5;
    final ouvert = s.couvercle > 0.02;
    final top = g.haut - (ouvert ? 0 : rh * 0.35);
    final r = Rect.fromLTWH(g.cx - rw / 2, top, rw, rh);
    final plaque = Path()
      ..moveTo(r.left, r.top)
      ..lineTo(r.right, r.top)
      ..lineTo(r.right, r.top + r.height * 0.62)
      ..quadraticBezierTo(r.right, r.bottom, r.center.dx, r.bottom)
      ..quadraticBezierTo(r.left, r.bottom, r.left, r.top + r.height * 0.62)
      ..close();
    canvas.drawPath(
      plaque.shift(const Offset(0, 1.5)),
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );
    _laitonPath(canvas, plaque);
    canvas.drawPath(
      plaque,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = _laitonOmbre,
    );
    // Trou de serrure, qui luit quand on a touché le coffre.
    final c = Offset(r.center.dx, r.top + r.height * 0.42);
    final rt = rw * 0.13;
    final trou = Path()
      ..addOval(Rect.fromCircle(center: c, radius: rt))
      ..moveTo(c.dx - rt * 0.55, c.dy)
      ..lineTo(c.dx - rt * 0.9, c.dy + rt * 2.6)
      ..lineTo(c.dx + rt * 0.9, c.dy + rt * 2.6)
      ..lineTo(c.dx + rt * 0.55, c.dy)
      ..close();
    final lueur = math.max(s.eveil, s.lueur);
    canvas.drawPath(
      trou,
      Paint()..color = Color.lerp(const Color(0xFF120A22), _or, lueur)!,
    );
    if (lueur > 0) {
      canvas.drawCircle(
        c.translate(0, rt),
        rw * 0.6,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader =
              RadialGradient(
                colors: [
                  _or.withValues(alpha: 0.5 * lueur),
                  _or.withValues(alpha: 0),
                ],
              ).createShader(
                Rect.fromCircle(center: c.translate(0, rt), radius: rw * 0.6),
              ),
      );
    }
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

  // ---------------------------------------------------------------- laiton

  void _laitonRect(Canvas canvas, Rect r) =>
      _laitonPath(canvas, Path()..addRect(r));

  void _laitonPath(Canvas canvas, Path p) {
    final zone = p.getBounds();
    canvas.drawPath(
      p,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_laitonClair, _laiton, _laitonOmbre, _laiton],
          stops: [0, 0.35, 0.7, 1],
        ).createShader(zone.inflate(2)),
    );
  }

  void _rivet(Canvas canvas, Offset c, double r) {
    canvas.drawCircle(
      c.translate(0.4, 0.6),
      r,
      Paint()..color = Colors.black.withValues(alpha: 0.4),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.4),
          colors: const [_creme, _laiton, _laitonOmbre],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_CoffreDessin old) =>
      old.avant != avant ||
      old.s.couvercle != s.couvercle ||
      old.s.lueur != s.lueur ||
      old.s.temps != s.temps ||
      old.s.choisi != s.choisi ||
      old.s.eveil != s.eveil ||
      old.s.geo.cw != s.geo.cw;
}
