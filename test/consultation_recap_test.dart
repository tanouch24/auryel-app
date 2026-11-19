// Fin de séance, journal et offre de bienvenue (01/11/2026).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/consultation.dart';
import 'package:auryel/data/consultation_recap.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/journal_screen.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/widgets/home_consult_sections.dart';
import 'package:auryel/widgets/session_end_sheet.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> _entry(String id, {String? outcome}) => {
  'id': id,
  'consultation_id': 'c-$id',
  'advisor_id': 'luna',
  'day': '2026-11-01',
  'points': ['Ce silence vient de lui, pas de toi.', 'Attends jeudi.'],
  'created_at': '2026-11-01T18:00:00Z',
  'outcome': outcome,
};

typedef _Rig = ({ConsultationController controller, List<String> posts});

_Rig _rig({
  List<Map<String, dynamic>> entries = const [],
  bool failJournal = false,
}) {
  final posts = <String>[];
  final client = ApiClient(
    httpClient: MockClient((req) async {
      final p = req.url.path;
      if (p == '/api/consultation/journal') {
        if (failJournal) return _json({}, 500);
        return _json({'entries': entries});
      }
      if (req.method == 'POST') {
        posts.add('$p ${req.body}');
        return _json({'ok': true});
      }
      return _json({}, 404);
    }),
    baseUrl: 'http://test.local',
  );
  final capi = ConsultationApi(client);
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore('tok'),
    ),
    profileApi: ProfileApi(client),
    consultationApi: capi,
    tirageApi: TirageApi(client),
  );
  final controller = ConsultationController(api: capi, auth: auth);
  addTearDown(controller.dispose);
  return (controller: controller, posts: posts);
}

void _quota(
  ConsultationController c, {
  bool premium = false,
  bool distress = false,
  bool firstFreeAvailable = false,
  int firstFree = 0,
}) {
  c.updateFromMessageResponse(
    ConsultationMessageResponse.fromJson({
      'reply': 'x',
      'consultation': null,
      'time': {
        'first_free_remaining_seconds': firstFree,
        'premium_remaining_seconds': premium ? 3600 : 0,
        'earned_remaining_seconds': 0,
        'purchased_remaining_seconds': 0,
        'total_remaining_seconds': firstFree + (premium ? 3600 : 0),
        'window_active': false,
        'window_expires_at': null,
      },
      'quota': {
        'is_premium': premium,
        'monthly_limit': 8,
        'monthly_used': 0,
        'monthly_remaining': 8,
        'earned_available': 0,
        'first_free_available': firstFreeAvailable,
        'distress': distress,
        'period_start': '2026-11-01T00:00:00Z',
        'period_end': '2026-12-01T00:00:00Z',
      },
    }),
  );
}

