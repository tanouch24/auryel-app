import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/api/tirage_api.dart';

void main() {
  test('first free status is account-owned and does not require an ad', () {
    final status = ExplorerGenerationStatus.fromJson(const {
      'experience_type': 'tarot',
      'is_premium': false,
      'generation_count': 0,
      'first_free_available': true,
      'entitlements_available': 0,
      'can_generate': true,
      'reward_required': false,
    });
    expect(status.experienceType, 'tarot');
    expect(status.firstFreeAvailable, isTrue);
    expect(status.rewardRequired, isFalse);
  });

  test('an Explorer entitlement unlocks exactly the requested experience', () {
    final status = ExplorerGenerationStatus.fromJson(const {
      'experience_type': 'crystal_ball',
      'is_premium': false,
      'generation_count': 2,
      'first_free_available': false,
      'entitlements_available': 1,
      'can_generate': true,
      'reward_required': false,
    });
    expect(status.experienceType, 'crystal_ball');
    expect(status.entitlementsAvailable, 1);
    expect(status.canGenerate, isTrue);
  });

  test('a used experience exposes an explicit Rewarded gate', () {
    final status = ExplorerGenerationStatus.fromJson(const {
      'experience_type': 'tarot',
      'is_premium': false,
      'generation_count': 1,
      'first_free_available': false,
      'entitlements_available': 0,
      'can_generate': false,
      'reward_required': true,
    });
    expect(status.canGenerate, isFalse);
    expect(status.rewardRequired, isTrue);
  });

  test('Premium status bypasses the Explorer gate', () {
    final status = ExplorerGenerationStatus.fromJson(const {
      'experience_type': 'tarot',
      'is_premium': true,
      'generation_count': 17,
      'first_free_available': false,
      'entitlements_available': 0,
      'can_generate': true,
      'reward_required': false,
    });
    expect(status.isPremium, isTrue);
    expect(status.rewardRequired, isFalse);
  });

  test('Explorer reward session carries a server-side purpose', () async {
    String? body;
    final client = ApiClient(
      baseUrl: 'https://example.test',
      httpClient: MockClient((request) async {
        body = request.body;
        return http.Response(jsonEncode({'session_id': 'session-1'}), 201);
      }),
    );
    final id = await RewardsApi(client)
        .createExplorerRewardSession(bearer: 'token', experienceType: 'tarot');
    expect(id, 'session-1');
    expect(jsonDecode(body!)['purpose'], 'explorer_tarot');
  });

  test(
    'Tarot generation request carries idempotency and experience type',
    () async {
      String? body;
      final client = ApiClient(
        baseUrl: 'https://example.test',
        httpClient: MockClient((request) async {
          body = request.body;
          return http.Response(
            jsonEncode({
              'tirage_id': '00000000-0000-0000-0000-000000000001',
              'card_keys': ['the_fool', 'the_magician', 'the_empress'],
              'cards': const [],
              'combined_interpretation': '',
              'created_at': '2026-01-01T00:00:00Z',
            }),
            201,
          );
        }),
      );
      await TirageApi(client).create(
        bearer: 'token',
        cardKeys: const ['the_fool', 'the_magician', 'the_empress'],
        experienceType: 'tarot',
        idempotencyKey: 'tarot:test-1',
      );
      final decoded = jsonDecode(body!);
      expect(decoded['experience_type'], 'tarot');
      expect(decoded['idempotency_key'], 'tarot:test-1');
    },
  );
}
