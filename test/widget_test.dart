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
import 'package:auryel/main.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';

/// AuthController de test : jeton initial optionnel + réponse HTTP contrôlée
/// (utilisé par les tests de splash).
AuthController _auth({
  String? token,
  http.Response Function(http.Request req)? respond,
  bool throwNetwork = false,
}) {
  final mock = MockClient((req) async {
    if (throwNetwork) throw http.ClientException('offline');
    return respond?.call(req) ?? http.Response('{}', 200);
  });
  final client = ApiClient(httpClient: mock, baseUrl: 'http://test.local');
  return AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore(token),
    ),
    profileApi: ProfileApi(client),
    consultationApi: ConsultationApi(client),
    tirageApi: TirageApi(client),
  );
}

/// AuthController + son TokenStore, piloté par un handler complet (tests OTP).
({AuthController auth, InMemoryTokenStore tokens}) _authFrom(
  Future<http.Response> Function(http.Request req) handler, {
  String? token,
}) {
  final tokens = InMemoryTokenStore(token);
  final client = ApiClient(
    httpClient: MockClient(handler),
    baseUrl: 'http://test.local',
  );
  return (
    auth: AuthController(
      repository: AuthRepository(api: AuthApi(client), tokenStore: tokens),
      profileApi: ProfileApi(client),
      consultationApi: ConsultationApi(client),
      tirageApi: TirageApi(client),
    ),
    tokens: tokens,
  );
}

AuryelState _onboardingState({
  bool completed = false,
  String? userId = 'temp_deadbeef',
  String? selectedAdvisor = 'Maïa',
  String? firstName = 'Nathanyel',
  DateTime? birthDate,
}) {
  return AuryelState(
    repository: LocalOnboardingRepository(),
    initial: OnboardingRecord(
      userId: userId,
      selectedAdvisor: selectedAdvisor,
      firstName: firstName,
      birthDate: birthDate ?? DateTime(1994, 1, 1),
      portraitData: 'texte',
      portraitFeedback: 'ok',
      onboardingCompleted: completed,
    ),
  );
}

AuryelState _completedOnboardingState({String userId = 'temp_deadbeef'}) =>
    _onboardingState(
      completed: true,
      userId: userId,
      selectedAdvisor: 'Séléna',
      firstName: 'Nina',
    );

/// Monte l'app complète avec un [ConsultationController] adossé au même
/// [AuthController] (F4). Le GET /state du boot n'est déclenché que si la
/// session est restaurée valide.
AuryelApp _app({required AuryelState state, required AuthController auth}) =>
    AuryelApp(
      state: state,
      auth: auth,
      consultation: ConsultationController(
        api: auth.consultationApi,
        auth: auth,
      ),
    );

Future<void> _bootSplash(WidgetTester tester) async {
  // Le splash Flutter ne contient plus de délai artificiel : le splash natif
  // laisse place dès que la restauration et le routage sont prêts.
  await tester.pump();
  await tester.pumpAndSettle();
}

http.Response _json(Map<String, dynamic> body, [int status = 200]) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

const _emailScreenMarker = 'Bon retour';
final _homeMarker = find.byKey(const Key('home-guide-hero'));

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'ai_consent.accepted_version': 1,
    }),
  );

  // =========================================================================
  // SPLASH — routage (inchangé F1)
  // =========================================================================
  testWidgets(
    'Splash : nouvel utilisateur -> entrée en 4 écrans (question d’abord)',
    (tester) async {
      final state = AuryelState(repository: LocalOnboardingRepository());
      await tester.pumpWidget(_app(state: state, auth: _auth()));
      await _bootSplash(tester);
      // 17/11/2026 : « Qu'est-ce qui t'amène ? » d'abord, puis les jeux.
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        find.text('Qu’est-ce qui t’amène aujourd’hui\u00a0?'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('arrivee-amour')), findsOneWidget);
      expect(find.text('Choisis ton guide'), findsNothing);
    },
  );

  testWidgets(
    'Splash : jeux déjà faits -> entrée en 4 écrans (question d’abord)',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'onboarding_jeux_faits_v1': true,
      });
      final state = AuryelState(repository: LocalOnboardingRepository());
      await tester.pumpWidget(_app(state: state, auth: _auth()));
      await _bootSplash(tester);
      await tester.pump(const Duration(milliseconds: 600));
      // 10/11/2026 (étape 4) : le premier écran est la question, sans compte.
      expect(find.text('Qu’est-ce qui occupe tes pensées ?'), findsOneWidget);
      expect(find.text('Choisis ton guide'), findsNothing);
    },
  );

  testWidgets('Splash : onboarding terminé + AUCUN token -> EmailAuthScreen', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(state: _completedOnboardingState(), auth: _auth(token: null)),
    );
    await _bootSplash(tester);
    expect(find.text(_emailScreenMarker), findsOneWidget);
    expect(_homeMarker, findsNothing);
  });

  testWidgets('Splash : token valide (GET /account 200) -> MainNavShell', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        state: _completedOnboardingState(),
        auth: _auth(
          token: 'good-tok',
          respond: (_) => _json({'user_id': 'uuid-1', 'email': 'a@b.co'}),
        ),
      ),
    );
    await _bootSplash(tester);
    expect(_homeMarker, findsOneWidget);
  });

  testWidgets(
    'Splash : token présent + erreur réseau -> token conservé + MainNavShell',
    (tester) async {
      final auth = _auth(token: 'keep-tok', throwNetwork: true);
      await tester.pumpWidget(
        _app(state: _completedOnboardingState(), auth: auth),
      );
      await _bootSplash(tester);
      expect(_homeMarker, findsOneWidget);
      expect(auth.status, AuthStatus.networkError);
    },
  );

  testWidgets('Splash : token rejeté (401) -> purge + EmailAuthScreen', (
    tester,
  ) async {
    final b = _authFrom(
      (_) async => _json({'error': 'unauthorized'}, 401),
      token: 'bad-tok',
    );
    await tester.pumpWidget(
      _app(state: _completedOnboardingState(), auth: b.auth),
    );
    await _bootSplash(tester);
    expect(find.text(_emailScreenMarker), findsOneWidget);
    expect(await b.tokens.read(), isNull);
    expect(b.auth.status, AuthStatus.sessionExpired);
  });

  // =========================================================================
  // NON-RÉGRESSION F1
  // =========================================================================
  test('ancien onboarding local (shared_preferences) non cassé', () async {
    final legacy = OnboardingRecord(
      userId: 'temp_deadbeef',
      selectedAdvisor: 'Séléna',
      firstName: 'Nina',
      birthDate: DateTime(1994, 6, 3),
      portraitData: 'texte',
      portraitFeedback: 'ok',
      onboardingCompleted: true,
    );
    SharedPreferences.setMockInitialValues({
      'ai_consent.accepted_version': 1,
      'auryel_onboarding_v1': jsonEncode(legacy.toJson()),
    });

    final loaded = await LocalOnboardingRepository().load();
    expect(loaded, isNotNull);
    expect(loaded!.onboardingCompleted, isTrue);
    expect(loaded.selectedAdvisor, 'Séléna');
    expect(loaded.firstName, 'Nina');
  });
}
