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
  Set<String> faits = const {},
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
          'can_generate': ouverte && !lectureFaite && !faits.contains(type),
          'daily_quota_exhausted':
              ouverte && (lectureFaite || faits.contains(type)),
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

  // 18/11/2026 : onglet « Tirages ». Plus d'expérience du jour gratuite
  // hors abonnement : « Offerts » (carte du jour, Oui / Non) et tirages
  // écrits par le guide à 0,99 € (ou inclus avec Premium).
  testWidgets('non-abonné : offerts + tirages du guide à 0,99 €, achat au '
      'toucher', (t) async {
    await _explorer(t, _auth());
    expect(find.text('Expériences'), findsOneWidget);
    expect(find.byKey(const Key('tirages-carte-du-jour')), findsOneWidget);
    expect(find.byKey(const Key('tirages-oui-non')), findsOneWidget);
    // 02/12/2026 : plus de pastille « Gratuit ce jour » sur ce qui est
    // toujours gratuit.
    expect(find.text('Gratuit ce jour'), findsNothing);
    for (final type in const [
      'tarot',
      'palm',
      'coffee',
      'compatibility',
      'crystal_ball',
      'dreams',
    ]) {
      expect(
        find.byKey(Key('explorer-$type-badge')),
        findsOneWidget,
        reason: type,
      );
    }
    // Sans prix du magasin : jamais de montant écrit en dur.
    expect(find.text('0,99 €'), findsNothing);
    expect(find.text('À l’unité'), findsNWidgets(6));
    expect(find.byType(CadenasDiscret), findsNothing);

    await t.tap(find.byKey(const Key('explorer-tarot')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('achat-tirage-sheet')), findsOneWidget);
    expect(find.byKey(const Key('achat-tirage-prix')), findsNothing);
    expect(find.byKey(const Key('achat-tirage-indisponible')), findsOneWidget);
    expect(find.byKey(const Key('achat-tirage-premium')), findsOneWidget);
  });

  testWidgets('Premium : le serveur ouvre, jamais de fenêtre d’achat', (
    t,
  ) async {
    await _explorer(t, _auth(premium: true));
    await t.tap(find.byKey(const Key('explorer-tarot')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('achat-tirage-sheet')), findsNothing);
  });

  testWidgets('Premium : tout inclus, un tirage fait disparaît jusqu’à '
      'demain', (t) async {
    await _explorer(t, _auth(premium: true, faits: {'coffee'}));
    expect(find.byKey(const Key('explorer-coffee')), findsNothing);
    expect(find.byKey(const Key('explorer-tarot')), findsOneWidget);
    expect(find.text('Inclus'), findsNWidgets(5));
    expect(find.text('0,99 €'), findsNothing);
  });

  testWidgets('carte du jour tirée et 3 Oui / Non posés : offerts masqués', (
    t,
  ) async {
    final n = DateTime.now();
    final jour =
        '${n.year}-${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
    SharedPreferences.setMockInitialValues({
      'tirage_fait_carte_du_jour': jour,
      'tirage_fait_compat_signes': jour,
      'tirage_fait_chiffre_mystere': jour,
      'yesno_jour': jour,
      'yesno_nombre': 3,
    });
    await _explorer(t, _auth());
    expect(find.byKey(const Key('tirages-carte-du-jour')), findsNothing);
    expect(find.byKey(const Key('tirages-oui-non')), findsNothing);
    expect(find.text('GRATUITS AUJOURD’HUI'), findsNothing);
    expect(find.byKey(const Key('explorer-tarot')), findsOneWidget);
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
    // 19/11/2026 : « Ta suggestion du jour », carré animé + explication.
    expect(find.byKey(const Key('home-suggestion-titre')), findsOneWidget);
    expect(
      find.byKey(const Key('home-suggestion-explication')),
      findsOneWidget,
    );
  });

  testWidgets('accueil : suggestion_v2 payante offerte, texte du serveur', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeExperienceDuJour(
            chargeur: () async => ExplorerDuJourEtat(
              experienceType: 'tarot',
              lectureFaite: true,
              suggestion: SuggestionDuJour.tryParse(const {
                'type': 'cafe',
                'offerte': true,
                'titre': 'Ta tasse du jour',
                'texte': 'Photographie ta tasse.',
              }),
            ),
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();
    expect(find.text('Ta tasse du jour'), findsOneWidget);
    expect(find.text('Photographie ta tasse.'), findsOneWidget);
    expect(find.text('Offerte aujourd’hui.'), findsOneWidget);
    expect(find.textContaining('Reviens demain'), findsNothing);
  });

  testWidgets('accueil : suggestion_v2 gratuite, payante non offerte', (
    t,
  ) async {
    Future<void> montrer(ExplorerDuJourEtat etat) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeExperienceDuJour(
              key: UniqueKey(),
              chargeur: () async => etat,
            ),
          ),
        ),
      );
      await t.pump();
      await t.pump();
    }

    await montrer(
      ExplorerDuJourEtat(
        experienceType: 'tarot',
        suggestion: SuggestionDuJour.tryParse(const {'type': 'oui_non'}),
      ),
    );
    expect(find.text('Oui / Non'), findsOneWidget);
    expect(find.text('Gratuite, chaque jour.'), findsOneWidget);

    await montrer(
      ExplorerDuJourEtat(
        experienceType: 'tarot',
        lectureFaite: true,
        suggestion: SuggestionDuJour.tryParse(const {
          'type': 'boule',
          'offerte': false,
        }),
      ),
    );
    expect(find.text('Boule de cristal'), findsOneWidget);
    expect(find.text('À l’unité ou avec Premium'), findsOneWidget);
    expect(find.textContaining('Reviens demain'), findsNothing);
  });

  test('suggestion_v2 : absente ou type inconnu -> ancien comportement', () {
    final ancien = DailyExplorerFeature.fromJson(const {
      'experience_type': 'palm',
      'server_day': '2026-12-02',
    });
    expect(ancien.suggestion, isNull);
    final inconnu = ExplorerDuJourEtat(
      experienceType: 'palm',
      suggestion: SuggestionDuJour.tryParse(const {'type': 'pendule'}),
    );
    expect(inconnu.experienceSuggeree, isNull);
    for (final type in const [
      'carte_du_jour',
      'oui_non',
      'chiffre_mystere',
      'signes_couple',
      'tarot',
      'boule',
      'reves',
      'compatibilite',
      'main',
      'cafe',
    ]) {
      expect(kSuggestionsDuJour[type], isNotNull, reason: type);
    }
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
