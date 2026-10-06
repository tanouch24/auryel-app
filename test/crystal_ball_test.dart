import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/crystal_ball_api.dart';
import 'package:auryel/data/crystal_ball.dart';
import 'package:auryel/data/explorer_context.dart';

void main() {
  test('CrystalBallReading parses the structured server result', () {
    final reading = CrystalBallReading.fromJson({
      'reading_id': 'crystal-1',
      'question': 'Quelle direction ?',
      'theme': 'évolution',
      'vision_title': 'Une ouverture',
      'vision': 'Une phrase courte.',
      'interpretation': 'Une lecture.',
      'guidance': 'Une piste.',
      'advisor_id': 'luna',
      'created_at': '2026-10-05T10:00:00Z',
    });

    expect(reading.readingId, 'crystal-1');
    expect(reading.advisorId, 'luna');
    expect(reading.visionTitle, 'Une ouverture');
    expect(reading.guidance, isNotEmpty);
  });

  test(
    'CrystalBallApi sends only question and opaque idempotency key',
    () async {
      http.Request? captured;
      final client = ApiClient(
        baseUrl: 'http://test.local',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'reading_id': 'crystal-1',
              'question': 'Question de test',
              'theme': 'évolution',
              'vision_title': 'Titre',
              'vision': 'Vision',
              'interpretation': 'Lecture',
              'guidance': 'Piste',
              'advisor_id': 'luna',
              'created_at': '2026-10-05T10:00:00Z',
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final result = await CrystalBallApi(client).create(
        bearer: 'token',
        question: 'Question de test',
        idempotencyKey: 'opaque-key',
      );

      expect(result.readingId, 'crystal-1');
      expect(captured!.url.path, '/api/explorer/crystal-ball');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body, {
        'question': 'Question de test',
        'idempotency_key': 'opaque-key',
      });
      expect(body.containsKey('user_id'), isFalse);
      expect(body.containsKey('advisor_id'), isFalse);
    },
  );

  test('CrystalBallApi restores a persisted reading by id', () async {
    http.Request? captured;
    final client = ApiClient(
      baseUrl: 'http://test.local',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'reading_id': 'crystal-1',
            'question': 'Question persistée',
            'theme': 'clarté',
            'vision_title': 'Une ouverture',
            'vision': 'Vision persistée',
            'interpretation': 'Lecture persistée',
            'guidance': 'Piste persistée',
            'advisor_id': 'luna',
            'created_at': '2026-10-05T10:00:00Z',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final result = await CrystalBallApi(client)
        .get(bearer: 'token', readingId: 'crystal-1');

    expect(result.readingId, 'crystal-1');
    expect(result.vision, 'Vision persistée');
    expect(captured!.method, 'GET');
    expect(captured!.url.path, '/api/explorer/crystal-ball/crystal-1');
  });

  test('Crystal context carries source and guide without a fake message', () {
    final context = ExplorerContext.fromCrystalBall(
      readingId: 'crystal-1',
      userId: 'user-a',
      advisorId: 'luna',
      createdAt: DateTime.utc(2026, 10, 5),
      theme: 'amour',
    );
    expect(context.sourceType, 'crystal_ball');
    expect(context.sourceId, 'crystal-1');
    expect(context.advisorId, 'luna');
    expect(context.payload['crystal_reading_id'], 'crystal-1');
    expect(context.payload.containsKey('message'), isFalse);
  });
}
