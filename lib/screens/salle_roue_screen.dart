import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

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

  /// Images de la roue en relief (rendus 3D) : cadre, disque, moyeu, aiguille.
  final Map<String, ui.Image> images = {};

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
    _chargerImages();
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

  Future<void> _chargerImages() async {
    for (final nom in const ['cadre', 'disque', 'moyeu', 'aiguille']) {
      try {
        final data = await rootBundle.load('assets/images/jeux/roue-$nom.webp');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        if (!mounted) {
          image.dispose();
          return;
        }
        _scene.images[nom] = image;
        _scene.maj();
      } catch (_) {
        // Image absente : la roue reste vide, le tirage fonctionne quand même.
      }
    }
  }

  @override
  void dispose() {
    for (final image in _scene.images.values) {
      image.dispose();
    }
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
            builder: (context, c) => TweenAnimationBuilder<double>(
              // Au résultat, la roue se resserre pour que le signe, le message
              // et le gain tiennent au-dessus des boutons.
              tween: Tween(
                end: math.min(
                  c.maxWidth,
                  _etape == _Etape.fait ? 236.0 : 340.0,
                ),
              ),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 500),
              curve: Curves.easeInOutCubic,
              builder: (context, largeur, _) => Semantics(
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
              ),
            ),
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

class _RoueDessin extends CustomPainter {
  _RoueDessin(this.scene) : super(repaint: scene);

  final _RoueScene scene;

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

    // Les images sont rendues pour une roue de 340 de large (r = 170).
    final u = r / 170;
    _calque(
      canvas,
      'cadre',
      Rect.fromLTWH(c.dx - r, c.dy - 184 * u, 340 * u, 354 * u),
    );
    _ampoules(canvas, c, r * 0.915, r);

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(scene.angle);
    _calque(
      canvas,
      'disque',
      Rect.fromCircle(center: Offset.zero, radius: 144 * u),
    );
    _caseGagnante(canvas, rRoue);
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
            Colors.white.withValues(alpha: 0.08),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: rRoue)),
    );

    _calque(canvas, 'moyeu', Rect.fromCircle(center: c, radius: 40 * u));
    _aiguille(canvas, c, r, rRoue);
  }

  void _calque(Canvas canvas, String nom, Rect dans) {
    final image = scene.images[nom];
    if (image == null) return;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      dans,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  void _caseGagnante(Canvas canvas, double rr) {
    final i = scene.gagnant;
    if (i == null || scene.enJeu) return;
    final disque = Rect.fromCircle(center: Offset.zero, radius: rr);
    final debut = -math.pi / 2 + i * _secteur - _secteur / 2;
    canvas.drawArc(
      disque,
      debut,
      _secteur,
      true,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFD27A).withValues(alpha: 0.0),
            const Color(0xFFFFD27A).withValues(alpha: 0.4),
          ],
          stops: const [0.25, 1],
        ).createShader(disque),
    );
    canvas.drawArc(
      disque,
      debut,
      _secteur,
      true,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFFFFE7A8),
    );
  }

  void _ampoules(Canvas canvas, Offset c, double rayon, double r) {
    const n = 24;
    // L'ampoule est déjà dans l'image : on l'assombrit ou on l'allume.
    final eteinte = Paint()
      ..color = const Color(0xFF160B06).withValues(alpha: 0.62);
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
      if (allumee) {
        canvas.drawCircle(p, taille * 2.0, halo);
        canvas.drawCircle(p, taille * 0.8, coeur);
      } else {
        canvas.drawCircle(p, taille * 1.05, eteinte);
      }
    }
  }

  void _aiguille(Canvas canvas, Offset c, double r, double rr) {
    final u = r / 170;
    canvas.save();
    canvas.translate(c.dx, c.dy - r * 0.955);
    canvas.rotate(scene.aiguille);
    _calque(
      canvas,
      'aiguille',
      Rect.fromLTWH(-18 * u, -16 * u, 36 * u, 68 * u),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RoueDessin old) => old.scene != scene;
}
