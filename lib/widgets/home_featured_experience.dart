import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../theme/auryel_theme.dart';
import 'explorer_du_jour.dart' show BadgeAujourdhui;
import 'explorer_generation_transition.dart' show explorerVideoAssetFor;

/// Carte « À la une aujourd'hui » de l'accueil : la vidéo d'ambiance d'UNE
/// expérience Explorer, muette et en boucle.
///
/// Zéro attente : l'image fixe (première image exacte de la vidéo) s'affiche
/// immédiatement ; la vidéo prend le relais en fondu dès qu'elle est prête.
/// Si la vidéo échoue (ou en test, sans plugin), l'image fixe reste.
/// La vidéo est en pause quand l'onglet Accueil n'est pas visible
/// (`TickerMode` du shell) ou quand l'app passe en arrière-plan.
class HomeFeaturedExperience extends StatefulWidget {
  const HomeFeaturedExperience({
    super.key,
    required this.experienceType,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.height = 210,
    this.note,
  });

  final double height;

  /// Remplace le sous-titre (« Reviens demain pour l'expérience du jour »).
  final String? note;
  final String experienceType;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  static String posterFor(String experienceType) =>
      'assets/images/explorer/poster_$experienceType.jpg';

  @override
  State<HomeFeaturedExperience> createState() => _HomeFeaturedExperienceState();
}

class _HomeFeaturedExperienceState extends State<HomeFeaturedExperience>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _tabVisible = true;
  bool _appResumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _appResumed = state == null || state == AppLifecycleState.resumed;
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    final asset = explorerVideoAssetFor(widget.experienceType);
    if (asset == null) return;
    final controller = VideoPlayerController.asset(
      asset,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setVolume(0);
      await controller.setLooping(true);
    } catch (_) {
      // Image fixe conservée : aucun écran d'erreur pour un décor.
      if (identical(_controller, controller)) _controller = null;
      unawaited(controller.dispose().catchError((Object _) {}));
      return;
    }
    if (!mounted || !identical(_controller, controller)) {
      unawaited(controller.dispose().catchError((Object _) {}));
      return;
    }
    setState(() => _ready = true);
    _syncPlayback();
  }

  void _syncPlayback() {
    final c = _controller;
    if (c == null || !_ready) return;
    if (_tabVisible && _appResumed) {
      if (!c.value.isPlaying) unawaited(c.play().catchError((Object _) {}));
    } else if (c.value.isPlaying) {
      unawaited(c.pause().catchError((Object _) {}));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tabVisible = TickerMode.valuesOf(context).enabled;
    _syncPlayback();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    _syncPlayback();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final c = _controller;
    _controller = null;
    if (c != null) unawaited(c.dispose().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    final c = _controller;
    return Semantics(
      button: true,
      label: 'Expérience du jour : ${widget.title}',
      excludeSemantics: true,
      child: SizedBox(
        height: widget.height,
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: AuryelColors.surface),
              Image.asset(
                HomeFeaturedExperience.posterFor(widget.experienceType),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
              if (c != null)
                AnimatedOpacity(
                  opacity: _ready ? 1 : 0,
                  duration: const Duration(milliseconds: 280),
                  child: _ready
                      ? FittedBox(
                          fit: BoxFit.cover,
                          clipBehavior: Clip.hardEdge,
                          child: SizedBox(
                            width: c.value.size.width,
                            height: c.value.size.height,
                            child: VideoPlayer(c),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.3, 1],
                    colors: [Colors.transparent, Color(0xF0120E17)],
                  ),
                ),
              ),
              Positioned(
                left: 18,
                right: 18,
                bottom: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 11/11/2026 : expérience du jour, pastille sobre.
                    const BadgeAujourdhui(),
                    const SizedBox(height: 6),
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.displaySerif(fontSize: 28),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.note ?? widget.subtitle,
                      key: const Key('featured-experience-subtitle'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.body(
                        fontSize: 13,
                        color: AuryelColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: AuryelColors.hairlineGold),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const Key('home-featured-experience'),
                  onTap: widget.onTap,
                  borderRadius: radius,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
