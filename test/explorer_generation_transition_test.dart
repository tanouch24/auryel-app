import 'dart:async';

import 'package:auryel/widgets/explorer_generation_transition.dart';
import 'package:auryel/widgets/explorer_hero_video.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _FakeVideoPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _events = {};
  final List<int> playCalls = [];
  final List<int> pauseCalls = [];
  final List<int> disposeCalls = [];
  final List<double> volumes = [];
  final List<bool> loopingValues = [];
  Completer<void>? seekGate;
  int _nextId = 0;

  void emit(int playerId, VideoEvent event) => _events[playerId]?.add(event);

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = _nextId++;
    final events = StreamController<VideoEvent>();
    _events[id] = events;
    scheduleMicrotask(() {
      events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 6),
          size: const Size(720, 1280),
          rotationCorrection: 0,
        ),
      );
    });
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> setLooping(int playerId, bool looping) async {
    loopingValues.add(looping);
  }

  @override
  Future<void> play(int playerId) async {
    playCalls.add(playerId);
    _events[playerId]!.add(
      VideoEvent(
        eventType: VideoEventType.isPlayingStateUpdate,
        isPlaying: true,
      ),
    );
  }

  @override
  Future<void> pause(int playerId) async {
    pauseCalls.add(playerId);
    _events[playerId]!.add(
      VideoEvent(
        eventType: VideoEventType.isPlayingStateUpdate,
        isPlaying: false,
      ),
    );
  }

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    await seekGate?.future;
  }

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> setVolume(int playerId, double volume) async =>
      volumes.add(volume);

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();

  @override
  Future<void> dispose(int playerId) async {
    disposeCalls.add(playerId);
    await _events.remove(playerId)?.close();
  }
}

