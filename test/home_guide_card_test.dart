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
import 'package:auryel/widgets/gold_button.dart';
import 'package:auryel/widgets/home_guide_card.dart';
import 'package:auryel/widgets/main_nav_scope.dart';

// ===========================================================================
// Accueil 22/10/2026 — carte du guide centrée sur la discussion en cours.
// 11/11/2026 : accueil refait (maquette écran 6) : carte « Retrouve / Parle à ».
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

_Rig _rig(
  _Server server, {
  bool distress = false,
  int seconds = 1200,
  bool active = false,
}) {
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
        // 11/11/2026 : une consultation à reprendre pilote « Retrouve … ».
        'consultation': active
            ? {
                'id': _cid,
                'advisor_id': 'selena',
                'started_at': '2026-10-20T08:00:00Z',
                'expires_at': null,
                'seconds_remaining': seconds,
                'credit_source': 'time',
              }
            : null,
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

  // 11/11/2026 : accueil refait (maquette écran 6). L'ancienne carte
  // (statut « votre échange, il y a… », dernière bulle, badge des non-lus,
  // « Répondre à… », sujets, pastille de temps) n'est plus montée : les tests
  // ci-dessous vérifient la nouvelle carte unique « Retrouve / Parle à ».

  testWidgets('aucune consultation : « Parle à Séléna », un seul bouton doré '
      '« Commencer ma consultation » qui ouvre la discussion, jamais envoyé, '
      'sans changer d’onglet ; plus de sujets', (t) async {
    final server = _Server()..hasThread = false;
    final rig = _rig(server);
    final tabs = <int>[];
    await _pump(t, rig, tabs: tabs);

    expect(find.byKey(const Key('home-guide-hero')), findsOneWidget);
    expect(find.text('Parle à Séléna'), findsOneWidget);
    expect(find.text('Pose ta question, Séléna garde le fil.'), findsOneWidget);
    expect(find.text('Commencer ma consultation'), findsOneWidget);
    expect(find.byType(AuryelGoldButton), findsOneWidget);
    for (final key in ['amour', 'ex', 'travail', 'argent']) {
      expect(find.byKey(Key('home-theme-$key')), findsNothing);
    }
    expect(find.byKey(const Key('home-guide-unread-badge')), findsNothing);
    expect(find.byKey(const Key('home-guide-last-message')), findsNothing);

    final cta = find.byKey(const Key('home-guide-consultation-cta'));
    await t.ensureVisible(cta);
    await t.tap(cta);
    await t.pumpAndSettle();

    expect(server.calls, contains('POST /api/consultation/open'));
    final chat = t.widget<ChatScreen>(find.byType(ChatScreen));
    expect(chat.consultationId, _cid);
    expect(chat.initialMessage, isNull);
    expect(server.messagePosts, 0);
    expect(tabs, isEmpty);
  });

  testWidgets('message du guide non lu : « Séléna t’a répondu. » et '
      '« Reprendre ma consultation » ouvre le fil, sans badge ni bulle', (
    t,
  ) async {
    final server = _Server()
      ..messages = [
        _msg(
          'assistant',
          'Je repensais à ce que tu m’as dit sur Julien.',
          const Duration(minutes: 5),
        ),
      ]
      ..unread = 1;
    final rig = _rig(server, active: true);
    await _pump(t, rig);

    expect(find.text('Retrouve Séléna'), findsOneWidget);
    expect(
      t.widget<Text>(find.byKey(const Key('home-retrouve-sous-titre'))).data,
      'Séléna t’a répondu.',
    );
    expect(find.text('Reprendre ma consultation'), findsOneWidget);
    expect(find.byType(AuryelGoldButton), findsOneWidget);
    expect(find.byKey(const Key('home-guide-unread-badge')), findsNothing);
    expect(find.byKey(const Key('home-guide-last-message')), findsNothing);
    expect(find.textContaining('Julien', findRichText: true), findsNothing);

    final cta = find.byKey(const Key('home-guide-consultation-cta'));
    await t.ensureVisible(cta);
    await t.tap(cta);
    await t.pumpAndSettle();
    final chat = t.widget<ChatScreen>(find.byType(ChatScreen));
    expect(chat.consultationId, _cid);
    expect(chat.initialMessage, isNull);
    expect(server.messagePosts, 0);
  });

  testWidgets('consultation lue : « Ta consultation est prête à reprendre. »', (
    t,
  ) async {
    final server = _Server()
      ..messages = [
        _msg('user', 'Merci, je te dis.', const Duration(minutes: 1)),
      ];
    await _pump(t, _rig(server, active: true));

    expect(find.text('Retrouve Séléna'), findsOneWidget);
    expect(find.text('Ta consultation est prête à reprendre.'), findsOneWidget);
    expect(find.text('Reprendre ma consultation'), findsOneWidget);
    expect(find.text('Continuer la discussion'), findsNothing);
    expect(find.text('disponible'), findsNothing);
  });

  testWidgets('nouveau message reçu (compteur non-lus rafraîchi par la '
      'notification) : le sous-titre passe tout de suite à « t’a répondu »', (
    t,
  ) async {
    final server = _Server();
    final rig = _rig(server, active: true);
    await _pump(t, rig);
    expect(find.text('Ta consultation est prête à reprendre.'), findsOneWidget);

    server.unread = 1;
    await t.runAsync(rig.unread.refresh);
    await t.pumpAndSettle();

    expect(find.text('Séléna t’a répondu.'), findsOneWidget);
    expect(find.text('Reprendre ma consultation'), findsOneWidget);
  });

  testWidgets('aucun temps, série ni « + » sur l’accueil, même en détresse', (
    t,
  ) async {
    StreakSync.instance.view.value = const StreakView(
      current: 4,
      best: 4,
      activeToday: true,
      fromServer: true,
    );
    await _pump(t, _rig(_Server()..hasThread = false, seconds: 120));
    expect(find.byKey(const Key('home-time-pill')), findsNothing);
    expect(find.text('2 min'), findsNothing);
    expect(find.byKey(const Key('home-streak')), findsNothing);
    expect(find.byKey(const Key('home-time-recharge')), findsNothing);
    expect(find.text('BONJOUR CAMILLE'), findsOneWidget);

    await _pump(
      t,
      _rig(_Server()..hasThread = false, seconds: 120, distress: true),
    );
    expect(find.byKey(const Key('home-time-pill')), findsNothing);
    expect(find.text('2 min'), findsNothing);
    expect(find.byKey(const Key('home-time-recharge')), findsNothing);
  });

  // 11/11/2026 (parcours testé sur Samsung) : plus aucune réponse -> on ne
  // dit plus « prête à reprendre ». 12/11/2026 : le bouton ouvre la
  // conversation (question gardée + carte), plus l'onglet Tarifs.
  testWidgets('plus aucune réponse : « plus de réponses pour l’instant » et '
      '« Continuer avec Séléna » ouvre la conversation', (t) async {
    final server = _Server();
    final rig = _rig(server, active: true, seconds: 0);
    final tabs = <int>[];
    await _pump(t, rig, tabs: tabs);

    expect(find.text('Retrouve Séléna'), findsOneWidget);
    expect(
      t.widget<Text>(find.byKey(const Key('home-retrouve-sous-titre'))).data,
      'Tu n’as plus de réponses pour l’instant. Séléna garde le fil de ton '
      'histoire.',
    );
    expect(find.text('Reprendre ma consultation'), findsNothing);
    final cta = find.byKey(const Key('home-guide-consultation-cta'));
    await t.ensureVisible(cta);
    await t.tap(cta);
    await t.pumpAndSettle();
    expect(tabs, isEmpty);
    final chat = t.widget<ChatScreen>(find.byType(ChatScreen));
    expect(chat.consultationId, _cid);
  });

  testWidgets('plus aucune réponse mais détresse : aucune offre, '
      '« Reprendre ma consultation » reste', (t) async {
    final server = _Server();
    final rig = _rig(server, active: true, seconds: 0, distress: true);
    await _pump(t, rig);

    expect(find.text('Reprendre ma consultation'), findsOneWidget);
    expect(find.textContaining('plus de réponses'), findsNothing);
  });
}
