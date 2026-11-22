import 'dart:convert';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/yes_no_screen.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Oui / Non répondu par le guide (22/11/2026) : 1 question par jour, la
// réponse vient du serveur et parle de LA question.

http.Response _json(Object b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Widget _app(Future<http.Response> Function(http.Request) handler) {
  final client = ApiClient(
    httpClient: MockClient(handler),
    baseUrl: 'http://test.local',
  );
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore('jeton'),
    ),
    profileApi: ProfileApi(client),
    consultationApi: ConsultationApi(client),
    tirageApi: TirageApi(client),
    rewardsApi: RewardsApi(client),
  );
  return AuthScope(
    controller: auth,
    child: const MaterialApp(home: YesNoScreen()),
  );
}

Future<void> _grand(WidgetTester t) async {
  t.view.physicalSize = const Size(1200, 4000);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('le guide répond à la question, puis plus de question', (
    t,
  ) async {
    await _grand(t);
    final questions = <String>[];
    await t.pumpWidget(
      _app((req) async {
        if (req.method == 'GET') {
          return _json({'premium': false, 'restantes': 1});
        }
        questions.add((jsonDecode(req.body) as Map)['question'] as String);
        return _json({
          'card_key': 'le_soleil',
          'verdict': 'oui',
          'texte':
              'Oui, Frank revient vers toi : Le Soleil éclaire votre lien.',
          'guide': 'Maïa',
          'restantes': 0,
        });
      }),
    );
    await t.pumpAndSettle();
    // Sans question : rien ne part.
    await t.tap(find.byKey(const Key('yesno-deck')));
    await t.pumpAndSettle();
    expect(questions, isEmpty);
    expect(find.byKey(const Key('yesno-erreur')), findsOneWidget);

    await t.enterText(
      find.byKey(const Key('yesno-question')),
      'Est-ce que Frank va revenir ?',
    );
    await t.tap(find.byKey(const Key('yesno-deck')));
    await t.pumpAndSettle();
    expect(questions, ['Est-ce que Frank va revenir ?']);
    expect(find.text('OUI'), findsOneWidget);
    expect(find.textContaining('Frank revient vers toi'), findsOneWidget);
    expect(find.byKey(const Key('yesno-autre')), findsNothing);
    expect(find.byKey(const Key('yesno-dernier')), findsOneWidget);
    expect(await YesNoQuota.faitesAujourdhui(), 1);
  });

  testWidgets('question du jour déjà posée : « reviens demain »', (t) async {
    await _grand(t);
    var posts = 0;
    await t.pumpWidget(
      _app((req) async {
        if (req.method == 'GET') {
          return _json({'premium': true, 'restantes': 0});
        }
        posts++;
        return _json({'error': 'quota', 'restantes': 0}, 429);
      }),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('yesno-fini')), findsOneWidget);
    await t.enterText(
      find.byKey(const Key('yesno-question')),
      'Va-t-il revenir',
    );
    await t.tap(find.byKey(const Key('yesno-deck')));
    await t.pumpAndSettle();
    expect(posts, 0);
    expect(find.text('OUI'), findsNothing);
  });

  testWidgets('sujet protégé : pas de oui ni de non', (t) async {
    await _grand(t);
    await t.pumpWidget(
      _app((req) async {
        if (req.method == 'GET') {
          return _json({'premium': false, 'restantes': 1});
        }
        return _json({
          'sujet_protege': true,
          'texte': 'Sur ce sujet, je ne réponds pas par oui ou par non.',
        });
      }),
    );
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const Key('yesno-question')),
      'Est-ce que je suis enceinte ?',
    );
    await t.tap(find.byKey(const Key('yesno-deck')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('yesno-protege')), findsOneWidget);
    expect(find.text('OUI'), findsNothing);
    expect(find.text('NON'), findsNothing);
    expect(await YesNoQuota.faitesAujourdhui(), 0);
  });
}
