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
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/consultation_intro.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/chat_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/widgets/advisors_carousel.dart';
import 'package:auryel/widgets/main_nav_shell.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'first consultation back exits to Home and preserves its guide and thread',
    (tester) async {
      var openRequests = 0;
      var userMessageRequests = 0;
      final client = ApiClient(
        httpClient: MockClient((request) async {
          switch (request.url.path) {
            case '/api/account':
              return _json({
                'user_id': 'user-luna',
                'email': 'test@example.com',
              });
            case '/api/consultation/list':
              return _json({'consultations': <dynamic>[]});
            case '/api/consultation/open':
              openRequests++;
              return _json({
                'consultation': {
                  'id': 'thread-luna',
                  'advisor_id': 'luna',
                  'started_at': '2026-10-01T10:00:00Z',
                  'expires_at': '2026-10-01T12:00:00Z',
                  'credit_source': 'time',
                  'opened_now': true,
                },
              });
            case '/api/consultation/messages':
              return _json({
                'consultation_id': 'thread-luna',
                'messages': <dynamic>[],
              });
            case '/api/consultation/message':
              userMessageRequests++;
              return _json({
                'message': {'text': 'ok'},
              });
            case '/api/consultation/state':
              return _json({'consultation': null, 'quota': null});
            default:
              return _json({}, 404);
          }
        }),
        baseUrl: 'http://test.local',
      );
      final auth = AuthController(
        repository: AuthRepository(
          api: AuthApi(client),
          tokenStore: InMemoryTokenStore('token'),
        ),
        profileApi: ProfileApi(client),
        consultationApi: ConsultationApi(client),
        tirageApi: TirageApi(client),
      );
      final controller = ConsultationController(
        api: auth.consultationApi,
        auth: auth,
      );
      addTearDown(() {
        controller.dispose();
        auth.dispose();
      });
      await auth.restore();

      await tester.pumpWidget(
        AuthScope(
          controller: auth,
          child: ConsultationScope(
            controller: controller,
            child: AuryelStateScope(
              state: AuryelState(
                repository: LocalOnboardingRepository(),
                initial: OnboardingRecord(
                  userId: 'user-luna',
                  selectedAdvisor: 'Luna',
                  firstName: 'Test',
                  birthDate: DateTime(1990, 1, 1),
                  portraitData: 'portrait',
                  portraitFeedback: 'ok',
                  onboardingCompleted: true,
                ),
              ),
              child: const MaterialApp(
                home: MainNavShell(
                  initialTabIndex: kTabConsultation,
                  initialConsultationAdvisorId: 'luna',
                  initialConsultationOnboardingEntry: true,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.byKey(const Key('chat-back-button')), findsOneWidget);
      expect(
        find.textContaining('C’est Luna. Avec moi, pas de fausse consolation.'),
        findsOneWidget,
      );
      expect(
        userMessageRequests,
        0,
        reason: 'intro et messages automatiques restent gratuits',
      );
      expect(openRequests, 1);

      await tester.tap(find.byKey(const Key('chat-back-button')));
      await tester.pumpAndSettle();

      expect(find.byType(ChatScreen), findsNothing);
      expect(
        tester.widget<MainNavScope>(find.byType(MainNavScope)).currentIndex,
        kTabHome,
      );
      expect(find.byKey(const Key('home-guide-hero')), findsOneWidget);
      expect(find.byKey(const Key('auryel-bottom-tab-bar')), findsOneWidget);
      expect(find.text('Accueil'), findsOneWidget);
      expect(find.text('Expériences'), findsOneWidget);
      expect(find.text('Consultation'), findsOneWidget);
      expect(find.text('Tarifs'), findsOneWidget);
      expect(find.text('Mon jour'), findsOneWidget);
      expect(openRequests, 1, reason: 'le retour ne doit pas rouvrir le fil');
      expect(userMessageRequests, 0);
      expect(
        AuryelStateScope.of(
          tester.element(find.byKey(const Key('home-guide-hero'))),
        ).selectedAdvisor,
        'Luna',
      );
    },
  );

  testWidgets('regular chat back keeps its previous route', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ChatScreen(advisor: advisorByGuideKey('luna')!),
                  ),
                ),
                child: const Text('Ouvrir la conversation'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Ouvrir la conversation'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-back-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('chat-back-button')));
    await tester.pumpAndSettle();

    expect(find.text('Ouvrir la conversation'), findsOneWidget);
    expect(find.byType(ChatScreen), findsNothing);
  });
}
