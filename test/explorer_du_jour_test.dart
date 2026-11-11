// Expérience du jour de l'Explorer (11/11/2026, décision de Nathanyel) :
// source unique (serveur), gratuite pour tous 1 fois par jour, seule ouverte
// hors abonnement ; Premium inchangé ; mesure du parcours.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/analytics/first_party_analytics.dart';
import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/api/structured_explorer_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/explorer_du_jour_memo.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/notifications/notification_payload.dart';
import 'package:auryel/notifications/notification_router.dart';
import 'package:auryel/screens/explorer_screen.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/widgets/explorer_du_jour.dart';
import 'package:auryel/widgets/main_nav_scope.dart';

http.Response _json(Object b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json'},
);

AuthController _auth({
  String duJour = 'coffee',
  bool premium = false,
  bool lectureFaite = false,
}) {
  final client = ApiClient(
    baseUrl: 'http://test.local',
    httpClient: MockClient((req) async {
      if (req.url.path == '/api/app/explorer/daily-feature') {
        return _json({'experience_type': duJour, 'server_day': '2026-11-11'});
      }
      if (req.url.path == '/api/app/explorer/generation-status') {
        final type = req.url.queryParameters['experience_type'];
        final ouverte = premium || type == duJour;
        return _json({
          'experience_type': type,
          'daily_feature': duJour,
          'is_premium': premium,
          'can_generate': ouverte && !lectureFaite,
          'daily_quota_exhausted': ouverte && lectureFaite,
          'premium_required': !ouverte,
          'reward_required': false,
        });
      }
      return _json({}, 404);
    }),
  );
  return AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore('tk'),
    ),
    profileApi: ProfileApi(client),
    consultationApi: ConsultationApi(client),
    tirageApi: TirageApi(client),
    rewardsApi: RewardsApi(client),
    structuredExplorerApi: StructuredExplorerApi(client),
  );
}

Future<void> _explorer(WidgetTester t, AuthController auth) async {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 2.625;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    AuthScope(
      controller: auth,
      child: const MaterialApp(home: Scaffold(body: ExplorerScreen())),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('non-abonné : expérience du jour ouverte, les 5 autres '
      'verrouillées', (t) async {
    await _explorer(t, _auth());
    expect(find.byKey(const ValueKey('explorer-featured-coffee')), findsOne);
    expect(
      find.byKey(const Key('explorer-badge-aujourdhui')),
      findsNWidgets(2),
    );
    expect(find.byType(CadenasDiscret), findsNWidgets(5));
    expect(ExplorerDuJourMemo.typeDuJour, 'coffee');

    await t.tap(find.byKey(const Key('explorer-tarot')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('explorer-verrou-sheet')), findsOneWidget);
    expect(find.text('Disponible avec Premium'), findsOneWidget);
    expect(
      find.text('Aujourd’hui, l’expérience offerte est : marc de café.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('explorer-verrou-tarifs')), findsOneWidget);
  });

  testWidgets('lecture du jour faite : « Reviens demain » + lien Premium', (
    t,
  ) async {
    await _explorer(t, _auth(lectureFaite: true));
    expect(
      find.text('Reviens demain pour l’expérience du jour'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('explorer-demain-premium')), findsOneWidget);
  });

  testWidgets('Premium : rien de verrouillé', (t) async {
    await _explorer(t, _auth(premium: true));
    expect(find.byType(CadenasDiscret), findsNothing);
    expect(find.byKey(const ValueKey('explorer-featured-coffee')), findsOne);
    expect(find.byKey(const Key('explorer-demain-premium')), findsNothing);
  });

  testWidgets('hors ligne : rien de verrouillé (le serveur décide)', (t) async {
    final client = ApiClient(
      baseUrl: 'http://test.local',
      httpClient: MockClient((_) async => _json({}, 500)),
    );
    final auth = AuthController(
      repository: AuthRepository(
        api: AuthApi(client),
        tokenStore: InMemoryTokenStore('tk'),
      ),
      profileApi: ProfileApi(client),
      consultationApi: ConsultationApi(client),
      tirageApi: TirageApi(client),
      structuredExplorerApi: StructuredExplorerApi(client),
    );
    await _explorer(t, auth);
    expect(find.byType(CadenasDiscret), findsNothing);
  });

  testWidgets('accueil : même expérience que l’Explorer', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeExperienceDuJour(
            chargeur: () async =>
                const ExplorerDuJourEtat(experienceType: 'palm'),
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('home-experience-du-jour')), findsOneWidget);
    expect(find.text('Lecture de la main'), findsOneWidget);
    expect(find.text('Ta lecture du jour est offerte.'), findsOneWidget);
    expect(find.byKey(const Key('explorer-badge-aujourdhui')), findsOneWidget);
  });

  test('notification du jour : ouvre l’Explorer', () {
    final p = NotificationPayload.fromData({'type': 'daily_explorer'});
    expect(p.type, NotificationType.dailyExplorer);
    expect(
      const NotificationRouter().routeForPayload(p)!.tabIndex,
      kTabExplorer,
    );
  });

  test('une expérience terminée qui est celle du jour est mesurée', () async {
    final events = <String>[];
    final a = FirstPartyAnalytics(
      api: ApiClient(
        baseUrl: 'http://test.local',
        httpClient: MockClient((req) async {
          events.add((jsonDecode(req.body) as Map)['event_name'] as String);
          return _json({'ok': true});
        }),
      ),
      tokenProvider: () async => 'tk',
    );
    ExplorerDuJourMemo.typeDuJour = 'coffee';
    await a.log(
      'explorer_experience_completed',
      properties: const {'source_type': 'tarot'},
    );
    await a.log(
      'explorer_experience_completed',
      properties: const {'source_type': 'coffee'},
    );
    expect(events, [
      'explorer_experience_completed',
      'explorer_experience_completed',
      'explorer_daily_reading_done',
    ]);
  });
}