Future<void> _pumpJournal(WidgetTester t, _Rig rig) async {
  await t.pumpWidget(
    ConsultationScope(
      controller: rig.controller,
      child: const MaterialApp(home: JournalScreen()),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ConsultationRecap', () {
    test('lecture JSON : points nettoyés, résultat inconnu ignoré', () {
      final r = ConsultationRecap.tryFromJson({
        ..._entry('r1'),
        'points': ['  Un.  ', '', 3, 'Deux.'],
        'outcome': 'peut-être',
      })!;
      expect(r.points, ['Un.', 'Deux.']);
      expect(r.outcome, isNull);
      expect(r.advisorId, 'luna');
    });

    test('sans id ou sans point : aucun résumé', () {
      expect(ConsultationRecap.tryFromJson({..._entry(''), 'id': ''}), isNull);
      expect(
        ConsultationRecap.tryFromJson({..._entry('r'), 'points': []}),
        isNull,
      );
      expect(ConsultationRecap.tryFromJson(null), isNull);
    });

    test('date du journal en français', () {
      expect(journalDayLabel('2026-11-01'), '1 nov. 2026');
      expect(journalDayLabel('2026-08-15'), '15 août 2026');
    });
  });

  group('Mon journal', () {
    testWidgets('liste les séances ; « C’est arrivé ? » envoie le résultat', (
      t,
    ) async {
      final rig = _rig(
        entries: [
          _entry('r1'),
          _entry('r2', outcome: 'no'),
        ],
      );
      await _pumpJournal(t, rig);
      expect(find.byKey(const Key('journal-entry-r1')), findsOneWidget);
      expect(find.text('Attends jeudi.'), findsNWidgets(2));

      await t.tap(find.byKey(const Key('journal-outcome-r1-yes')));
      await t.pumpAndSettle();
      expect(
        rig.posts.single,
        contains('/api/consultation/journal/r1/outcome'),
      );
      expect(rig.posts.single, contains('"outcome":"yes"'));

      // Re-toucher la même réponse l'efface.
      await t.tap(find.byKey(const Key('journal-outcome-r2-no')));
      await t.pumpAndSettle();
      expect(rig.posts.last, contains('"outcome":null'));
    });

    testWidgets('vide : message d’attente', (t) async {
      await _pumpJournal(t, _rig());
      expect(find.byKey(const Key('journal-empty')), findsOneWidget);
    });

    testWidgets('erreur serveur : message et « Réessayer »', (t) async {
      await _pumpJournal(t, _rig(failJournal: true));
      expect(find.byKey(const Key('journal-error')), findsOneWidget);
      expect(find.text('Réessayer'), findsOneWidget);
    });
  });

  group('Fin de séance', () {
    test('proposée une seule fois par fil et par jour', () async {
      final day = DateTime(2026, 11, 1, 18);
      expect(await SessionEndSheet.shouldShow('c-1', now: day), isTrue);
      SharedPreferences.setMockInitialValues({
        'session_end_c-1_2026-11-01': true,
      });
      expect(await SessionEndSheet.shouldShow('c-1', now: day), isFalse);
      expect(await SessionEndSheet.shouldShow('c-2', now: day), isTrue);
      expect(
        await SessionEndSheet.shouldShow('c-1', now: DateTime(2026, 11, 2, 9)),
        isTrue,
      );
    });
  });

  group('Offre de bienvenue', () {
    test('compte gratuit avec ses minutes offertes : visible', () {
      final rig = _rig();
      _quota(rig.controller, firstFree: 1080);
      expect(hasWelcomeTime(rig.controller), isTrue);
      _quota(rig.controller, firstFreeAvailable: true);
      expect(hasWelcomeTime(rig.controller), isTrue);
    });

    test('Premium, minutes épuisées ou détresse : jamais', () {
      final rig = _rig();
      _quota(rig.controller, premium: true, firstFree: 600);
      expect(hasWelcomeTime(rig.controller), isFalse);
      _quota(rig.controller);
      expect(hasWelcomeTime(rig.controller), isFalse);
      _quota(rig.controller, firstFree: 1080, distress: true);
      expect(hasWelcomeTime(rig.controller), isFalse);
    });

    testWidgets('bandeau : minutes restantes, rien en détresse', (t) async {
      final rig = _rig();
      _quota(rig.controller, firstFree: 1080);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WelcomeTimeBanner(consultation: rig.controller)),
        ),
      );
      expect(find.byKey(const Key('welcome-time-banner')), findsOneWidget);
      expect(find.textContaining('5 réponses offertes'), findsOneWidget);

      _quota(rig.controller, firstFree: 1080, distress: true);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WelcomeTimeBanner(consultation: rig.controller)),
        ),
      );
      expect(find.byKey(const Key('welcome-time-banner')), findsNothing);
    });

    testWidgets('pastille du temps : aucun « + » ni feuille en détresse', (
      t,
    ) async {
      final rig = _rig();
      _quota(rig.controller, firstFree: 600, distress: true);
      await t.pumpWidget(
        ConsultationScope(
          controller: rig.controller,
          child: MaterialApp(
            home: Scaffold(
              body: Center(child: HomeTimePill(consultation: rig.controller)),
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('home-time-recharge')), findsNothing);
      await t.tap(find.byKey(const Key('home-time-pill')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('recharge-sheet')), findsNothing);
    });
  });
}
