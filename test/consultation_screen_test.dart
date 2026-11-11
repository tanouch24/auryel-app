import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/advisor_audio.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/advisor_selector_screen.dart';
import 'package:auryel/screens/chat_screen.dart';
import 'package:auryel/screens/consultation_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/widgets/main_nav_scope.dart';

// ===========================================================================
// 01/11/2026 — onglet CONSULTATION = annuaire : fils en cours + 10 guides.
// Aucun fil n'est rouvert automatiquement ; consulter un guide ne change
// jamais le guide attitré (aucun changeAdvisor, aucun PATCH profil).
// ===========================================================================

class _FakeAudio implements AdvisorAudio {
  @override
  Future<void> play(
    String assetPath, {
    Duration fadeIn = Duration.zero,
  }) async {}
  @override
  Future<void> stop() async {}
  @override
  void dispose() {}
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> _summary({
  required String id,
  required String advisorId,
  bool windowActive = false,
  Object? preview = 'dernier message',
}) => {
  'id': id,
  'advisor_id': advisorId,
  'started_at': '2026-09-01T10:00:00Z',
  'last_activity_at': '2026-09-01T10:05:00Z',
  'window_active': windowActive,
  'preview': ?preview,
};

Map<String, dynamic> _openBody({
  required String id,
  required String advisorId,
}) => {
  'consultation': {
    'id': id,
    'advisor_id': advisorId,
    'started_at': '2026-09-01T10:00:00Z',
    'expires_at': '2026-09-01T12:00:00Z',
    'credit_source': 'time',
    'opened_now': true,
  },
};

typedef _Rig = ({
  ConsultationController controller,
  AuthController auth,
  List<String> hits,
  List<Map<String, dynamic>> openBodies,
  List<Uri> messageGets,
});

_Rig _rig({List<Map<String, dynamic>> list = const [], String? token = 'tok'}) {
  final hits = <String>[];
  final openBodies = <Map<String, dynamic>>[];
  final messageGets = <Uri>[];
  var current = List<Map<String, dynamic>>.from(list);

  final client = ApiClient(
    httpClient: MockClient((req) async {
      hits.add('${req.method} ${req.url.path}');
      final path = req.url.path;
      if (path == '/api/consultation/list') {
        return _json({'consultations': current});
      }
      if (path == '/api/consultation/open') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        openBodies.add(body);
        final advisorId = body['advisor_id'] as String;
        final id = 'c-new-$advisorId';
        current = [
          ...current,
          _summary(id: id, advisorId: advisorId, preview: null),
        ];
        return _json(_openBody(id: id, advisorId: advisorId));
      }
      if (path == '/api/consultation/messages') {
        messageGets.add(req.url);
        final wanted = req.url.queryParameters['consultation_id'];
        return _json({'consultation_id': wanted, 'messages': <dynamic>[]});
      }
      if (path == '/api/consultation/state') {
        return _json({'consultation': null, 'quota': null});
      }
      return _json({}, 404);
    }),
    baseUrl: 'http://test.local',
  );
  final capi = ConsultationApi(client);
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore(token),
    ),
    profileApi: ProfileApi(client),
    consultationApi: capi,
    tirageApi: TirageApi(client),
  );
  final controller = ConsultationController(api: capi, auth: auth);
  addTearDown(controller.dispose);
  return (
    controller: controller,
    auth: auth,
    hits: hits,
    openBodies: openBodies,
    messageGets: messageGets,
  );
}

AuryelState _state() => AuryelState(
  repository: LocalOnboardingRepository(),
  initial: OnboardingRecord(
    userId: 'u',
    selectedAdvisor: 'Séléna', // ne doit JAMAIS servir à reprendre un fil
    firstName: 'N',
    birthDate: DateTime(1994, 1, 1),
    portraitData: 'x',
    portraitFeedback: 'y',
    onboardingCompleted: true,
  ),
);

