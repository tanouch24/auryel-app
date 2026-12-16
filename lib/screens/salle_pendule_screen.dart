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

  /// Images rendues en 3D : le portique et le cadran, puis le cristal.
  ui.Image? fond;
  ui.Image? cristal;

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
    _chargerImages();
    final p = widget.partieDuJour;
    if (p != null && p.joue) {
      final r = p.resultat ?? const {};
      _poserResultat(r, gain: p.gain, bonusSerie: 0);
    }
  }

  Future<void> _chargerImages() async {
    Future<ui.Image?> charger(String nom) async {
      try {
        final data = await rootBundle.load('assets/images/jeux/$nom.webp');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        return (await codec.getNextFrame()).image;
      } catch (_) {
        return null;
      }
    }

    final fond = await charger('pendule-fond');
    final cristal = await charger('pendule-cristal');
    if (!mounted) return;
    _scene
      ..fond = fond
      ..cristal = cristal
      ..maj();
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
    final qualite = Paint()..filterQuality = FilterQuality.medium;

    final fond = scene.fond;
    if (fond != null) {
      canvas.drawImageRect(
        fond,
        Rect.fromLTWH(0, 0, fond.width.toDouble(), fond.height.toDouble()),
        Offset.zero & size,
        qualite,
      );
    }
    _energies(canvas, pivot, s);

    final cristal = scene.cristal;
    if (cristal == null) return;
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(-scene.angle);
    // Lueur autour du cristal, plus forte à la réponse.
    canvas.drawCircle(
      Offset(0, 138 * s),
      (22 + 14 * scene.eclat) * s,
      Paint()
        ..color = const Color(0xFF8E6BFF)
            .withValues(alpha: 0.35 + 0.45 * scene.eclat)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 16 * s),
    );
    // L'image couvre 64 x 160 points sous le pivot.
    canvas.drawImageRect(
      cristal,
      Rect.fromLTWH(0, 0, cristal.width.toDouble(), cristal.height.toDouble()),
      Rect.fromLTWH(-32 * s, 0, 64 * s, 160 * s),
      qualite,
    );
    canvas.restore();
  }

  /// Les six énergies, gravées dans les quartiers du cadran.
  void _energies(Canvas canvas, Offset pivot, double s) {
    final taille = (10.8 * s).clamp(9.5, 13.0);
    for (var i = 0; i < kPenduleEnergies.length; i++) {
      final a = _angleEnergie(i);
      final centre = pivot + Offset(math.sin(a), math.cos(a)) * (185 * s);
      final vif = scene.gagnante == i && scene.eclat > 0;
      if (vif) {
        canvas.drawCircle(
          centre,
          28 * s,
          Paint()
            ..color = const Color(0xFFFFD27A)
                .withValues(alpha: 0.5 * scene.eclat)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 14 * s),
        );
      }
      final tp = _libelle(kPenduleEnergies[i].$2, taille, vif);
      canvas.save();
      // Aux deux bouts de l’arc, le mot rentre vers le milieu de sa case.
      final bout = i == 0 || i == kPenduleEnergies.length - 1;
      final mot = bout
          ? pivot + Offset(math.sin(a * 0.92), math.cos(a * 0.92)) * (187 * s)
          : centre;
      canvas.translate(mot.dx, mot.dy);
      canvas.rotate(-a);
      // Un mot long (« Renouveau ») rétrécit pour rester dans sa case.
      final large = 40 * s;
      if (tp.width > large) canvas.scale(large / tp.width);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PenduleDessin old) => old.scene != scene;
}
