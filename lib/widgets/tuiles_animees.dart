// Fonds animés des vignettes de l'Accueil (19/11/2026, Nathanyel : « une
// vraie animation couleur ») et pastille « Dispo ».
//
// - Ciel du jour : nébuleuse violette en boucle (vidéo Pexels, licence
//   gratuite, recadrée et allégée : assets/videos/accueil/ciel.mp4).
// - Carte du jour : une vraie carte du tarot qui flotte et scintille.
// - Oui / Non : une carte qui se retourne, OUI puis NON.
//
// En test (FLUTTER_TEST), aucune animation infinie ni vidéo : l'image fixe
// suffit et `pumpAndSettle` reste possible.

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../theme/auryel_theme.dart';

bool get _enTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

/// Animations coupées : tests, ou « réduire les animations » du téléphone.
bool animationsCoupees(BuildContext context) =>
    _enTest || MediaQuery.maybeDisableAnimationsOf(context) == true;

/// Fond dégradé violet commun (aussi affiché tant que la vidéo charge).
const BoxDecoration _fondViolet = BoxDecoration(
  gradient: RadialGradient(
    center: Alignment(0, -0.2),
    radius: 1.1,
    colors: [Color(0xFF5B2A86), Color(0xFF241338), Color(0xFF0E0A1A)],
  ),
);

/// Vidéo muette en boucle, mise en pause quand l'appli passe en arrière-plan.
class VideoBoucle extends StatefulWidget {
  const VideoBoucle({super.key, required this.asset});

  final String asset;

  @override
  State<VideoBoucle> createState() => _VideoBoucleState();
}

class _VideoBoucleState extends State<VideoBoucle> with WidgetsBindingObserver {
  VideoPlayerController? _controleur;
  bool _libere = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!_enTest) unawaited(_demarrer());
  }

  Future<void> _demarrer() async {
    final c = VideoPlayerController.asset(
      widget.asset,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controleur = c;
    try {
      await c.initialize();
      await c.setLooping(true);
      await c.setVolume(0);
      if (_libere) return;
      await c.play();
      if (mounted) setState(() {});
    } catch (_) {
      // Pas de lecteur (web, panne) : le dégradé reste affiché.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controleur;
    if (c == null || !c.value.isInitialized) return;
    if (state == AppLifecycleState.resumed) {
      unawaited(c.play());
    } else {
      unawaited(c.pause());
    }
  }

  @override
  void dispose() {
    _libere = true;
    WidgetsBinding.instance.removeObserver(this);
    final c = _controleur;
    _controleur = null;
    if (c != null) {
      unawaited(() async {
        try {
          await c.pause();
          await c.dispose();
        } catch (_) {}
      }());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controleur;
    final pret = c != null && c.value.isInitialized;
    return DecoratedBox(
      decoration: _fondViolet,
      child: pret
          ? FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: c.value.size.width,
                height: c.value.size.height,
                child: VideoPlayer(c),
              ),
            )
          : const SizedBox.expand(),
    );
  }
}

/// Vraie carte du tarot qui flotte doucement, halo doré.
class CarteFlottante extends StatefulWidget {
  const CarteFlottante({
    super.key,
    this.image = 'assets/images/tarot/l_etoile.png',
  });

  final String image;

  @override
  State<CarteFlottante> createState() => _CarteFlottanteState();
}

class _CarteFlottanteState extends State<CarteFlottante>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (animationsCoupees(context)) {
      _a.stop();
    } else if (!_a.isAnimating) {
      _a.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: _fondViolet,
    child: AnimatedBuilder(
      animation: _a,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_a.value);
        return Transform.translate(
          offset: Offset(0, -3 + 6 * t),
          child: Transform.rotate(
            angle: (t - 0.5) * 0.08,
            child: Center(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: AuryelColors.gold.withValues(
                        alpha: 0.25 + 0.35 * t,
                      ),
                      blurRadius: 10 + 10 * t,
                    ),
                  ],
                ),
                child: child,
              ),
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 6, 0, 44),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.asset(widget.image, fit: BoxFit.contain),
        ),
      ),
    ),
  );
}

/// Carte qui se retourne : face OUI (or), face NON (violet).
class OuiNonAnime extends StatefulWidget {
  const OuiNonAnime({super.key});

  @override
  State<OuiNonAnime> createState() => _OuiNonAnimeState();
}

class _OuiNonAnimeState extends State<OuiNonAnime>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (animationsCoupees(context)) {
      _a.stop();
    } else if (!_a.isAnimating) {
      _a.repeat();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  /// 0 -> 0,4 : OUI immobile ; 0,4 -> 0,5 : retournement ; 0,5 -> 0,9 : NON ;
  /// 0,9 -> 1 : retour.
  double _angle(double v) {
    if (v < 0.4) return 0;
    if (v < 0.5) return Curves.easeInOut.transform((v - 0.4) / 0.1) * math.pi;
    if (v < 0.9) return math.pi;
    return math.pi + Curves.easeInOut.transform((v - 0.9) / 0.1) * math.pi;
  }

  Widget _face(String mot, List<Color> couleurs) => Container(
    width: 46,
    height: 64,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(7),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: couleurs,
      ),
      border: Border.all(color: AuryelColors.goldLight, width: 1.2),
      boxShadow: [
        BoxShadow(
          color: couleurs.first.withValues(alpha: 0.55),
          blurRadius: 14,
        ),
      ],
    ),
    padding: const EdgeInsets.symmetric(horizontal: 3),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        mot,
        textAlign: TextAlign.center,
        style: AuryelText.displaySerif(
          fontSize: mot.length > 4 ? 11 : 15,
          height: 1.1,
          color: Colors.white,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: _fondViolet,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Center(
        child: AnimatedBuilder(
          animation: _a,
          builder: (context, _) {
            final angle = _angle(_a.value) % (2 * math.pi);
            final dos = angle > math.pi / 2 && angle < 3 * math.pi / 2;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.002)
                ..rotateY(angle),
              child: dos
                  ? Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()..rotateY(math.pi),
                      // 02/12/2026 : plus de « NON » affiché avant même la question.
                      child: _face('Pose ta\nquestion', const [
                        Color(0xFF7B3FB8),
                        Color(0xFF3A1D5E),
                      ]),
                    )
                  : _face('OUI', const [Color(0xFFE2B85C), Color(0xFF9C6A1E)]),
            );
          },
        ),
      ),
    ),
  );
}

/// Pastille « Dispo » : un point lumineux qui pulse.
class PastilleDispo extends StatefulWidget {
  const PastilleDispo({super.key, this.texte = 'Dispo'});

  final String texte;

  @override
  State<PastilleDispo> createState() => _PastilleDispoState();
}

class _PastilleDispoState extends State<PastilleDispo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (animationsCoupees(context)) {
      _a.stop();
    } else if (!_a.isAnimating) {
      _a.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: _pastille());

  Widget _pastille() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xFF1F3A2A),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFF5FD39A), width: 0.6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _a,
          builder: (context, _) => Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF5FD39A),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF5FD39A)
                      .withValues(alpha: 0.3 + 0.6 * _a.value),
                  blurRadius: 3 + 5 * _a.value,
                  spreadRadius: 0.5 + 1.5 * _a.value,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          widget.texte,
          style: AuryelText.body(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF9FF0C4),
          ),
        ),
      ],
    ),
  );
}