Future<void> _pump(
  WidgetTester t,
  _Rig rig, {
  int currentIndex = kTabConsultation,
  List<int>? tabTaps,
  bool showBack = false,
}) {
  return t.pumpWidget(
    AuthScope(
      controller: rig.auth,
      child: ConsultationScope(
        controller: rig.controller,
        child: AuryelStateScope(
          state: _state(),
          child: MaterialApp(
            home: MainNavScope(
              goToTab: tabTaps?.add ?? (_) {},
              currentIndex: currentIndex,
              child: Scaffold(
                body: ConsultationScreen(
                  audioOverride: _FakeAudio(),
                  showBack: showBack,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('1 titre « Consulter » + refresh au chargement', (t) async {
    final rig = _rig();
    await _pump(t, rig);
    await t.pumpAndSettle();
    expect(find.text('Consulter'), findsWidgets);
    expect(find.byKey(const Key('consultation-directory')), findsOneWidget);
    expect(rig.hits, contains('GET /api/consultation/list'));
  });

  testWidgets('retour visible seulement quand l’écran est ouvert par-dessus', (
    t,
  ) async {
    await _pump(t, _rig());
    await t.pumpAndSettle();
    expect(find.byKey(const Key('consultation-back-button')), findsNothing);
    await _pump(t, _rig(), showBack: true);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('consultation-back-button')), findsOneWidget);
  });

  testWidgets('2/3 aucun fil : pas de section « En cours », les 10 guides '
      'avec « Consulter », le guide attitré en premier', (t) async {
    final rig = _rig(list: const []);
    await _pump(t, rig);
    await t.pumpAndSettle();
    expect(find.text('EN COURS'), findsNothing);
    expect(find.text('TOUS LES GUIDES'), findsOneWidget);
    expect(find.text('TON GUIDE'), findsOneWidget);
    final first = t.getRect(find.byKey(const Key('consultation-guide-selena')));
    final second = t.getRect(find.byKey(const Key('consultation-guide-luna')));
    expect(first.top, lessThan(second.top));
    expect(find.text('Demander un autre avis'), findsNothing);
  });

  testWidgets('4/5/6 « En cours » liste chaque fil connu avec son aperçu', (
    t,
  ) async {
    final rig = _rig(
      list: [
        _summary(id: 'c-ezra', advisorId: 'ezra', preview: 'aperçu Ezra'),
        _summary(
          id: 'c-selena',
          advisorId: 'selena',
          preview: 'aperçu Séléna',
          windowActive: true,
        ),
      ],
    );
    await _pump(t, rig);
    await t.pumpAndSettle();

    expect(find.text('EN COURS'), findsOneWidget);
    expect(find.text('aperçu Séléna'), findsOneWidget);
    expect(find.text('aperçu Ezra'), findsOneWidget);
    expect(find.text('En cours'), findsOneWidget);
  });

  testWidgets('7/8/9/10 tap d’un fil en cours -> ChatScreen de CE fil', (
    t,
  ) async {
    final rig = _rig(
      list: [
        _summary(id: 'c-ezra', advisorId: 'ezra', preview: 'aperçu Ezra'),
        _summary(id: 'c-selena', advisorId: 'selena', preview: 'aperçu S'),
      ],
    );
    await _pump(t, rig);
    await t.pumpAndSettle();

    await t.tap(find.text('aperçu S'));
    await t.pumpAndSettle();
    final chat = t.widget<ChatScreen>(find.byType(ChatScreen));
    expect(chat.consultationId, 'c-selena');
    expect(chat.advisor.guideKey, 'selena');
    expect(rig.messageGets.last.queryParameters['consultation_id'], 'c-selena');
  });

  testWidgets('11 un fil d’un guide inconnu n’est pas présenté', (t) async {
    final rig = _rig(
      list: [_summary(id: 'c-x', advisorId: 'inconnu_xyz', preview: 'zzz')],
    );
    await _pump(t, rig);
    await t.pumpAndSettle();

    expect(find.byType(ChatScreen), findsNothing);
    expect(find.text('zzz'), findsNothing);
    expect(find.text('EN COURS'), findsNothing);
  });

  testWidgets('filtre par thème : « Tarot » ne garde que les guides du tarot', (
    t,
  ) async {
    await _pump(t, _rig());
    await t.pumpAndSettle();
    // 11/11/2026 : textes plus grands (lisibilité) -> la puce peut être
    // hors de la zone construite de la liste horizontale : on fait défiler.
    await t.dragUntilVisible(
      find.byKey(const Key('consultation-filter-tarot')),
      find
          .byWidgetPredicate(
            (w) => w is ListView && w.scrollDirection == Axis.horizontal,
          )
          .first,
      const Offset(-120, 0),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('consultation-filter-tarot')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('consultation-guide-myriam')), findsOneWidget);
    expect(find.byKey(const Key('consultation-guide-luna')), findsNothing);
    await t.dragUntilVisible(
      find.byKey(const Key('consultation-filter-all')),
      find
          .byWidgetPredicate(
            (w) => w is ListView && w.scrollDirection == Axis.horizontal,
          )
          .first,
      const Offset(120, 0),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('consultation-filter-all')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('consultation-guide-luna')), findsOneWidget);
  });

  testWidgets('« Consulter » un autre guide ouvre SON fil, sans changer de '
      'guide attitré (aucun PATCH profil)', (t) async {
    final rig = _rig();
    await _pump(t, rig);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('consultation-consult-luna')));
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 200));
    await t.pumpAndSettle();

    expect(rig.openBodies.single, {'advisor_id': 'luna'});
    final chat = t.widget<ChatScreen>(find.byType(ChatScreen));
    expect(chat.advisor.guideKey, 'luna');
    expect(rig.hits.any((h) => h.contains('profile')), isFalse);
  });

  testWidgets('12/13 aucun second avis ni sélecteur dans Consultation', (
    t,
  ) async {
    final rig = _rig(
      list: [_summary(id: 'c-ezra', advisorId: 'ezra')],
    );
    await _pump(t, rig);
    await t.pumpAndSettle();

    expect(find.text('Demander un autre avis'), findsNothing);
    expect(find.text('Choisir un guide'), findsNothing);
    expect(find.byType(AdvisorSelectorScreen), findsNothing);
  });

  testWidgets('14/15 « Consulter » du guide attitré ouvre son fil sans PATCH '
      'profil', (t) async {
    final rig = _rig(
      list: [_summary(id: 'c-ezra', advisorId: 'ezra')],
    );
    await _pump(t, rig);
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('consultation-consult-selena')));
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 200));
    await t.pumpAndSettle();

    expect(rig.openBodies.single, {'advisor_id': 'selena'});
    final chat = t.widget<ChatScreen>(find.byType(ChatScreen));
    expect(chat.consultationId, 'c-new-selena');
    expect(chat.advisor.guideKey, 'selena');
    expect(rig.hits.any((h) => h.contains('profile')), isFalse);
  });

  testWidgets('16/28 retour du chat -> ANNUAIRE, refresh, aucun fil rouvert '
      'automatiquement', (t) async {
    final rig = _rig(
      list: [_summary(id: 'c-selena', advisorId: 'selena', preview: 'p')],
    );
    await _pump(t, rig);
    await t.pumpAndSettle();

    await t.tap(find.text('p'));
    await t.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);

    final listGetsBefore = rig.hits
        .where((h) => h == 'GET /api/consultation/list')
        .length;

    await t.tap(find.byKey(const Key('chat-back-button')));
    await t.pumpAndSettle();

    expect(find.byKey(const Key('consultation-directory')), findsOneWidget);
    expect(find.byType(ChatScreen), findsNothing);
    expect(
      rig.hits.where((h) => h == 'GET /api/consultation/list').length,
      greaterThan(listGetsBefore),
    );
  });

  testWidgets('29 temps disponible affiché (pastille)', (t) async {
    final rig = _rig(
      list: [_summary(id: 'c-ezra', advisorId: 'ezra')],
    );
    await _pump(t, rig);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('home-time-pill')), findsOneWidget);
  });

  testWidgets('30 aucun ancien CTA « Reprendre » (nu) dans l\'onglet', (
    t,
  ) async {
    final rig = _rig(
      list: [_summary(id: 'c-ezra', advisorId: 'ezra')],
    );
    await _pump(t, rig);
    await t.pumpAndSettle();
    expect(find.text('Reprendre'), findsNothing);
    expect(find.text('Reprendre ma consultation'), findsNothing);
  });

  for (final w in const [360.0, 384.0, 430.0]) {
    testWidgets('17 aucun overflow à ${w.toInt()} dp', (t) async {
      t.view.devicePixelRatio = 1.0;
      t.view.physicalSize = Size(w, 820);
      addTearDown(t.view.reset);
      final rig = _rig(
        list: [
          _summary(id: 'c-ezra', advisorId: 'ezra'),
          _summary(id: 'c-selena', advisorId: 'selena', windowActive: true),
        ],
      );
      await _pump(t, rig);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
