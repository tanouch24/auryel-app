import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../api/rewards_api.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/salle_commun.dart';

/// Les 12 signes dans l'ordre de la roue (slugs du serveur), leur nom et
/// leur symbole (variation « texte », jamais l'émoji).
const List<(String, String, String)> kRoueSignes = [
  ('belier', 'Bélier', '♈︎'),
  ('taureau', 'Taureau', '♉︎'),
  ('gemeaux', 'Gémeaux', '♊︎'),
  ('cancer', 'Cancer', '♋︎'),
  ('lion', 'Lion', '♌︎'),
  ('vierge', 'Vierge', '♍︎'),
  ('balance', 'Balance', '♎︎'),
  ('scorpion', 'Scorpion', '♏︎'),
  ('sagittaire', 'Sagittaire', '♐︎'),
  ('capricorne', 'Capricorne', '♑︎'),
  ('verseau', 'Verseau', '♒︎'),
  ('poissons', 'Poissons', '♓︎'),
];

/// La Roue du Zodiaque (Salle du Tarot).
///
/// Une grande roue de laiton à douze cases, cerclée d'ampoules, avec une
/// aiguille fixe en haut. On touche « Lancer la roue » : l'appel au serveur
/// part tout de suite et la roue tourne à vitesse constante (elle ne promet
/// rien). Quand le serveur a répondu, et au plus tôt après [dureeTour], elle
/// ralentit et s'arrête sur le signe reçu, puis le nom du signe et le
/// message du jour s'affichent.
///
/// [partieDuJour] déjà joué : le résultat du jour s'affiche directement,
/// sans appel. Mouvement réduit : aucune animation, résultat direct.
class SalleRoueScreen extends StatefulWidget {
  const SalleRoueScreen({
    super.key,
    required this.onJouer,
    this.partieDuJour,
    this.dureeTour = const Duration(milliseconds: 3600),
  });

  final SalleJouer onJouer;
  final SalleJeu? partieDuJour;

  /// Durée minimale d'un tour, du toucher à l'arrêt de la roue.
  final Duration dureeTour;

  @override
  State<SalleRoueScreen> createState() => _SalleRoueScreenState();
}

enum _Etape { pret, tour, erreur, fait }

/// Index du signe dans la roue, ou `null` s'il est inconnu.
int? _indexSigne(Object? slug) {
  for (var i = 0; i < kRoueSignes.length; i++) {
    if (kRoueSignes[i].$1 == slug) return i;
  }
  return null;
}

const double _secteur = 2 * math.pi / 12;

/// Angle de la roue qui place le signe [i] sous l'aiguille.
double _angleDuSigne(int i) => -i * _secteur;

/// L'état visuel de la roue, partagé avec le dessin (repeint à chaque image
/// sans reconstruire l'écran).
class _RoueScene extends ChangeNotifier {
  double angle = 0;
  double aiguille = 0;
  int feu = 0;
  bool enJeu = false;
  bool fete = false;
  int? gagnant;

  void maj() => notifyListeners();
}

