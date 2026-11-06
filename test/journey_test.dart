import 'dart:convert';

import 'package:auryel/analytics/first_party_analytics.dart';
import 'package:auryel/analytics/journey.dart';
import 'package:auryel/api/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Parcours (03/11/2026) : étapes avant inscription envoyées sans compte,
// avec l'installation ; jamais de contenu.
void main() {
  late List<http.Request> sent;
  FirstPartyAnalytics make({String? token, String? install = 'inst-1'}) {
    sent = <http.Request>[];
    final api = ApiClient(
      baseUrl: 'https://api.test',
      httpClient: MockClient((req) async {
        sent.add(req);
        return http.Response('{"accepted":true}', 202);
      }),
    );
    return FirstPartyAnalytics(
      api: api,
      tokenProvider: () async => token,
      installationIdProvider: () async => install,
    );
  }

  Map<String, dynamic> body(int i) =>
      jsonDecode(sent[i].body) as Map<String, dynamic>;

  setUp(Journey.resetForTest);

  test('sans compte : étapes sur la route anonyme, une fois chacune', () async {
    Journey.attach(make());
    Journey.step('quiz:name', 1);
    Journey.step('quiz:name', 1);
    Journey.step('quiz:birth', 2);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(sent, hasLength(2));
    expect(sent.first.url.path, '/api/app/analytics/anon-events');
    expect(body(0)['installation_id'], 'inst-1');
    expect(body(0)['properties'], {'step': 'quiz:name', 'index': 1});
    expect(sent.first.headers['Authorization'], isNull);
  });

  test('sans compte : les événements du chat ne partent pas', () async {
    final a = make();
    await a.log('first_message_sent');
    expect(sent, isEmpty);
  });

  test('sans installation ni compte : rien', () async {
    final a = make(install: null);
    await a.log('onboarding_step');
    expect(sent, isEmpty);
  });

  test('connecté : route normale avec l’installation', () async {
    final a = make(token: 'tok');
    await a.log('first_message_sent', idempotencyKey: 'first_message_sent');
    expect(sent.single.url.path, '/api/app/analytics/events');
    expect(body(0)['installation_id'], 'inst-1');
  });

  test('fin du temps offert : offre vue, sauf en détresse', () async {
    Journey.attach(make(token: 'tok'));
    Journey.freeTimeEnded(distress: false);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(sent.map((r) => jsonDecode(r.body)['event_name']), [
      'free_time_ended',
      'free_consultation_used',
      'paywall_viewed',
    ]);
    Journey.attach(make(token: 'tok'));
    Journey.freeTimeEnded(distress: true);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(
      sent.map((r) => jsonDecode(r.body)['event_name']),
      isNot(contains('paywall_viewed')),
    );
  });

  test('arrière-plan : dernier écran envoyé', () async {
    Journey.attach(make());
    Journey.at('quiz:mood');
    Journey.backgrounded();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(body(0)['event_name'], 'app_backgrounded');
    expect(body(0)['properties'], {'screen': 'quiz:mood'});
  });
}
