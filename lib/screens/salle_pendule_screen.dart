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

/// Les trois questions possibles (`choix` envoyé au serveur, libellé).
const List<(String, String)> kPenduleDomaines = [
  ('amour', 'Amour'),
  ('travail', 'Travail'),
  ('toi', 'Toi'),
];

/// Les six énergies du cadran, de gauche à droite (clé serveur, libellé).
const List<(String, String)> kPenduleEnergies = [
  ('elan', 'Élan'),
  ('douceur', 'Douceur'),
  ('clarte', 'Clarté'),
  ('confiance', 'Confiance'),
  ('patience', 'Patience'),
  ('renouveau', 'Renouveau'),
];

/// Demi-ouverture du cadran (rad) : les énergies vont de -46° à +46°.
const double _ouverture = 46 * math.pi / 180;

double _angleEnergie(int i) =>
    -_ouverture + i * (2 * _ouverture / (kPenduleEnergies.length - 1));

int? _indexEnergie(Object? cle) {
  for (var i = 0; i < kPenduleEnergies.length; i++) {
    if (kPenduleEnergies[i].$1 == cle) return i;
  }
  return null;
}

/// Le Pendule (Salle du Tarot).
///
/// On choisit ce qui nous occupe (Amour, Travail, Toi), puis « Lancer le
/// pendule » : l'appel au serveur part tout de suite et le pendule de
/// cristal se balance, symétrique, au-dessus du cadran des six énergies (il
/// ne promet rien). Quand le serveur a répondu, et au plus tôt après
/// [dureeBalancement], ses oscillations s'amortissent et il s'immobilise
/// sur l'énergie reçue ; le titre et le message du jour s'affichent.
/// Jamais de « oui » ni de « non ».
///
/// [partieDuJour] déjà joué : le résultat du jour s'affiche directement,
/// sans appel. Mouvement réduit : aucune animation, résultat direct.
class SallePenduleScreen extends StatefulWidget {
  const SallePenduleScreen({
    super.key,
    required this.onJouer,
    this.partieDuJour,
    this.dureeBalancement = const Duration(milliseconds: 3200),
  });

  final SalleJouer onJouer;
  final SalleJeu? partieDuJour;

  /// Durée minimale d'un balancement, du toucher à l'arrêt du pendule.
  final Duration dureeBalancement;

  @override
  State<SallePenduleScreen> createState() => _SallePenduleScreenState();
}

enum _Etape { pret, balancement, erreur, fait }

class _PenduleScene extends ChangeNotifier {
  /// Angle du pendule (rad), 0 = vertical, positif vers la droite.
  double angle = 0;

  /// Éclat du cristal et de l'énergie choisie (0 → 1).
  double eclat = 0;
  int? gagnante;

  void maj() => notifyListeners();
}