void main() {
  late VideoPlayerPlatform previousPlatform;
  late _FakeVideoPlatform videoPlatform;

  setUp(() {
    previousPlatform = VideoPlayerPlatform.instance;
    videoPlatform = _FakeVideoPlatform();
    VideoPlayerPlatform.instance = videoPlatform;
  });

  tearDown(() {
    VideoPlayerPlatform.instance = previousPlatform;
  });

  test('maps and bundles each assigned experience video', () async {
    expect(explorerVideoAssetFor('tarot'), 'assets/videos/explorer/tarot.mp4');
    expect(
      explorerVideoAssetFor('crystal_ball'),
      'assets/videos/explorer/crystal_ball.mp4',
    );
    expect(
      explorerVideoAssetFor('dreams'),
      'assets/videos/explorer/dreams.mp4',
    );
    expect(
      explorerVideoAssetFor('compatibility'),
      'assets/videos/explorer/compatibility.mp4',
    );
    expect(explorerVideoAssetFor('palm'), 'assets/videos/explorer/palm.mp4');
    expect(
      explorerVideoAssetFor('coffee'),
      'assets/videos/explorer/coffee.mp4',
    );
    expect(
      explorerVideoAssetFor('soulmate'),
      'assets/videos/explorer/soulmate.mp4',
    );
    expect(explorerVideoAssetFor('future_experience'), isNull);
    for (final asset in explorerVideoAssets.values) {
      expect((await rootBundle.load(asset)).lengthInBytes, greaterThan(0));
    }
  });

  testWidgets('entry heroes autoplay muted, loop, and dispose per experience', (
    tester,
  ) async {
    final heroExperiences = [
      'crystal_ball',
      'dreams',
      'compatibility',
      'palm',
      'coffee',
      'soulmate',
    ];

    for (var index = 0; index < heroExperiences.length; index++) {
      final experience = heroExperiences[index];
      await tester.pumpWidget(
        MaterialApp(home: ExplorerHeroVideo(experienceType: experience)),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byKey(Key('explorer-hero-$experience')), findsOneWidget);
      expect(videoPlatform.playCalls, hasLength(index + 1));
      expect(videoPlatform.volumes.last, 0);
      expect(videoPlatform.loopingValues.last, isTrue);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(VideoProgressIndicator), findsNothing);

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(videoPlatform.disposeCalls, hasLength(index + 1));
    }
  });

  testWidgets('entry hero pauses in background and resumes in foreground', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: ExplorerHeroVideo(experienceType: 'dreams')),
    );
    await tester.pump();
    await tester.pump();

    expect(videoPlatform.playCalls, [0]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(videoPlatform.pauseCalls, contains(0));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(videoPlatform.playCalls, [0, 0]);

    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(videoPlatform.disposeCalls, [0]);
  });

  testWidgets('entry hero created in background waits until foreground', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpWidget(
      const MaterialApp(home: ExplorerHeroVideo(experienceType: 'coffee')),
    );
    await tester.pump();
    await tester.pump();

    expect(videoPlatform.playCalls, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(videoPlatform.playCalls, [0]);

    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(videoPlatform.disposeCalls, [0]);
  });

  testWidgets('fast API result waits until the transition duration completes', (
    tester,
  ) async {
    final response = Completer<String>();
    String? shown;
    Object? shownError;
    await _pumpTransition(
      tester: tester,
      result: response.future,
      onSuccess: (value) => shown = value,
      onError: (error) => shownError = error,
    );

    expect(videoPlatform.playCalls, hasLength(1));
    expect(videoPlatform.volumes, isNotEmpty);
    expect(videoPlatform.volumes.last, 0);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    response.complete('reading');
    await tester.pump();
    expect(shown, isNull);

    await tester.pump(const Duration(seconds: 8));
    expect(shown, 'reading');
    expect(shownError, isNull);
  });

  testWidgets('slow API result appears immediately after the video has ended', (
    tester,
  ) async {
    final response = Completer<String>();
    String? shown;
    await _pumpTransition(
      tester: tester,
      result: response.future,
      onSuccess: (value) => shown = value,
      onError: (_) {},
    );

    await tester.pump(const Duration(seconds: 8));
    expect(shown, isNull);
    expect(
      find.byKey(const ValueKey('explorer-generation-transition')),
      findsOneWidget,
    );
    response.complete('reading');
    await tester.pump();
    expect(shown, 'reading');
  });

  testWidgets('API error exits transition without waiting or retrying', (
    tester,
  ) async {
    final response = Completer<String>();
    Object? failure;
    var successCount = 0;
    await _pumpTransition(
      tester: tester,
      result: response.future,
      onSuccess: (_) => successCount++,
      onError: (error) => failure = error,
    );

    response.completeError(StateError('api-failed'));
    await tester.pump();
    expect(failure, isA<StateError>());
    expect(successCount, 0);
    expect(videoPlatform.playCalls, hasLength(1));
  });

  testWidgets('leaving transition disposes its video controller', (
    tester,
  ) async {
    final response = Completer<String>();
    await _pumpTransition(
      tester: tester,
      result: response.future,
      onSuccess: (_) {},
      onError: (_) {},
    );
    expect(videoPlatform.playCalls, hasLength(1));

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(videoPlatform.disposeCalls, [0]);
  });

  testWidgets('video ending while the screen closes: no error after dispose', (
    tester,
  ) async {
    // Fin de vidéo : le lecteur fait pause puis se place sur la dernière
    // image. Si l'écran se ferme pendant ce placement, le lecteur était
    // libéré trop tôt (« used after being disposed », 18/11/2026).
    final response = Completer<String>();
    await _pumpTransition(
      tester: tester,
      result: response.future,
      onSuccess: (_) {},
      onError: (_) {},
    );
    videoPlatform.seekGate = Completer<void>();
    videoPlatform.emit(0, VideoEvent(eventType: VideoEventType.completed));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    videoPlatform.seekGate!.complete();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  test(
    'a generation failing before the transition listens is handled',
    () async {
      // Hors ligne ou erreur serveur immédiate : la requête échoue avant que
      // la transition (construite à l'image suivante) ne l'écoute.
      final generation = trackExplorerGeneration(
        Future<String>.error(StateError('api-failed')),
      );
      await Future<void>.delayed(Duration.zero);
      await expectLater(
        waitForExplorerTransition(generation, Future<void>.value()),
        throwsStateError,
      );
    },
  );

  testWidgets('background pauses and foreground resumes the same player', (
    tester,
  ) async {
    final response = Completer<String>();
    await _pumpTransition(
      tester: tester,
      result: response.future,
      onSuccess: (_) {},
      onError: (_) {},
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(videoPlatform.playCalls, hasLength(1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(videoPlatform.playCalls, hasLength(2));
    expect(videoPlatform.disposeCalls, isEmpty);
  });
}

Future<void> _pumpTransition({
  required WidgetTester tester,
  required Future<String> result,
  required ValueChanged<String> onSuccess,
  required ValueChanged<Object> onError,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ExplorerGenerationTransition<String>(
          assetPath: 'assets/videos/explorer/tarot.mp4',
          result: result,
          onSuccess: onSuccess,
          onError: onError,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}
