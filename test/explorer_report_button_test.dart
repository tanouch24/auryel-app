import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/ai_report_api.dart';
import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/widgets/explorer_report_button.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  (AuthController, List<Map<String, dynamic>>) rig({int status = 200}) {
    final bodies = <Map<String, dynamic>>[];
    final client = ApiClient(
      httpClient: MockClient((req) async {
        if (req.url.path == '/api/app/ai/report') {
          bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode(status < 300 ? {'status': 'received'} : {'error': 'x'}),
            status,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }),
      baseUrl: 'http://test.local',
    );
    final auth = AuthController(
      repository: AuthRepository(
        api: AuthApi(client),
        tokenStore: InMemoryTokenStore('tok'),
      ),
      profileApi: ProfileApi(client),
      consultationApi: ConsultationApi(client),
      tirageApi: TirageApi(client),
      aiReportApi: AiReportApi(client),
    );
    return (auth, bodies);
  }

  Widget host(AuthController auth, String? readingId) => AuthScope(
    controller: auth,
    child: MaterialApp(
      home: Scaffold(
        body: ExplorerReportButton(
          experienceType: 'palm',
          readingId: readingId,
        ),
      ),
    ),
  );

  testWidgets('sans identifiant de lecture : aucun bouton', (t) async {
    final (auth, _) = rig();
    await t.pumpWidget(host(auth, null));
    expect(find.text('Signaler ce résultat'), findsNothing);
  });

  testWidgets('signalement envoyé avec reading_id + experience_type', (
    t,
  ) async {
    final (auth, bodies) = rig();
    await t.pumpWidget(host(auth, 'r-42'));
    await t.tap(find.text('Signaler ce résultat'));
    await t.pumpAndSettle();
    await t.tap(find.text(AiReportReason.unsafe.label));
    await t.pumpAndSettle();
    await t.tap(find.text('Envoyer le signalement'));
    await t.pumpAndSettle();
    expect(bodies, hasLength(1));
    expect(bodies.single['reading_id'], 'r-42');
    expect(bodies.single['experience_type'], 'palm');
    expect(bodies.single['reason'], 'unsafe');
    expect(bodies.single.containsKey('message_id'), isFalse);
    expect(
      find.text('Merci. Ton signalement a bien été transmis.'),
      findsOneWidget,
    );
  });

  testWidgets('erreur serveur : pas de faux succès', (t) async {
    final (auth, bodies) = rig(status: 500);
    await t.pumpWidget(host(auth, 'r-42'));
    await t.tap(find.text('Signaler ce résultat'));
    await t.pumpAndSettle();
    await t.tap(find.text(AiReportReason.inappropriate.label));
    await t.pumpAndSettle();
    await t.tap(find.text('Envoyer le signalement'));
    await t.pumpAndSettle();
    expect(bodies, hasLength(1));
    expect(
      find.text('Merci. Ton signalement a bien été transmis.'),
      findsNothing,
    );
  });
}
