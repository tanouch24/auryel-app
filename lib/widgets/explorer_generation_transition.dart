import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/streak_sync.dart';

const Map<String, String> explorerVideoAssets = {
  'tarot': 'assets/videos/explorer/tarot.mp4',
  'crystal_ball': 'assets/videos/explorer/crystal_ball.mp4',
  'dreams': 'assets/videos/explorer/dreams.mp4',
  'compatibility': 'assets/videos/explorer/compatibility.mp4',
  'palm': 'assets/videos/explorer/palm.mp4',
  'coffee': 'assets/videos/explorer/coffee.mp4',
  'soulmate': 'assets/videos/explorer/soulmate.mp4',
};

String? explorerVideoAssetFor(String experienceType) =>
    explorerVideoAssets[experienceType];

/// À appeler sur chaque requête dès qu'elle est lancée : la transition ne
/// l'écoute qu'à l'image suivante. Une erreur immédiate (hors ligne, erreur
/// serveur rapide) n'est alors plus « non gérée » ; la transition la reçoit
/// quand même et affiche le message.
Future<T> trackExplorerGeneration<T>(Future<T> generation) =>
    generation..ignore();

/// En fin de vidéo, video_player fait pause puis se place sur la dernière
/// image. Si l'écran se ferme pendant ce placement, le lecteur est libéré
/// avant la fin et video_player lève « used after being disposed ».
/// Ce lecteur ignore ce placement une fois libéré.
class _TransitionVideoController extends VideoPlayerController {
  _TransitionVideoController(super.dataSource) : super.asset();

  bool _released = false;

  @override
  Future<void> seekTo(Duration position) async {
    if (_released) return;
    try {
      await super.seekTo(position);
    } catch (_) {
      if (!_released) rethrow;
    }
  }

  @override
  Future<void> dispose() {
    _released = true;
    return super.dispose();
  }
}

/// Coordinates one already-started generation request with its visual
/// transition. API errors are surfaced immediately; success waits for both.
@visibleForTesting
Future<T> waitForExplorerTransition<T>(
  Future<T> result,
  Future<void> videoFinished,
) async {
  final value = await result;
  await videoFinished;
  return value;
}

class ExplorerGenerationTransition<T> extends StatefulWidget {
  const ExplorerGenerationTransition({
    super.key,
    required this.assetPath,
    required this.result,
    required this.onSuccess,
    required this.onError,
  });

  final String assetPath;
  final Future<T> result;
  final ValueChanged<T> onSuccess;
  final ValueChanged<Object> onError;

  @override
  State<ExplorerGenerationTransition<T>> createState() =>
      _ExplorerGenerationTransitionState<T>();
}

class _ExplorerGenerationTransitionState<T>
    extends State<ExplorerGenerationTransition<T>>
    with WidgetsBindingObserver {
  final Completer<void> _videoFinished = Completer<void>();
  final Set<VideoPlayerController> _disposingControllers = {};
  VideoPlayerController? _controller;
  Timer? _endWatchdog;
  bool _disposed = false;
  bool _callbackDelivered = false;
  bool _resumeAfterForeground = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initializeVideo());
    unawaited(_coordinate());
  }

  Future<void> _coordinate() async {
    try {
      final result = await waitForExplorerTransition(
        widget.result,
        _videoFinished.future,
      );
      if (!mounted || _callbackDelivered) return;
      _callbackDelivered = true;
      // Série de jours : une lecture Explorer réussie valide la journée.
      unawaited(StreakSync.instance.record(StreakAction.explorer));
      widget.onSuccess(result);
    } catch (error) {
      if (!mounted || _callbackDelivered) return;
      _callbackDelivered = true;
      widget.onError(error);
    }
  }

  Future<void> _initializeVideo() async {
    VideoPlayerController? controller;
    try {
      controller = _TransitionVideoController(widget.assetPath);
      _controller = controller;
      controller.addListener(_onVideoTick);
      await controller.initialize();
      if (_disposed || !mounted || !identical(_controller, controller)) {
        await _disposeController(controller);
        return;
      }
      await controller.setLooping(false);
      await controller.setVolume(0);
      if (_disposed || !mounted || !identical(_controller, controller)) {
        await _disposeController(controller);
        return;
      }
      setState(() {});
      _armEndWatchdog(controller.value.duration);
      await controller.play();
    } catch (_) {
      if (controller != null && identical(_controller, controller)) {
        controller.removeListener(_onVideoTick);
        _controller = null;
        unawaited(_disposeController(controller));
      }
      _markVideoFinished();
    }
  }

  Future<void> _disposeController(VideoPlayerController controller) async {
    if (!_disposingControllers.add(controller)) return;
    try {
      await controller.pause();
    } catch (_) {}
    try {
      await controller.dispose();
    } catch (_) {}
  }

  void _armEndWatchdog(Duration duration) {
    _endWatchdog?.cancel();
    final remaining = duration - (_controller?.value.position ?? Duration.zero);
    _endWatchdog = Timer(
      (remaining.isNegative ? Duration.zero : remaining) +
          const Duration(seconds: 2),
      _markVideoFinished,
    );
  }

  void _onVideoTick() {
    final value = _controller?.value;
    if (value == null || !value.isInitialized) return;
    if (value.hasError ||
        value.isCompleted ||
        (value.duration > Duration.zero &&
            value.position >=
                value.duration - const Duration(milliseconds: 90))) {
      _markVideoFinished();
    }
  }

  void _markVideoFinished() {
    if (_videoFinished.isCompleted) return;
    _endWatchdog?.cancel();
    final controller = _controller;
    if (controller?.value.isPlaying == true) unawaited(controller!.pause());
    _videoFinished.complete();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.resumed) {
      if (_resumeAfterForeground && !_videoFinished.isCompleted) {
        _resumeAfterForeground = false;
        _armEndWatchdog(controller.value.duration);
        unawaited(controller.play());
      }
      return;
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _resumeAfterForeground = controller.value.isPlaying;
      if (_resumeAfterForeground) {
        _endWatchdog?.cancel();
        unawaited(controller.pause());
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _endWatchdog?.cancel();
    final controller = _controller;
    _controller = null;
    if (!_videoFinished.isCompleted) _videoFinished.complete();
    if (controller != null) {
      controller.removeListener(_onVideoTick);
      unawaited(_disposeController(controller));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = controller?.value.isInitialized == true;
    final size = ready ? controller!.value.size : const Size(9, 16);
    return ColoredBox(
      key: const ValueKey('explorer-generation-transition'),
      color: Colors.black,
      child: SizedBox.expand(
        child: ready
            ? FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: VideoPlayer(controller!),
                ),
              )
            : const SizedBox.expand(),
      ),
    );
  }
}