class _SallePenduleScreenState extends State<SallePenduleScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tic);
  final _PenduleScene _scene = _PenduleScene();

  _Etape _etape = _Etape.pret;
  bool _verrou = false;
  String? _choix;
  String? _erreur;

  String? _titre;
  String? _message;
  int _gain = 0;
  int _bonusSerie = 0;

  // Mouvement : balancement libre puis ressort amorti vers la cible.
  Duration _precedent = Duration.zero;
  bool _libre = false;
  double _amplitude = 0;
  double _phase = 0;
  double? _cible;
  double _vitesse = 0;
  double _debutArrivee = 0;
  bool _rapide = false;
  Completer<void>? _finArrivee;
  double? _finEclat;

  static const double _pulsation = 2 * math.pi / 1.5; // une période ≈ 1,5 s
  static const double _amplitudeMax = 0.62; // ≈ 36°

  @override
  void initState() {
    super.initState();
    final p = widget.partieDuJour;
    if (p != null && p.joue) {
      final r = p.resultat ?? const {};
      _poserResultat(r, gain: p.gain, bonusSerie: 0);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _poserResultat(
    Map<String, dynamic> r, {
    required int gain,
    required int bonusSerie,
  }) {
    // Le domaine affiché est celui que le serveur a retenu.
    final domaine = r['domaine'];
    if (domaine is String && kPenduleDomaines.any((d) => d.$1 == domaine)) {
      _choix = domaine;
    }
    final i = _indexEnergie(r['energie']);
    _scene
      ..angle = i == null ? 0 : _angleEnergie(i)
      ..gagnante = i
      ..eclat = i == null ? 0 : 1;
    final titre = '${r['titre'] ?? ''}'.trim();
    _titre = titre.isEmpty ? null : titre;
    _message = '${r['message'] ?? ''}';
    _gain = gain;
    _bonusSerie = bonusSerie;
    _etape = _Etape.fait;
  }

  // ---------------------------------------------------------------------------
  // Animation
  // ---------------------------------------------------------------------------

  void _tic(Duration ecoule) {
    final t = ecoule.inMicroseconds / 1e6;
    var dt = ((ecoule - _precedent).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _precedent = ecoule;
    final s = _scene;

    if (_libre) {
      // Balancement symétrique autour de la verticale : l'amplitude monte
      // doucement, rien n'indique encore l'énergie.
      _amplitude = math.min(_amplitudeMax, _amplitude + dt * 0.9);
      _phase += _pulsation * dt;
      s.angle = _amplitude * math.sin(_phase);
      _vitesse = _amplitude * _pulsation * math.cos(_phase);
    } else if (_cible != null) {
      // Ressort amorti vers l'énergie reçue (pas fixes pour la stabilité).
      final cible = _cible!;
      const k = _pulsation * _pulsation;
      final duree = t - _debutArrivee;
      // Arrivée rapide (partie déjà jouée) : amortissement critique.
      final amorti = _rapide
          ? 2.2 * _pulsation + duree * 4
          : 2 * 0.42 * _pulsation + duree * 1.6;
      while (dt > 0) {
        final h = math.min(dt, 1 / 240);
        final acc = -k * (s.angle - cible) - amorti * _vitesse;
        _vitesse += acc * h;
        s.angle += _vitesse * h;
        dt -= h;
      }
      final pose = (s.angle - cible).abs() < 0.004 && _vitesse.abs() < 0.03;
      if (pose || duree > (_rapide ? 1.2 : 3.2)) {
        s.angle = cible;
        _vitesse = 0;
        _cible = null;
        _finArrivee?.complete();
        _finArrivee = null;
      }
    }

    final fin = _finEclat;
    if (fin != null) {
      s.eclat = ((t - (fin - 0.9)) / 0.9).clamp(0.0, 1.0);
      if (t >= fin) {
        s.eclat = 1;
        _finEclat = null;
      }
    }

    s.maj();
    if (!_libre && _cible == null && _finEclat == null) _ticker.stop();
  }

  void _demarrerBalancement() {
    _ticker.stop();
    _precedent = Duration.zero;
    _libre = true;
    _cible = null;
    _amplitude = 0.12;
    _phase = 0;
    _vitesse = 0;
    _finEclat = null;
    _scene
      ..angle = 0
      ..eclat = 0
      ..gagnante = null;
    _ticker.start();
  }

  /// Amortit le balancement jusqu'à [cible] (0 : verticale, sans énergie).
  Future<void> _arreter(double cible, {bool rapide = false}) {
    if (!_ticker.isActive) return Future.value();
    _rapide = rapide;
    _libre = false;
    _cible = cible;
    _debutArrivee = _precedent.inMicroseconds / 1e6;
    final c = Completer<void>();
    _finArrivee = c;
    return c.future;
  }

  // ---------------------------------------------------------------------------
  // Partie
  // ---------------------------------------------------------------------------

  static const String _connexionPerdue =
      "Connexion perdue. Ton pendule t'attend, réessaie dans un instant.";

  /// 503 : le pendule se repose ; autre réponse du serveur (400, 429…) :
  /// message neutre ; sinon (pas de réponse) : connexion perdue.
  String _texteErreur(Object? e) {
    if (e is ApiException && e.statusCode == 503) {
      return "Le pendule se repose un instant. Il t'attend.";
    }
    if (e is ApiException && e.statusCode >= 400) {
      return 'Le pendule ne peut pas se balancer pour le moment. '
          'Réessaie un peu plus tard.';
    }
    return _connexionPerdue;
  }

  void _choisir(String cle) {
    if (_verrou || _etape == _Etape.balancement || _etape == _Etape.fait) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _choix = cle);
  }

  Future<void> _lancer() async {
    final choix = _choix;
    if (choix == null || _verrou || _etape == _Etape.fait) return;
    _verrou = true;
    HapticFeedback.mediumImpact();
    final reduit = MediaQuery.disableAnimationsOf(context);
    final ms = widget.dureeBalancement.inMilliseconds;
    setState(() {
      _etape = _Etape.balancement;
      _erreur = null;
    });
    if (!reduit) _demarrerBalancement();
    final minuteur = reduit
        ? Future<void>.value()
        : Future<void>.delayed(Duration(milliseconds: (ms * 0.5).round()));

    SallePartie? partie;
    Object? echec;
    try {
      partie = await widget.onJouer('pendule', choix);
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
      if (!reduit) await _arreter(0);
      if (!mounted) return;
      setState(() {
        _etape = _Etape.erreur;
        _erreur = _texteErreur(echec);
        _verrou = false;
      });
      return;
    }

    final i = _indexEnergie(partie.resultat['energie']);
    if (!reduit) {
      await _arreter(i == null ? 0 : _angleEnergie(i), rapide: partie.dejaJoue);
      if (!mounted) return;
    }
    final eclat = !reduit && !partie.dejaJoue && i != null;
    setState(() {
      _poserResultat(
        partie!.resultat,
        gain: partie.gain,
        bonusSerie: partie.bonusSerie,
      );
      _verrou = false;
    });
    _ticker.stop();
    if (eclat) {
      HapticFeedback.heavyImpact();
      _scene.eclat = 0;
      _precedent = Duration.zero;
      _finEclat = 0.9;
      _ticker.start();
    } else {
      _scene.maj();
    }
    _annoncer();
  }

  void _annoncer() {
    final morceaux = [
      ?_titre,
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
    final fait = _etape == _Etape.fait;
    return SalleJeuCadre(
      titre: 'Le Pendule',
      pied: _pied(),
      child: Column(
        children: [
          const SizedBox(height: 4),
          _chapeau(),
          const SizedBox(height: 14),
          if (!fait) ...[_choixDomaines(), const SizedBox(height: 14)],
          LayoutBuilder(
            builder: (context, c) {
              final largeur = math.min(c.maxWidth, 340.0);
              final i = _scene.gagnante;
              return Semantics(
                image: true,
                label: fait && i != null
                    ? 'Le pendule, immobile sur '
                          '${kPenduleEnergies[i].$2}'
                    : 'Le pendule au-dessus du cadran des énergies',
                child: SizedBox(
                  key: const Key('pendule-dessin'),
                  width: largeur,
                  height: largeur * 0.8,
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _PenduleDessin(_scene)),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          if (_etape == _Etape.erreur && _erreur != null)
            _ErreurDouce(cle: 'pendule-erreur-message', texte: _erreur!),
          if (fait && _message != null)
            SalleResultat(
              titre: _titre,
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
        texte = _choix == null
            ? "Choisis ce qui t'occupe, puis laisse parler le pendule."
            : "Pense à ta question, puis lance le pendule.";
      case _Etape.balancement:
        texte = 'Le pendule cherche ton énergie…';
      case _Etape.fait:
        final d = kPenduleDomaines
            .where((e) => e.$1 == _choix)
            .map((e) => e.$2)
            .firstOrNull;
        texte = d == null
            ? 'L’énergie qui t’accompagne aujourd’hui'
            : 'Ton énergie du jour · $d';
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

  Widget _choixDomaines() {
    final actif = _etape == _Etape.pret || _etape == _Etape.erreur;
    return Row(
      children: [
        for (var k = 0; k < kPenduleDomaines.length; k++) ...[
          if (k > 0) const SizedBox(width: 10),
          Expanded(
            child: _Pastille(
              key: Key('pendule-${kPenduleDomaines[k].$1}'),
              libelle: kPenduleDomaines[k].$2,
              choisie: _choix == kPenduleDomaines[k].$1,
              actif: actif,
              onTap: () => _choisir(kPenduleDomaines[k].$1),
            ),
          ),
        ],
      ],
    );
  }

  Widget? _pied() {
    switch (_etape) {
      case _Etape.pret:
      case _Etape.balancement:
        final enCours = _etape == _Etape.balancement;
        return AuryelGoldButton(
          key: const Key('pendule-lancer'),
          label: enCours ? 'Le pendule se balance…' : 'Lancer le pendule',
          enabled: !enCours && _choix != null,
          onTap: _lancer,
        );
      case _Etape.erreur:
        return AuryelGoldButton(
          key: const Key('pendule-erreur'),
          label: 'Réessayer',
          enabled: _choix != null,
          onTap: _lancer,
        );
      case _Etape.fait:
        return SalleSortie.dansLeSalon(
          context,
          'Mon énergie du jour : ${_titre ?? 'le pendule'}. « $_message »',
        );
    }
  }
}

/// Une pastille de choix : laiton gravé, or plein quand elle est choisie.
class _Pastille extends StatelessWidget {
  const _Pastille({
    super.key,
    required this.libelle,
    required this.choisie,
    required this.actif,
    required this.onTap,
  });

  final String libelle;
  final bool choisie;
  final bool actif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rayon = BorderRadius.circular(22);
    return Semantics(
      button: true,
      selected: choisie,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        height: 46,
        decoration: BoxDecoration(
          borderRadius: rayon,
          gradient: choisie
              ? AuryelColors.goldMetalGradient
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AuryelColors.haloViolet.withValues(alpha: 0.45),
                    AuryelColors.surface.withValues(alpha: 0.85),
                  ],
                ),
          border: Border.all(
            color: choisie
                ? const Color(0x66FFF3D6)
                : AuryelColors.gold.withValues(alpha: 0.45),
            width: 1.2,
          ),
          boxShadow: choisie
              ? [
                  BoxShadow(
                    color: const Color(0xFFFFB84D).withValues(alpha: 0.35),
                    blurRadius: 18,
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: rayon,
            onTap: actif ? onTap : null,
            child: Center(
              child: Text(
                libelle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AuryelText.body(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: choisie
                      ? AuryelColors.backgroundDeep
                      : AuryelColors.goldLight,
                ),
              ),
            ),
          ),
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

// -----------------------------------------------------------------------------
// Dessin
// -----------------------------------------------------------------------------

class _PenduleDessin extends CustomPainter {
  _PenduleDessin(this.scene) : super(repaint: scene);

  final _PenduleScene scene;

  static final Map<String, TextPainter> _libelles = {};

  static TextPainter _libelle(String texte, double taille, bool vif) {
    final cle = '$texte|${taille.toStringAsFixed(1)}|$vif';
    return _libelles.putIfAbsent(cle, () {
      final tp = TextPainter(
        text: TextSpan(
          text: texte,
          style:
              AuryelText.displaySerif(
                fontSize: taille,
                weight: vif ? 700 : 600,
                color: vif ? const Color(0xFFFFF4D2) : AuryelColors.goldLight,
                height: 1,
              ).copyWith(
                shadows: vif
                    ? const [Shadow(color: Color(0xFFFFB84D), blurRadius: 12)]
                    : null,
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
    final s = size.width / 320;
    final pivot = Offset(size.width / 2, 26 * s);
    final rInt = 158 * s; // bord intérieur du cadran
    final rExt = 200 * s; // bord extérieur du cadran
    final rChaine = 112 * s; // bas de la chaîne
    final rPointe = 148 * s; // pointe du cristal

    _cadran(canvas, pivot, rInt, rExt, s);
    _potence(canvas, pivot, s);

    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(-scene.angle);
    _chaine(canvas, rChaine, s);
    _cristal(canvas, rChaine, rPointe, s);
    canvas.restore();

    // Rivet du pivot, au-dessus de la chaîne.
    canvas.drawCircle(
      pivot,
      7 * s,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFFFFF4D2), Color(0xFFC6A24E), Color(0xFF6E531E)],
        ).createShader(Rect.fromCircle(center: pivot, radius: 7 * s)),
    );
    canvas.drawCircle(pivot, 2.6 * s, Paint()..color = const Color(0xFF6A44D0));
  }

  /// Angle du pendule (0 = bas) vers un point du plan : x = sin, y = cos.
  Offset _point(Offset pivot, double a, double r) =>
      pivot + Offset(math.sin(a), math.cos(a)) * r;

  void _cadran(
    Canvas canvas,
    Offset pivot,
    double rInt,
    double rExt,
    double s,
  ) {
    final bord = _ouverture + 0.11;
    // Arc de laiton : du côté gauche (+bord) au côté droit (-bord).
    Path secteur(double r1, double r2) {
      final path = Path();
      const pas = 40;
      for (var k = 0; k <= pas; k++) {
        final a = bord - 2 * bord * k / pas;
        final p = _point(pivot, a, r2);
        k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      for (var k = pas; k >= 0; k--) {
        final a = bord - 2 * bord * k / pas;
        final p = _point(pivot, a, r1);
        path.lineTo(p.dx, p.dy);
      }
      return path..close();
    }

    final plaque = secteur(rInt, rExt);
    final zone = Rect.fromCircle(center: pivot, radius: rExt);

    // Halo violet sous le cadran.
    canvas.drawPath(
      plaque,
      Paint()
        ..color = const Color(0xFF6A44D0).withValues(alpha: 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 16 * s),
    );
    // Cadre de laiton puis fond nuit.
    canvas.drawPath(
      secteur(rInt - 5 * s, rExt + 5 * s),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF6E531E),
            Color(0xFFC6A24E),
            Color(0xFFF6E3A6),
            Color(0xFFC6A24E),
            Color(0xFF8A6A2A),
          ],
          stops: [0, .25, .5, .75, 1],
        ).createShader(zone),
    );
    canvas.drawPath(
      plaque,
      Paint()
        ..shader = RadialGradient(
          colors: const [
            Color(0xFF341F78),
            Color(0xFF1C1146),
            Color(0xFF120A22),
          ],
          stops: const [0.75, 0.88, 1],
        ).createShader(zone),
    );
    final filet = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = const Color(0xFF5A4318);
    canvas.drawPath(secteur(rInt - 5 * s, rExt + 5 * s), filet);
    canvas.drawPath(plaque, filet..color = const Color(0xFF8A6A2A));

    // Graduations fines.
    final grad = Paint()
      ..strokeWidth = 1
      ..color = AuryelColors.gold.withValues(alpha: 0.55);
    const n = 30;
    for (var k = 0; k <= n; k++) {
      final a = -bord + 2 * bord * k / n;
      final long = k % 5 == 0 ? 7 * s : 4 * s;
      canvas.drawLine(
        _point(pivot, a, rInt + 1),
        _point(pivot, a, rInt + 1 + long),
        grad,
      );
    }

    // Les six énergies, gravées le long de l'arc.
    final taille = (13.5 * s).clamp(11.0, 15.0);
    final rTexte = (rInt + rExt) / 2 + 3 * s;
    for (var i = 0; i < kPenduleEnergies.length; i++) {
      final a = _angleEnergie(i);
      final vif = scene.gagnante == i && scene.eclat > 0;
      if (vif) {
        final centre = _point(pivot, a, rTexte);
        canvas.drawCircle(
          centre,
          26 * s,
          Paint()
            ..color = const Color(0xFFFFD27A)
                .withValues(alpha: 0.38 * scene.eclat)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 14 * s),
        );
      }
      final tp = _libelle(kPenduleEnergies[i].$2, taille, vif);
      // Repère : le point d'or sur le bord intérieur.
      canvas.drawCircle(
        _point(pivot, a, rInt + 12 * s),
        (vif ? 3.2 : 2.2) * s,
        Paint()..color = vif ? const Color(0xFFFFF4D2) : AuryelColors.gold,
      );
      canvas.save();
      final centre = _point(pivot, a, rTexte + 4 * s);
      canvas.translate(centre.dx, centre.dy);
      canvas.rotate(-a);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  void _potence(Canvas canvas, Offset pivot, double s) {
    // Barre de laiton horizontale qui tient le pendule.
    final barre = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: pivot.translate(0, -12 * s),
        width: 120 * s,
        height: 9 * s,
      ),
      Radius.circular(4.5 * s),
    );
    canvas.drawRRect(
      barre.shift(Offset(0, 3 * s)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * s),
    );
    canvas.drawRRect(
      barre,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF6E3A6), Color(0xFFC6A24E), Color(0xFF6E531E)],
        ).createShader(barre.outerRect),
    );
    for (final dx in [-56.0, 56.0]) {
      final bout = pivot.translate(dx * s, -12 * s);
      canvas.drawCircle(
        bout,
        6 * s,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.3, -0.4),
            colors: [Color(0xFFD9CCFF), Color(0xFF6A44D0), Color(0xFF1C1146)],
          ).createShader(Rect.fromCircle(center: bout, radius: 6 * s)),
      );
    }
    // Attache entre la barre et le pivot.
    canvas.drawRect(
      Rect.fromCenter(
        center: pivot.translate(0, -6 * s),
        width: 4 * s,
        height: 12 * s,
      ),
      Paint()..color = const Color(0xFF8A6A2A),
    );
  }

  void _chaine(Canvas canvas, double longueur, double s) {
    final maillon = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * s
      ..shader = const LinearGradient(
        colors: [Color(0xFF8A6A2A), Color(0xFFF6E3A6), Color(0xFF8A6A2A)],
      ).createShader(Rect.fromLTWH(-4 * s, 0, 8 * s, longueur));
    final pas = 7.5 * s;
    var y = 6 * s;
    var k = 0;
    while (y < longueur - 2 * s) {
      final centre = Offset(0, y + pas / 2);
      final r = k.isEven
          ? Rect.fromCenter(center: centre, width: 5.2 * s, height: pas + 2 * s)
          : Rect.fromCenter(
              center: centre,
              width: 1.8 * s,
              height: pas + 2 * s,
            );
      canvas.drawOval(r, maillon);
      y += pas;
      k++;
    }
  }

  void _cristal(Canvas canvas, double haut, double pointe, double s) {
    final eclat = scene.eclat;
    // Bélière d'or.
    final beliere = Rect.fromCenter(
      center: Offset(0, haut + 2 * s),
      width: 9 * s,
      height: 7 * s,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(beliere, Radius.circular(2.5 * s)),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF8A6A2A), Color(0xFFF6E3A6), Color(0xFF8A6A2A)],
        ).createShader(beliere),
    );

    final h0 = haut + 5 * s; // haut du cristal
    final h1 = haut + 13 * s; // épaules
    final w = 11 * s;

    // Lueur.
    canvas.drawCircle(
      Offset(0, (h1 + pointe) / 2),
      (20 + 10 * eclat) * s,
      Paint()
        ..color = const Color(0xFF8E6BFF).withValues(alpha: 0.35 + 0.4 * eclat)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, (14 + 8 * eclat) * s),
    );

    final gauche = Path()
      ..moveTo(-w * 0.45, h0)
      ..lineTo(-w, h1)
      ..lineTo(0, pointe)
      ..lineTo(0, h0)
      ..close();
    final droite = Path()
      ..moveTo(w * 0.45, h0)
      ..lineTo(w, h1)
      ..lineTo(0, pointe)
      ..lineTo(0, h0)
      ..close();
    final dessus = Path()
      ..moveTo(-w * 0.45, h0)
      ..lineTo(w * 0.45, h0)
      ..lineTo(w, h1)
      ..lineTo(0, h1 + 3 * s)
      ..lineTo(-w, h1)
      ..close();
    final zone = Rect.fromLTRB(-w, h0, w, pointe);
    canvas.drawPath(
      gauche,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFB79CFF), Color(0xFF6A44D0), Color(0xFF2A1858)],
        ).createShader(zone),
    );
    canvas.drawPath(
      droite,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF8E6BFF), Color(0xFF4A2E9A), Color(0xFF1C1146)],
        ).createShader(zone),
    );
    canvas.drawPath(
      dessus,
      Paint()..color = const Color(0xFFD9CCFF).withValues(alpha: 0.85),
    );
    final arete = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = const Color(0xFFF1EBFF).withValues(alpha: 0.7);
    canvas.drawLine(Offset(0, h1 + 3 * s), Offset(0, pointe), arete);
    canvas.drawLine(Offset(-w, h1), Offset(0, h1 + 3 * s), arete);
    canvas.drawLine(Offset(w, h1), Offset(0, h1 + 3 * s), arete);
    canvas.drawPath(
      Path()
        ..moveTo(-w * 0.45, h0)
        ..lineTo(-w, h1)
        ..lineTo(0, pointe)
        ..lineTo(w, h1)
        ..lineTo(w * 0.45, h0)
        ..close(),
      arete..color = const Color(0xFF2A1858),
    );
    // Étincelle au bout.
    final p = Offset(0, pointe);
    final etincelle = Paint()
      ..color = const Color(0xFFFFF4D2).withValues(alpha: 0.5 + 0.5 * eclat);
    canvas.drawCircle(p, (1.8 + 1.5 * eclat) * s, etincelle);
    canvas.drawCircle(
      Offset(-w * 0.35, h1 + 2 * s),
      1.6 * s,
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(_PenduleDessin old) => old.scene != scene;
}
