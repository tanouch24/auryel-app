import 'dart:convert';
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
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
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
        expect(find.byKey(const Key('photo-explorer-result')), findsOneWidget);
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

        // Reopening performs a read-only latest lookup and restores the same
        // persisted result; no delete or generation request was issued.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          AuthScope(
            controller: auth,
            child: MaterialApp(home: PhotoExplorerScreen(experienceType: type)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('photo-explorer-result')), findsOneWidget);
        expect(find.text('En parler avec mon guide'), findsOneWidget);
        expect(latestRequests, 2);
        expect(mutations, 0);
      },
    );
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
