import 'dart:convert';
import 'dart:typed_data';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/structured_explorer_api.dart';
import 'package:auryel/data/explorer_experience.dart';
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
              'result': {'quality_ok': true, 'guide_summary': 'Résumé'},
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
      expect(reading.value('guide_summary'), 'Résumé');
      client.close();
    },
  );
}
