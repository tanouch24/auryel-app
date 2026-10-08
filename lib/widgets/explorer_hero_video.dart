import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'explorer_generation_transition.dart';

/// Decorative, muted hero video used only while an Explorer entry form is
/// visible. It never owns or triggers an Explorer generation.
class ExplorerHeroVideo extends StatefulWidget {
  const ExplorerHeroVideo({
    super.key,
    required this.experienceType,
    this.height = 320,
    this.decorated = true,
  });

  final String experienceType;
  final double height;

  /// `false` : ni fond ni dégradé propres (le parent pose une image fixe
  /// dessous et son propre dégradé) -> aucun flash sombre avant la 1re image.
  final bool decorated;

  @override
  State<ExplorerHeroVideo> createState() => _ExplorerHeroVideoState();
}

class _ExplorerHeroVideoState extends State<ExplorerHeroVideo>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  final Set<VideoPlayerController> _disposingControllers = {};
  bool _disposed = false;
  bool _resumeAfterForeground = false;
  AppLifecycleState _lifecycleState =
      WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    final asset = explorerVideoAssetFor(widget.experienceType);
    if (asset == null) return;
    final controller = VideoPlayerController.asset(asset);
    _controller = controller;
    try {
      await controller.initialize();
      if (_disposed || !mounted || !identical(_controller, controller)) {
        await _disposeController(controller);
        return;
      }
      await controller.setVolume(0);
      await controller.setLooping(true);
      if (_disposed || !mounted || !identical(_controller, controller)) {
        await _disposeController(controller);
        return;
      }
      setState(() {});
      if (_lifecycleState == AppLifecycleState.resumed) {
        await controller.play();
      } else {
        _resumeAfterForeground = true;
      }
    } catch (_) {
      if (identical(_controller, controller)) _controller = null;
      await _disposeController(controller);
      if (mounted && !_disposed) setState(() {});
    }
  }

  Future<void> _disposeController(VideoPlayerController controller) async {
    if (!_disposingControllers.add(controller)) return;
    try {
      await controller.dispose();
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycleState = state;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.resumed) {
      if (_resumeAfterForeground) {
        _resumeAfterForeground = false;
        unawaited(controller.play());
      }
      return;
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _resumeAfterForeground = controller.value.isPlaying;
      if (_resumeAfterForeground) unawaited(controller.pause());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    _controller = null;
    if (controller != null) unawaited(_disposeController(controller));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = controller?.value.isInitialized == true;
    final size = ready ? controller!.value.size : const Size(9, 16);
    return SizedBox(
      key: Key('explorer-hero-${widget.experienceType}'),
      height: widget.height,
      width: double.infinity,
      child: ClipRect(
        child: ColoredBox(
          color: widget.decorated
              ? const Color(0xFF17151B)
              : Colors.transparent,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (ready)
                FittedBox(
                  fit: BoxFit.cover,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(
                    width: size.width,
                    height: size.height,
                    child: VideoPlayer(controller!),
                  ),
                ),
              if (widget.decorated)
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, .48, 1],
                      colors: [
                        Color(0x0817151B),
                        Color(0x1217151B),
                        Color(0xFF17151B),
                      ],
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