class _SalleRoueScreenState extends State<SalleRoueScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tic);
  final _RoueScene _scene = _RoueScene();

  _Etape _etape = _Etape.pret;
  bool _verrou = false;
  String? _erreur;

  // Le résultat affiché (partie jouée ou partie du jour).
  String? _message;
  String? _nomSigne;
  int _gain = 0;
  int _bonusSerie = 0;

  // Mouvement.
  Duration _precedent = Duration.zero;
  double _vitesse = 0; // rad/s
  double _debutTour = 0; // s
  _Arrivee? _arrivee;
  Completer<void>? _finArrivee;
  double? _finFete;
  int _dernierPicot = 0;

  static const double _vitesseMax = 15; // ≈ 2,4 tours/s

  @override
  void initState() {
    super.initState();
    final p = widget.partieDuJour;
    if (p != null && p.joue) {
      final r = p.resultat ?? const {};
      _poserResultat(
        signe: r['signe'],
        message: '${r['message'] ?? ''}',
        gain: p.gain,
        bonusSerie: 0,
      );
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _poserResultat({
    required Object? signe,
    required String message,
    required int gain,
    required int bonusSerie,
  }) {
    final i = _indexSigne(signe);
    if (i != null) {
      _scene.angle = _angleDuSigne(i);
      _scene.gagnant = i;
    }
    _scene.aiguille = 0;
    _scene.enJeu = false;
    _nomSigne = i == null ? null : kRoueSignes[i].$2;
    _message = message;
    _gain = gain;
    _bonusSerie = bonusSerie;
    _etape = _Etape.fait;
  }

  // ---------------------------------------------------------------------------
  // Animation
  // ---------------------------------------------------------------------------

  void _tic(Duration ecoule) {
    final t = ecoule.inMicroseconds / 1e6;
    final dt = ((ecoule - _precedent).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _precedent = ecoule;
    final s = _scene;

    final arr = _arrivee;
    if (arr != null) {
      final u = ((t - arr.debut) / arr.duree).clamp(0.0, 1.0);
      final reste = 1 - u;
      s.angle = arr.depart + arr.distance * (1 - reste * reste * reste);
      _vitesse = 3 * arr.distance * reste * reste / arr.duree;
      if (u >= 1) {
        s.angle = arr.depart + arr.distance;
        _vitesse = 0;
        _arrivee = null;
        s.enJeu = false;
        _finArrivee?.complete();
        _finArrivee = null;
      }
    } else if (s.enJeu) {
      final montee = ((t - _debutTour) / 0.5).clamp(0.0, 1.0);
      _vitesse = _vitesseMax * Curves.easeIn.transform(montee);
      s.angle += _vitesse * dt;
    }

    // L'aiguille bute sur chaque picot qui passe puis revient.
    if (_vitesse > 0.01) {
      final p = ((s.angle - _secteur / 2) / _secteur);
      final picot = p.floor();
      final phase = p - picot;
      s.aiguille = phase > 0.78
          ? -0.3 * (phase - 0.78) / 0.22
          : -0.3 * math.exp(-phase * 12) * math.cos(phase * 28);
      if (picot != _dernierPicot) {
        _dernierPicot = picot;
        if (_vitesse < 5) HapticFeedback.selectionClick();
      }
      s.feu = (t * 11).floor();
    } else {
      s.aiguille = 0;
    }

    final fin = _finFete;
    if (fin != null) {
      s.feu = (t * 7).floor();
      if (t >= fin) {
        _finFete = null;
        s.fete = false;
      }
    }

    s.maj();
    if (!s.enJeu && _arrivee == null && _finFete == null) _ticker.stop();
  }

  void _demarrerTour() {
    _ticker.stop();
    _precedent = Duration.zero;
    _debutTour = 0;
    _vitesse = 0;
    _arrivee = null;
    _finFete = null;
    _scene
      ..enJeu = true
      ..fete = false
      ..gagnant = null;
    _dernierPicot = ((_scene.angle - _secteur / 2) / _secteur).floor();
    _ticker.start();
  }

  /// Ralentit la roue jusqu'à [cible] (modulo un tour), en [duree] s, en
  /// gardant la vitesse du moment. `null` : arrêt où elle tombe.
  Future<void> _ralentir(double? cible, double duree) {
    if (!_ticker.isActive) return Future.value();
    final t = _precedent.inMicroseconds / 1e6;
    final v = math.max(_vitesse, 4.0);
    final ideale = v * duree / 3;
    double distance;
    if (cible == null) {
      distance = ideale;
    } else {
      final tour = 2 * math.pi;
      final ecart = ((cible - _scene.angle) % tour + tour) % tour;
      final k = ((ideale - ecart) / tour).round();
      distance = ecart + tour * math.max(k, 0);
      if (distance < math.pi) distance += tour;
    }
    _arrivee = _Arrivee(
      debut: t,
      duree: duree,
      depart: _scene.angle,
      distance: distance,
    );
    final c = Completer<void>();
    _finArrivee = c;
    return c.future;
  }

  // ---------------------------------------------------------------------------
  // Partie
  // ---------------------------------------------------------------------------

  static const String _connexionPerdue =
      "Connexion perdue. Ta roue t'attend, réessaie dans un instant.";

  /// 503 : la roue se repose ; autre réponse du serveur (400, 429…) :
  /// message neutre ; sinon (pas de réponse) : connexion perdue.
  String _texteErreur(Object e) {
    if (e is ApiException && e.statusCode == 503) {
      return "La roue se repose un instant. Elle t'attend.";
    }
    if (e is ApiException && e.statusCode >= 400) {
      return 'La roue ne peut pas tourner pour le moment. '
          'Réessaie un peu plus tard.';
    }
    return _connexionPerdue;
  }

  Future<void> _lancer() async {
    if (_verrou || _etape == _Etape.fait) return;
    _verrou = true;
    HapticFeedback.mediumImpact();
    final reduit = MediaQuery.disableAnimationsOf(context);
    final ms = widget.dureeTour.inMilliseconds;
    setState(() {
      _etape = _Etape.tour;
      _erreur = null;
    });
    if (!reduit) _demarrerTour();
    final minuteur = reduit
        ? Future<void>.value()
        : Future<void>.delayed(Duration(milliseconds: (ms * 0.35).round()));

    SallePartie? partie;
    Object? echec;
    try {
      partie = await widget.onJouer('roue', null);
    } catch (e) {
      echec = e;
    }
    await minuteur;
    if (!mounted) return;

    if (echec is ApiException && echec.statusCode == 403) {
      _ticker.stop();
      if (ModalRoute.of(context)?.isCurrent ?? true) {
        Navigator.of(context).maybePop();
      }
      return;
    }

    if (partie == null) {
      if (!reduit) await _ralentir(null, 0.9);
      if (!mounted) return;
      setState(() {
        _etape = _Etape.erreur;
        _erreur = _texteErreur(echec ?? Exception());
        _verrou = false;
      });
      return;
    }

    final i = _indexSigne(partie.resultat['signe']);
    if (!reduit) {
      // Déjà jouée (reprise après coupure) : arrêt plus bref, sans fête.
      final duree = partie.dejaJoue ? 1.2 : ms * 0.65 / 1000;
      await _ralentir(i == null ? null : _angleDuSigne(i), duree);
      if (!mounted) return;
    }
    final fete = !reduit && !partie.dejaJoue && i != null;
    setState(() {
      _poserResultat(
        signe: partie!.resultat['signe'],
        message: '${partie.resultat['message'] ?? ''}',
        gain: partie.gain,
        bonusSerie: partie.bonusSerie,
      );
      _verrou = false;
    });
    if (fete) {
      HapticFeedback.heavyImpact();
      _scene.fete = true;
      _ticker.stop();
      _precedent = Duration.zero;
      _finFete = 1.4;
      _ticker.start();
    } else {
      _ticker.stop();
      _scene.maj();
    }
    _annoncer();
  }

  void _annoncer() {
    final morceaux = [
      ?_nomSigne,
      if (_gain > 0) '+${salleJetonsLibelle(_gain)}',
      ?_message,
    ];
    SemanticsService.sendAnnouncement(
      View.of(context),
      morceaux.join('. '),
      TextDirection.ltr,
    ).catchError((Object _) {});
  }

  // ---------------------------------------------------------------------------
  // Écran
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return SalleJeuCadre(
      titre: 'La Roue du Zodiaque',
      pied: _pied(),
      child: Column(
        children: [
          const SizedBox(height: 4),
          _chapeau(),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, c) {
              final largeur = math.min(c.maxWidth, 340.0);
              return Semantics(
                image: true,
                label: _nomSigne == null
                    ? 'La roue du zodiaque'
                    : 'La roue du zodiaque, arrêtée sur $_nomSigne',
                child: SizedBox(
                  key: const Key('roue-dessin'),
                  width: largeur,
                  height: largeur * 1.04,
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _RoueDessin(_scene)),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 18),
          if (_etape == _Etape.erreur && _erreur != null)
            _ErreurDouce(cle: 'roue-erreur-message', texte: _erreur!),
          if (_etape == _Etape.fait && _message != null)
            SalleResultat(
              titre: _nomSigne,
              message: _message!,
              gain: _gain,
              bonusSerie: _bonusSerie,
            ),
        ],
      ),
    );
  }

  Widget _chapeau() {
    final String texte;
    switch (_etape) {
      case _Etape.pret:
      case _Etape.erreur:
        texte =
            "Lance la roue : le ciel désigne le signe qui t'accompagne "
            "aujourd'hui.";
      case _Etape.tour:
        texte = 'La roue tourne…';
      case _Etape.fait:
        texte = 'Le signe qui veille sur toi aujourd’hui';
    }
    return Semantics(
      liveRegion: true,
      child: Text(
        texte,
        textAlign: TextAlign.center,
        style: AuryelText.bodySecondary(),
      ),
    );
  }

  Widget? _pied() {
    switch (_etape) {
      case _Etape.pret:
      case _Etape.tour:
        return AuryelGoldButton(
          key: const Key('roue-lancer'),
          label: _etape == _Etape.tour ? 'La roue tourne…' : 'Lancer la roue',
          enabled: _etape == _Etape.pret,
          onTap: _lancer,
        );
      case _Etape.erreur:
        return AuryelGoldButton(
          key: const Key('roue-erreur'),
          label: 'Réessayer',
          onTap: _lancer,
        );
      case _Etape.fait:
        final signe = _nomSigne;
        return SalleSortie.dansLeSalon(
          context,
          '${signe == null ? 'La roue m’a dit' : 'La roue s’est arrêtée sur $signe'}'
          ' : « $_message »',
        );
    }
  }
}

class _Arrivee {
  const _Arrivee({
    required this.debut,
    required this.duree,
    required this.depart,
    required this.distance,
  });

  final double debut;
  final double duree;
  final double depart;
  final double distance;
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
// Dessin
// -----------------------------------------------------------------------------

const List<String> _policesSymboles = [
  'AuryelZodiaque',
  'Noto Sans Symbols',
  'Noto Sans Symbols 2',
  'Apple Symbols',
  'Segoe UI Symbol',
];

class _RoueDessin extends CustomPainter {
  _RoueDessin(this.scene) : super(repaint: scene);

  final _RoueScene scene;

  static final Map<String, TextPainter> _glyphes = {};

  static TextPainter _glyphe(String g, double taille, bool vif) {
    final cle = '$g|${taille.toStringAsFixed(1)}|$vif';
    return _glyphes.putIfAbsent(cle, () {
      final tp = TextPainter(
        text: TextSpan(
          text: g,
          style: TextStyle(
            fontFamily: 'AuryelZodiaque',
            fontFamilyFallback: _policesSymboles,
            fontSize: taille,
            height: 1,
            color: vif ? const Color(0xFFFFF4D2) : AuryelColors.goldLight,
            shadows: [
              Shadow(
                color: const Color(0xFFFFB84D)
                    .withValues(alpha: vif ? 1 : 0.55),
                blurRadius: vif ? 14 : 7,
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      tp.layout();
      return tp;
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(size.width / 2, size.height - r);
    final rRoue = r * 0.84;

    // Halo violet et ombre portée.
    canvas.drawCircle(
      c,
      r * 0.98,
      Paint()
        ..color = const Color(0xFF6A44D0).withValues(alpha: 0.45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.12),
    );
    canvas.drawCircle(
      c.translate(0, r * 0.04),
      r * 0.97,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.6)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.05),
    );

    _cadre(canvas, c, r, rRoue);
    _ampoules(canvas, c, r * 0.915, r);

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(scene.angle);
    _roue(canvas, rRoue);
    canvas.restore();

    // Reflet fixe sur le verre de la roue.
    canvas.drawCircle(
      c,
      rRoue,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.45, -0.6),
          radius: 0.9,
          colors: [
            Colors.white.withValues(alpha: 0.10),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: rRoue)),
    );

    _moyeu(canvas, c, rRoue);
    _aiguille(canvas, c, r, rRoue);
  }

  void _cadre(Canvas canvas, Offset c, double r, double rRoue) {
    final ext = r * 0.985;
    final rect = Rect.fromCircle(center: c, radius: ext);
    canvas.drawCircle(
      c,
      ext,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xFFF6E3A6),
            Color(0xFFC6A24E),
            Color(0xFF8A6A2A),
            Color(0xFFC6A24E),
            Color(0xFFF6E3A6),
            Color(0xFF6E531E),
            Color(0xFFC6A24E),
            Color(0xFFF6E3A6),
          ],
          stops: [0, .14, .3, .45, .58, .74, .88, 1],
          transform: GradientRotation(-math.pi / 3),
        ).createShader(rect),
    );
    // Gorge sombre où courent les ampoules.
    final gorge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.075
      ..shader = RadialGradient(
        colors: const [Color(0xFF1C1146), Color(0xFF2A1A12), Color(0xFF1C1146)],
        stops: const [0.86, 0.92, 0.98],
      ).createShader(rect);
    canvas.drawCircle(c, r * 0.915, gorge);
    final filet = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFF5A4318);
    canvas.drawCircle(c, ext, filet);
    canvas.drawCircle(c, r * 0.955, filet);
    canvas.drawCircle(c, r * 0.875, filet);
    canvas.drawCircle(
      c,
      rRoue + 1.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFF3B2A10),
    );
  }

  void _ampoules(Canvas canvas, Offset c, double rayon, double r) {
    const n = 24;
    final douille = Paint()..color = const Color(0xFF3B2A10);
    final eteinte = Paint()..color = const Color(0xFF8A6A2A);
    final coeur = Paint()..color = const Color(0xFFFFF8DC);
    final fete = scene.fete;
    final halo = Paint()
      ..color = const Color(0xFFFFD27A).withValues(alpha: fete ? 0.95 : 0.78)
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        r * (fete ? 0.05 : 0.04),
      );
    final taille = r * 0.026;
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + (i + 0.5) * 2 * math.pi / n;
      final p = c + Offset(math.cos(a), math.sin(a)) * rayon;
      final bool allumee;
      if (fete) {
        allumee = (i + scene.feu).isEven;
      } else if (scene.enJeu) {
        allumee = (i - scene.feu) % 4 < 2;
      } else {
        allumee = i.isEven || scene.gagnant != null;
      }
      canvas.drawCircle(p, taille * 1.35, douille);
      if (allumee) {
        canvas.drawCircle(p, taille * 2.3, halo);
        canvas.drawCircle(p, taille, coeur);
      } else {
        canvas.drawCircle(p, taille, eteinte);
      }
    }
  }

  void _roue(Canvas canvas, double rr) {
    final disque = Rect.fromCircle(center: Offset.zero, radius: rr);
    for (var i = 0; i < 12; i++) {
      final debut = -math.pi / 2 + i * _secteur - _secteur / 2;
      final base = i.isEven ? const Color(0xFF3E2590) : const Color(0xFF1A1036);
      canvas.drawArc(
        disque,
        debut,
        _secteur,
        true,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFF120A22),
              base,
              Color.lerp(base, Colors.white, 0.06)!,
            ],
            stops: const [0.18, 0.78, 1],
          ).createShader(disque),
      );
      if (scene.gagnant == i && !scene.enJeu) {
        canvas.drawArc(
          disque,
          debut,
          _secteur,
          true,
          Paint()
            ..shader = RadialGradient(
              colors: [
                const Color(0xFFFFD27A).withValues(alpha: 0.0),
                const Color(0xFFFFD27A).withValues(alpha: 0.42),
              ],
              stops: const [0.25, 1],
            ).createShader(disque),
        );
      }
    }

    // Anneau intérieur et cercle des étoiles.
    final orFin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = AuryelColors.gold.withValues(alpha: 0.85);
    canvas.drawCircle(Offset.zero, rr * 0.5, orFin);
    canvas.drawCircle(Offset.zero, rr * 0.985, orFin..strokeWidth = 2);

    // Rayons dorés entre les cases et picots.
    final rayon = Paint()
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: const [Color(0xFF8A6A2A), Color(0xFFF6E3A6), Color(0xFF8A6A2A)],
      ).createShader(disque);
    final picot = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xFFFFF4D2), Color(0xFFC6A24E), Color(0xFF6E531E)],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: rr));
    for (var i = 0; i < 12; i++) {
      final a = -math.pi / 2 + i * _secteur + _secteur / 2;
      final u = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(u * rr * 0.27, u * rr * 0.985, rayon);
      canvas.drawCircle(
        u * rr * 0.93,
        rr * 0.03,
        Paint()..color = const Color(0xFF3B2A10),
      );
      canvas.drawCircle(
        u * rr * 0.93,
        rr * 0.022,
        Paint()..color = const Color(0xFFE4CE88),
      );
    }

    // Petites étoiles du cercle intérieur.
    for (var i = 0; i < 12; i++) {
      final a = -math.pi / 2 + i * _secteur;
      final p = Offset(math.cos(a), math.sin(a)) * rr * 0.39;
      _etoile(
        canvas,
        p,
        rr * (scene.gagnant == i && !scene.enJeu ? 0.05 : 0.032),
        picot,
      );
    }

    // Les symboles, debout quand leur case passe en haut.
    final taille = (rr * 0.2).roundToDouble();
    for (var i = 0; i < 12; i++) {
      final vif = scene.gagnant == i && !scene.enJeu;
      final tp = _glyphe(kRoueSignes[i].$3, taille, vif);
      canvas.save();
      canvas.rotate(i * _secteur);
      tp.paint(canvas, Offset(-tp.width / 2, -rr * 0.725 - tp.height / 2));
      canvas.restore();
    }

    // Étoile à huit branches autour du moyeu : on voit la roue tourner.
    final branche = Paint()..color = AuryelColors.gold.withValues(alpha: 0.9);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final u = Offset(math.cos(a), math.sin(a));
      final n = Offset(-u.dy, u.dx);
      final long = i.isEven ? rr * 0.36 : rr * 0.3;
      canvas.drawPath(
        Path()
          ..moveTo(
            (u * rr * 0.2 + n * rr * 0.035).dx,
            (u * rr * 0.2 + n * rr * 0.035).dy,
          )
          ..lineTo((u * long).dx, (u * long).dy)
          ..lineTo(
            (u * rr * 0.2 - n * rr * 0.035).dx,
            (u * rr * 0.2 - n * rr * 0.035).dy,
          )
          ..close(),
        branche,
      );
    }
  }

  void _etoile(Canvas canvas, Offset p, double t, Paint paint) {
    final path = Path();
    for (var k = 0; k < 8; k++) {
      final a = -math.pi / 2 + k * math.pi / 4;
      final l = k.isEven ? t : t * 0.38;
      final q = p + Offset(math.cos(a), math.sin(a)) * l;
      k == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    }
    canvas.drawPath(path..close(), paint);
  }

  void _moyeu(Canvas canvas, Offset c, double rr) {
    final rm = rr * 0.22;
    canvas.drawCircle(
      c.translate(0, rm * 0.12),
      rm * 1.05,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, rm * 0.25),
    );
    final rect = Rect.fromCircle(center: c, radius: rm);
    canvas.drawCircle(
      c,
      rm,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.45),
          colors: [
            Color(0xFFFFF4D2),
            Color(0xFFE4CE88),
            Color(0xFFC6A24E),
            Color(0xFF6E531E),
          ],
          stops: [0, 0.3, 0.65, 1],
        ).createShader(rect),
    );
    canvas.drawCircle(
      c,
      rm,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFF5A4318),
    );
    canvas.drawCircle(
      c,
      rm * 0.72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF8A6A2A),
    );
    // Pierre violette au centre.
    final rp = rm * 0.46;
    canvas.drawCircle(
      c,
      rp * 1.5,
      Paint()
        ..color = const Color(0xFF8E6BFF)
            .withValues(alpha: scene.fete ? 0.8 : 0.45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, rp * 0.8),
    );
    canvas.drawCircle(
      c,
      rp,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [
            Color(0xFFD9CCFF),
            Color(0xFF8E6BFF),
            Color(0xFF4A2E9A),
            Color(0xFF1C1146),
          ],
          stops: [0, 0.25, 0.7, 1],
        ).createShader(Rect.fromCircle(center: c, radius: rp)),
    );
    canvas.drawCircle(
      c.translate(-rp * 0.32, -rp * 0.36),
      rp * 0.2,
      Paint()..color = Colors.white.withValues(alpha: 0.8),
    );
  }

  void _aiguille(Canvas canvas, Offset c, double r, double rr) {
    final pivot = Offset(c.dx, c.dy - r * 0.955);
    final pointe = c.dy - rr * 0.83;
    final longueur = pointe - pivot.dy;
    final l = r * 0.085;
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(scene.aiguille);
    final corps = Path()
      ..moveTo(-l, 0)
      ..quadraticBezierTo(-l * 0.9, longueur * 0.45, 0, longueur)
      ..quadraticBezierTo(l * 0.9, longueur * 0.45, l, 0)
      ..arcToPoint(Offset(-l, 0), radius: Radius.circular(l), clockwise: false)
      ..close();
    canvas.drawShadow(corps, Colors.black, 4, false);
    canvas.drawPath(
      corps,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0xFF8A6A2A),
            Color(0xFFF6E3A6),
            Color(0xFFC6A24E),
            Color(0xFF6E531E),
          ],
          stops: [0, 0.4, 0.6, 1],
        ).createShader(Rect.fromLTRB(-l, -l, l, longueur)),
    );
    canvas.drawPath(
      corps,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF5A4318),
    );
    // Arête centrale.
    canvas.drawLine(
      Offset(0, l * 0.4),
      Offset(0, longueur * 0.86),
      Paint()
        ..strokeWidth = 1
        ..color = const Color(0xFFFFF4D2).withValues(alpha: 0.7),
    );
    // Rivet violet.
    canvas.drawCircle(
      Offset.zero,
      l * 0.5,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFFD9CCFF), Color(0xFF6A44D0), Color(0xFF1C1146)],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: l * 0.5)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RoueDessin old) => old.scene != scene;
}
