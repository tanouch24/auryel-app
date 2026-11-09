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
import 'package:auryel/api/unread_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/consultation.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/streak_sync.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/chat_screen.dart';
import 'package:auryel/screens/home_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/state/unread_controller.dart';
import 'package:auryel/widgets/home_guide_card.dart';
import 'package:auryel/widgets/main_nav_scope.dart';

// ===========================================================================
// Accueil 22/10/2026 — carte du guide centrée sur la discussion en cours.
// ===========================================================================

const _cid = '11111111-1111-1111-1111-111111111111';

http.Response _json(Object b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Faux serveur modifiable pendant le test (nouveau message du guide…).
class _Server {
  bool hasThread = true;
  List<Map<String, Object?>> messages = [];
  int unread = 0;
  final List<String> calls = [];
  int messagePosts = 0;
  int markReads = 0;

  Future<http.Response> handle(http.Request req) async {
    final p = req.url.path;
    calls.add('${req.method} $p');
    switch (p) {
      case '/api/consultation/list':
        return _json({
          'consultations': [
            if (hasThread)
              {
                'id': _cid,
                'advisor_id': 'selena',
                'started_at': '2026-10-20T08:00:00Z',
                'last_activity_at': DateTime.now().toUtc().toIso8601String(),
                'window_active': false,
                'preview': messages.isEmpty
                    ? ''
                    : messages.last['content'].toString(),
              },
          ],
        });
      case '/api/consultation/messages':
        return _json({'consultation_id': _cid, 'messages': messages});
      case '/api/consultation/open':
        hasThread = true;
        return _json({
          'consultation': {
            'id': _cid,
            'advisor_id': 'selena',
            'started_at': '2026-10-22T08:00:00Z',
            'expires_at': null,
            'seconds_remaining': 1200,
            'credit_source': 'time',
            'opened_now': true,
          },
        });
      case '/api/app/unread':
        return _json({
          'counts': {'consultation': unread, 'wellbeing': 0},
        });
      case '/api/app/unread/read':
        markReads++;
        unread = 0;
        return _json({'ok': true});
      case '/api/consultation/message':
        messagePosts++;
        return _json({}, 500);
    }
    return _json({}, 404);
  }
}

Map<String, Object?> _msg(String role, String content, Duration ago) => {
  'role': role,
  'content': content,
  'timestamp': DateTime.now().toUtc().subtract(ago).toIso8601String(),
};

typedef _Rig = ({
  ConsultationController consultation,
  UnreadController unread,
  AuthController auth,
});

_Rig _rig(_Server server, {bool distress = false, int seconds = 1200}) {
  final client = ApiClient(
    httpClient: MockClient(server.handle),
    baseUrl: 'http://test.local',
  );
  final api = ConsultationApi(client);
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore('tok'),
    ),
    profileApi: ProfileApi(client),
    consultationApi: api,
    tirageApi: TirageApi(client),
  );
  final consultation = ConsultationController(api: api, auth: auth)
    ..updateFromMessageResponse(
      ConsultationMessageResponse.fromJson({
        'reply': 'x',
        'consultation': null,
        'time': {
          'first_free_remaining_seconds': 0,
          'premium_remaining_seconds': 0,
          'purchased_remaining_seconds': seconds,
          'total_remaining_seconds': seconds,
          'window_active': false,
          'window_expires_at': null,
        },
        'quota': {
          'is_premium': false,
          'monthly_limit': 0,
          'monthly_used': 0,
          'monthly_remaining': 0,
          'earned_available': 0,
          'first_free_available': false,
          'distress': distress,
          'period_start': '2026-10-01T00:00:00Z',
          'period_end': '2026-11-01T00:00:00Z',
        },
      }),
    );
  final unread = UnreadController(
    api: UnreadApi(client),
    tokenProvider: () async => 'tok',
  );
  addTearDown(consultation.dispose);
  addTearDown(unread.dispose);
  return (consultation: consultation, unread: unread, auth: auth);
}

