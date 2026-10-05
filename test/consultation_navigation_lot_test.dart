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
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/chat_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/widgets/main_nav_shell.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'onboarding handoff keeps Consultation open inside normal navigation',
    (tester) async {
      final client = ApiClient(
        httpClient: MockClient((request) async {
          switch (request.url.path) {
            case '/api/consultation/list':
              return _json({'consultations': <dynamic>[]});
            case '/api/consultation/open':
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

      expect(find.byType(ChatScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(ChatScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.text('Accueil'), findsOneWidget);
      expect(find.text('Explorer'), findsOneWidget);
      expect(find.text('Consultation'), findsOneWidget);
      expect(find.text('Réveil'), findsOneWidget);
      expect(find.text('Profil'), findsOneWidget);
    },
  );
}
