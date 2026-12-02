import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/structured_explorer_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/explorer_experience.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/photo_explorer_screen.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

void main() {
  late ImagePickerPlatform previousPicker;
  late VideoPlayerPlatform previousVideoPlatform;
  late _PhotoPickerPlatform photoPicker;
  late _PhotoVideoPlatform photoVideoPlatform;

  setUp(() {
    previousPicker = ImagePickerPlatform.instance;
    previousVideoPlatform = VideoPlayerPlatform.instance;
    photoPicker = _PhotoPickerPlatform(_validJpeg());
    photoVideoPlatform = _PhotoVideoPlatform();
    ImagePickerPlatform.instance = photoPicker;
    VideoPlayerPlatform.instance = photoVideoPlatform;
  });

  tearDown(() {
    ImagePickerPlatform.instance = previousPicker;
    VideoPlayerPlatform.instance = previousVideoPlatform;
  });

  test('palm and coffee are available while soulmate remains unavailable', () {
    final byType = {
      for (final item in kExplorerExperiences) item.sourceType: item,
    };
    expect(byType['palm']!.isAvailable, isTrue);
    expect(byType['coffee']!.isAvailable, isTrue);
    expect(byType['soulmate']!.isAvailable, isFalse);
  });

  test(
    'photo reading sends a single authenticated multipart image request',
    () async {
      var requests = 0;
      final client = ApiClient(
        baseUrl: 'https://api.example.test',
        httpClient: MockClient((request) async {
          requests++;
          expect(request.url.path, '/api/explorer/palm');
          expect(request.headers['authorization'], 'Bearer test-token');
          expect(
            request.headers['content-type'],
            startsWith('multipart/form-data;'),
          );
          final body = request.bodyBytes;
          final encoded = String.fromCharCodes(body);
          expect(encoded, contains('name="photo"; filename="palm.jpg"'));
          expect(encoded, contains('content-type: image/jpeg'));
          expect(encoded, contains('name="idempotency_key"'));
          return http.Response(
            jsonEncode({
              'reading_id': 'reading-1',
              'experience_type': 'palm',
              'advisor_id': 'luna',
              'input': {},
              'result': {
                'quality_ok': true,
                'hook': 'Sur ta photo, les courbes des lignes sont distinctes.',
                'observations': {
                  'heart_line': {
                    'visible': true,
                    'description': 'Une courbe régulière',
                    'features': ['courbe régulière'],
                    'confidence': 0.8,
                  },
                },
                'reading': {
                  'heart_line': 'Une lecture symbolique personnalisée.',
                  'guide_question': 'Quelle place pour ton ressenti ?',
                },
                'guide_summary': 'Résumé compact',
              },
              'created_at': '2026-10-07T10:00:00Z',
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final api = StructuredExplorerApi(client);
      final reading = await api.createPhotoReading(
        bearer: 'test-token',
        experienceType: 'palm',
        jpegBytes: Uint8List.fromList([0xff, 0xd8, 0xff]),
        idempotencyKey: 'request-1',
      );
      expect(requests, 1);
      expect(reading.experienceType, 'palm');
      expect(reading.value('guide_summary'), 'Résumé compact');
      expect(reading.result['observations'], isA<Map>());
      expect(reading.result['reading'], isA<Map>());
      client.close();
    },
  );

  for (final type in ['palm', 'coffee']) {
    testWidgets(
      '$type selection automatically sends one analysis without confirmation',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        var analysisRequests = 0;
        final client = ApiClient(
          baseUrl: 'https://api.example.test',
          httpClient: MockClient((request) async {
            if (request.method == 'GET') {
              return http.Response('{}', 404);
            }
            analysisRequests++;
            expect(request.method, 'POST');
            expect(request.url.path, '/api/explorer/$type');
            expect(request.headers['authorization'], 'Bearer test-token');
            expect(
              String.fromCharCodes(request.bodyBytes),
              contains('content-type: image/jpeg'),
            );
            return http.Response(
              jsonEncode(_photoReading(type, 'new-reading')),
              201,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
        final auth = AuthController(
          repository: AuthRepository(
            api: AuthApi(client),
            tokenStore: InMemoryTokenStore('test-token'),
          ),
          profileApi: ProfileApi(client),
          consultationApi: ConsultationApi(client),
          tirageApi: TirageApi(client),
          structuredExplorerApi: StructuredExplorerApi(client),
        );
        addTearDown(() {
          auth.dispose();
          client.close();
        });

        await tester.pumpWidget(
          AuthScope(
            controller: auth,
            child: MaterialApp(home: PhotoExplorerScreen(experienceType: type)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('explorer-back-button')), findsOneWidget);
        expect(find.byKey(Key('explorer-hero-$type')), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const Key('photo-explorer-gallery')),
          100,
          scrollable: find
              .descendant(
                of: find.byKey(const Key('photo-explorer-entry')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.tap(find.byKey(const Key('photo-explorer-gallery')));
        await tester.pumpAndSettle();
        expect(photoPicker.calls, 1);
        expect(analysisRequests, 1);
        expect(find.byKey(const Key('photo-explorer-analyze')), findsNothing);
        expect(
          find.byKey(const Key('explorer-generation-transition')),
          findsOneWidget,
        );

        await tester.pump(const Duration(seconds: 8));
        expect(find.byKey(const Key('photo-explorer-result')), findsOneWidget);
        expect(analysisRequests, 1);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        expect(photoVideoPlatform.disposeCalls, [0, 1]);
      },
    );

    testWidgets(
      '$type keeps the persisted result when starting a new reading',
      (tester) async {
        var latestRequests = 0;
        var mutations = 0;
        final client = ApiClient(
          baseUrl: 'https://api.example.test',
          httpClient: MockClient((request) async {
            if (request.method == 'GET' &&
                request.url.path == '/api/explorer/$type/latest') {
              latestRequests++;
              return http.Response(
                jsonEncode(_photoReading(type, 'existing-reading')),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            mutations++;
            return http.Response('{}', 500);
          }),
        );
        final auth = AuthController(
          repository: AuthRepository(
            api: AuthApi(client),
            tokenStore: InMemoryTokenStore('test-token'),
          ),
          profileApi: ProfileApi(client),
          consultationApi: ConsultationApi(client),
          tirageApi: TirageApi(client),
          structuredExplorerApi: StructuredExplorerApi(client),
        );
        addTearDown(() {
          auth.dispose();
          client.close();
        });

        await tester.pumpWidget(
          AuthScope(
            controller: auth,
            child: MaterialApp(home: PhotoExplorerScreen(experienceType: type)),
          ),
        );
        await tester.pumpAndSettle();
        // Décision produit (08/10/2026) : l'expérience s'ouvre toujours sur
        // son entrée ; la dernière lecture est proposée par un lien.
        expect(find.byKey(const Key('photo-explorer-entry')), findsOneWidget);
        expect(find.byKey(const Key('photo-explorer-result')), findsNothing);
        await tester.ensureVisible(
          find.byKey(const Key('photo-explorer-last-reading')),
        );
        await tester.tap(find.byKey(const Key('photo-explorer-last-reading')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('photo-explorer-result')), findsOneWidget);
        expect(find.byKey(Key('explorer-hero-$type')), findsNothing);
        expect(
          find.byKey(const Key('photo-explorer-talk-to-guide')),
          findsOneWidget,
        );
        expect(find.text('Faire une nouvelle lecture'), findsOneWidget);
        expect(latestRequests, 1);

        await tester.tap(find.byKey(const Key('photo-explorer-new-reading')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('photo-explorer-entry')), findsOneWidget);
        expect(find.byKey(const Key('photo-explorer-camera')), findsOneWidget);
        expect(find.byKey(const Key('photo-explorer-gallery')), findsOneWidget);
        expect(find.byKey(const Key('photo-explorer-result')), findsNothing);
        expect(mutations, 0);

        // Reopening performs a read-only latest lookup: entry first, the same
        // persisted result one tap away; no delete or generation request.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          AuthScope(
            controller: auth,
            child: MaterialApp(home: PhotoExplorerScreen(experienceType: type)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('photo-explorer-entry')), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const Key('photo-explorer-last-reading')),
        );
        await tester.tap(find.byKey(const Key('photo-explorer-last-reading')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('photo-explorer-result')), findsOneWidget);
        expect(find.text('En parler à mon guide'), findsOneWidget);
        expect(latestRequests, 2);
        expect(mutations, 0);
      },
    );
  }

  test('photo refusée : la raison du serveur passe avant le conseil', () {
    expect(
      messagePhotoRefusee('la paume est floue'),
      'La paume est floue. Reprends-la avec plus de lumière et un cadrage net.',
    );
    expect(
      messagePhotoRefusee(null),
      'La photo ne permet pas une lecture fiable. Reprends-la avec plus de '
      'lumière et un cadrage net.',
    );
  });

  test('ApiException garde les champs du corps d’erreur', () async {
    final client = ApiClient(
      baseUrl: 'https://api.example.test',
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': 'photo_quality_insufficient',
            'quality_reason': 'Trop sombre',
          }),
          422,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    addTearDown(client.close);
    try {
      await StructuredExplorerApi(client).createPhotoReading(
        bearer: 'test-token',
        experienceType: 'palm',
        jpegBytes: Uint8List.fromList([0xff, 0xd8, 0xff]),
        idempotencyKey: 'request-1',
      );
      fail('ApiException attendue');
    } on ApiException catch (e) {
      expect(e.code, 'photo_quality_insufficient');
      expect(e.details?['quality_reason'], 'Trop sombre');
    }
  });

  testWidgets('échec serveur : la photo est gardée et « Réessayer » la renvoie '
      'avec la même clé', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final keys = <String>[];
    final client = ApiClient(
      baseUrl: 'https://api.example.test',
      httpClient: MockClient((request) async {
        if (request.method == 'GET') return http.Response('{}', 404);
        final body = String.fromCharCodes(request.bodyBytes);
        final match = RegExp(
          r'name="idempotency_key"\r\n\r\n([^\r]+)',
        ).firstMatch(body);
        keys.add(match?.group(1) ?? '');
        if (keys.length == 1) {
          return http.Response(
            jsonEncode({'error': 'explorer_generation_failed'}),
            503,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode(_photoReading('palm', 'new-reading')),
          201,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final auth = AuthController(
      repository: AuthRepository(
        api: AuthApi(client),
        tokenStore: InMemoryTokenStore('test-token'),
      ),
      profileApi: ProfileApi(client),
      consultationApi: ConsultationApi(client),
      tirageApi: TirageApi(client),
      structuredExplorerApi: StructuredExplorerApi(client),
    );
    addTearDown(() {
      auth.dispose();
      client.close();
    });
    await tester.pumpWidget(
      AuthScope(
        controller: auth,
        child: const MaterialApp(
          home: PhotoExplorerScreen(experienceType: 'palm'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final scrollable = find
        .descendant(
          of: find.byKey(const Key('photo-explorer-entry')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('photo-explorer-gallery')),
      100,
      scrollable: scrollable,
    );
    await tester.tap(find.byKey(const Key('photo-explorer-gallery')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();

    expect(keys, hasLength(1));
    expect(find.byKey(const Key('photo-explorer-kept-photo')), findsOneWidget);
    expect(find.textContaining('Rien n’a été utilisé'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('photo-explorer-retry')),
      100,
      scrollable: scrollable,
    );
    await tester.tap(find.byKey(const Key('photo-explorer-retry')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();

    expect(keys, hasLength(2));
    expect(keys[0], isNotEmpty);
    expect(keys[1], keys[0]);
    expect(photoPicker.calls, 1);
    expect(find.byKey(const Key('photo-explorer-result')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  });
}

Uint8List _validJpeg() {
  final image = img.Image(width: 640, height: 640);
  img.fill(image, color: img.ColorRgb8(168, 130, 105));
  return Uint8List.fromList(img.encodeJpg(image));
}

class _PhotoPickerPlatform extends ImagePickerPlatform {
  _PhotoPickerPlatform(this.bytes);
  final Uint8List bytes;
  int calls = 0;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    calls++;
    return XFile.fromData(
      bytes,
      name: 'test-photo.jpg',
      mimeType: 'image/jpeg',
    );
  }
}

class _PhotoVideoPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _events = {};
  final List<int> disposeCalls = [];
  int _nextId = 0;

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
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> play(int playerId) async {
    _events[playerId]!.add(
      VideoEvent(
        eventType: VideoEventType.isPlayingStateUpdate,
        isPlaying: true,
      ),
    );
  }

  @override
  Future<void> pause(int playerId) async {
    _events[playerId]!.add(
      VideoEvent(
        eventType: VideoEventType.isPlayingStateUpdate,
        isPlaying: false,
      ),
    );
  }

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> setVolume(int playerId, double volume) async {}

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

Map<String, dynamic> _photoReading(String type, String id) => {
  'reading_id': id,
  'experience_type': type,
  'advisor_id': 'luna',
  'input': const {},
  'result': type == 'palm'
      ? {
          'hook': 'Une paume singulière se dessine.',
          'reading': {'heart_line': 'Une courbe douce.'},
          'guide_summary': 'Une lecture de main.',
        }
      : {
          'interpretation': 'Une forme évoque un nouveau mouvement.',
          'guide_summary': 'Une lecture de tasse.',
        },
  'created_at': '2026-10-07T10:00:00Z',
};