Future<void> _pump(WidgetTester t, _Rig rig, {List<int>? tabs}) async {
  await t.runAsync(rig.unread.refresh);
  await t.pumpWidget(
    AuthScope(
      controller: rig.auth,
      child: UnreadScope(
        controller: rig.unread,
        child: ConsultationScope(
          controller: rig.consultation,
          child: AuryelStateScope(
            state: AuryelState(
              repository: LocalOnboardingRepository(),
              initial: OnboardingRecord(
                userId: 'u',
                selectedAdvisor: 'Séléna',
                firstName: 'Camille',
                birthDate: DateTime(1994, 1, 1),
                portraitData: 'x',
                portraitFeedback: 'y',
                onboardingCompleted: true,
              ),
            ),
            child: MaterialApp(
              home: MainNavScope(
                currentIndex: kTabHome,
                goToTab: (i) => tabs?.add(i),
                child: const Scaffold(body: HomeScreen()),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StreakSync.instance.view.value = StreakView.empty;
  });

  group('guideRelativeTime', () {
    final now = DateTime(2026, 10, 22, 12);
    test('minutes, heures, hier, jours', () {
      expect(
        guideRelativeTime(now.subtract(const Duration(seconds: 20)), now: now),
        'à l’instant',
      );
      expect(
        guideRelativeTime(now.subtract(const Duration(minutes: 5)), now: now),
        'il y a 5 min',
      );
      expect(
        guideRelativeTime(now.subtract(const Duration(hours: 3)), now: now),
        'il y a 3 h',
      );
      expect(
        guideRelativeTime(now.subtract(const Duration(hours: 30)), now: now),
        'hier',
      );
      expect(
        guideRelativeTime(now.subtract(const Duration(days: 4)), now: now),
        'il y a 4 jours',
      );
    });
  });

  testWidgets('aucune discussion : « t’attend », 6 thèmes sous la carte ; un '
      'thème ouvre la discussion avec le champ prérempli, jamais envoyé', (
    t,
  ) async {
    final server = _Server()..hasThread = false;
    final rig = _rig(server);
    final tabs = <int>[];
    await _pump(t, rig, tabs: tabs);

    expect(find.text('Séléna t’attend'), findsOneWidget);
    for (final key in ['amour', 'ex', 'travail', 'argent']) {
      expect(find.byKey(Key('home-theme-$key')), findsOneWidget);
    }
    expect(find.text('Commencer ma consultation'), findsOneWidget);
    expect(find.byKey(const Key('home-guide-unread-badge')), findsNothing);
    expect(find.byKey(const Key('home-guide-last-message')), findsNothing);

    await t.tap(find.byKey(const Key('home-theme-travail')));
    await t.pumpAndSettle();

    expect(server.calls, contains('POST /api/consultation/open'));
    expect(find.byType(ChatScreen), findsOneWidget);
    final field = t.widget<TextField>(find.byType(TextField));
    expect(
      field.controller!.text,
      // ChatScreen rogne le brouillon reçu (même phrase que ses amorces).
      'J’aimerais que tu regardes ma situation au travail…',
    );
    expect(server.messagePosts, 0);
    expect(tabs, isEmpty);
  });

  testWidgets('message du guide non lu : statut, badge, bulle, « Répondre à » '
      'ouvre CE fil et marque lu', (t) async {
    final server = _Server()
      ..messages = [
        _msg('user', 'Il ne répond plus.', const Duration(days: 1)),
        _msg(
          'assistant',
          'Je repensais à ce que tu m’as dit sur Julien.',
          const Duration(minutes: 5),
        ),
      ]
      ..unread = 1;
    final rig = _rig(server);
    await _pump(t, rig);

    expect(find.text('votre échange, il y a 5 min'), findsOneWidget);
    expect(find.text('1 nouveau message'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('home-guide-last-message')),
        matching: find.textContaining('Julien', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(find.text('Reprendre avec Séléna'), findsOneWidget);
    expect(find.byKey(const Key('home-guide-starters')), findsNothing);

    await t.tap(find.text('Reprendre avec Séléna'));
    await t.pumpAndSettle();
    final chat = t.widget<ChatScreen>(find.byType(ChatScreen));
    expect(chat.consultationId, _cid);
    expect(chat.initialMessage, isNull);
    expect(server.markReads, greaterThanOrEqualTo(1));
    expect(server.calls, isNot(contains('POST /api/consultation/open')));
    expect(server.messagePosts, 0);
  });

  testWidgets('discussion lue, dernier mot de l’utilisatrice : « disponible », '
      '« Toi : », « Continuer la discussion », aucun badge', (t) async {
    final server = _Server()
      ..messages = [
        _msg('assistant', 'Laisse-lui du temps.', const Duration(hours: 2)),
        _msg('user', 'Merci, je te dis.', const Duration(minutes: 1)),
      ];
    await _pump(t, _rig(server));

    expect(find.text('disponible'), findsOneWidget);
    expect(find.textContaining('Toi : ', findRichText: true), findsOneWidget);
    expect(find.text('Continuer la discussion'), findsOneWidget);
    expect(find.byKey(const Key('home-guide-unread-badge')), findsNothing);
  });

  testWidgets('nouveau message reçu (compteur non-lus rafraîchi par la '
      'notification) : la carte affiche tout de suite le nouveau mot', (
    t,
  ) async {
    final server = _Server()
      ..messages = [
        _msg('user', 'Merci, je te dis.', const Duration(hours: 3)),
      ];
    final rig = _rig(server);
    await _pump(t, rig);
    expect(find.text('Continuer la discussion'), findsOneWidget);

    // Le serveur écrit le petit mot du guide puis envoie la notification ;
    // l'app rafraîchit le compteur à la réception (main.dart).
    server.messages = [
      ...server.messages,
      _msg(
        'assistant',
        'Petit mot : comment s’est passée ta semaine ?',
        Duration.zero,
      ),
    ];
    server.unread = 1;
    await t.runAsync(rig.unread.refresh);
    await t.pumpAndSettle();
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pumpAndSettle();

    expect(find.text('1 nouveau message'), findsOneWidget);
    expect(find.text('Reprendre avec Séléna'), findsOneWidget);
    expect(
      find.textContaining('comment s’est passée', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('retour au premier plan : la carte relit le fil', (t) async {
    final server = _Server()
      ..messages = [_msg('user', 'Bonne nuit.', const Duration(hours: 9))];
    final rig = _rig(server);
    await _pump(t, rig);
    expect(find.text('disponible'), findsOneWidget);

    server.messages = [
      ...server.messages,
      _msg(
        'assistant',
        'Bonjour, une pensée pour toi ce matin.',
        const Duration(minutes: 2),
      ),
    ];
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pumpAndSettle();

    expect(find.text('votre échange, il y a 2 min'), findsOneWidget);
    expect(
      find.textContaining('une pensée pour toi', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('pastille : temps et série ; « + » vers les tarifs, '
      'jamais en détresse', (t) async {
    StreakSync.instance.view.value = const StreakView(
      current: 4,
      best: 4,
      activeToday: true,
      fromServer: true,
    );
    await _pump(t, _rig(_Server()..hasThread = false, seconds: 120));
    // 01/11/2026 : pastille en haut à droite (série + temps + « + »).
    expect(find.text('2 min'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('home-streak')),
        matching: find.text('4'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('home-time-recharge')), findsOneWidget);

    await _pump(
      t,
      _rig(_Server()..hasThread = false, seconds: 120, distress: true),
    );
    // Détresse : le temps reste lisible, mais aucun accès aux tarifs.
    expect(find.text('2 min'), findsOneWidget);
    expect(find.byKey(const Key('home-time-recharge')), findsNothing);
  });
}
