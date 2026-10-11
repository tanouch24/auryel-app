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
import 'package:auryel/screens/onboarding/account_creation_screen.dart';
import 'package:auryel/screens/onboarding/email_auth_screen.dart';
import 'package:auryel/screens/onboarding/first_name_screen.dart';
import 'package:auryel/services/google_identity.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';

// ===========================================================================
// « Continuer avec Google » — app : bouton masqué tant que le serveur ne
// l'annonce pas, jeton vérifié côté serveur, même session que l'e-mail.
// ===========================================================================

const _base = 'http://test.local';
const _webId = 'web-123.apps.googleusercontent.com';

http.Response _json(Map<String, dynamic> b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json'},
);

class _FakeGoogle implements GoogleIdentity {
  _FakeGoogle(this.token);
  final String? token;
  final asked = <String>[];

  @override
  Future<String?> obtainIdToken({required String serverClientId}) async {
    asked.add(serverClientId);
    return token;
  }
}

typedef _Bundle = ({
  AuthController auth,
  InMemoryTokenStore tokens,
  List<String> hits,
  List<Map<String, dynamic>> bodies,
});

_Bundle _build(
  Future<http.Response> Function(http.Request) handler, {
  GoogleIdentity? google,
  String? token,
}) {
  final hits = <String>[];
  final bodies = <Map<String, dynamic>>[];
  final tokens = InMemoryTokenStore(token);
  final client = ApiClient(
    httpClient: MockClient((req) {
      hits.add('${req.method} ${req.url.path}');
      if (req.body.isNotEmpty) {
        bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
      }
      return handler(req);
    }),
    baseUrl: _base,
  );
  return (
    auth: AuthController(
      repository: AuthRepository(api: AuthApi(client), tokenStore: tokens),
      profileApi: ProfileApi(client),
      consultationApi: ConsultationApi(client),
      tirageApi: TirageApi(client),
      googleIdentity: google,
    ),
    tokens: tokens,
    hits: hits,
    bodies: bodies,
  );
}

/// Serveur factice : config Google + échange de jeton + compte + profil.
Future<http.Response> Function(http.Request) _server({
  bool available = true,
  bool isNew = true,
  int googleStatus = 200,
  String? googleError,
  Map<String, dynamic>? serverProfile,
}) => (req) async {
  final p = req.url.path;
  if (p == '/api/app/auth/google/config') {
    return _json({
      'available': available,
      'server_client_id': available ? _webId : null,
    });
  }
  if (p == '/api/app/auth/google') {
    if (googleStatus != 200) {
      return _json({'error': googleError}, googleStatus);
    }
    return _json({
      'token': 'tk-google',
      'token_type': 'Bearer',
      'user_id': 'uuid-g',
      'is_new_account': isNew,
    });
  }
  if (p == '/api/account') {
    return _json({'user_id': 'uuid-g', 'email': 'nina@gmail.com'});
  }
  if (p == '/api/app/profile' && req.method == 'PATCH') {
    return _json({'user_id': 'uuid-g', 'guide': 'maia', 'prenom': 'Nina'});
  }
  if (p == '/api/app/profile' && req.method == 'GET') {
    return _json(serverProfile ?? {'user_id': 'uuid-g'});
  }
  return _json({}, 404);
};

AuryelState _state({bool completed = false}) => AuryelState(
  repository: LocalOnboardingRepository(),
  initial: OnboardingRecord(
    userId: null,
    selectedAdvisor: 'Maïa',
    firstName: 'Nina',
    birthDate: DateTime(1994, 1, 1),
    portraitData: null,
    portraitFeedback: null,
    portraitVariantId: 'maia_01',
    onboardingCompleted: completed,
    onboardingStep: 'account',
  ),
);

/// Ouvre [screen] par-dessus un écran hôte et note la valeur rendue.
Widget _host(
  _Bundle b,
  AuryelState state,
  Widget screen,
  List<Object?> results,
) => AuthScope(
  controller: b.auth,
  child: AuryelStateScope(
    state: state,
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              final r = await Navigator.of(context)
                  .push(MaterialPageRoute<Object?>(builder: (_) => screen));
              results.add(r);
            },
            child: const Text('ouvrir'),
          ),
        ),
      ),
    ),
  ),
);

Future<void> _open(WidgetTester t) async {
  await t.tap(find.text('ouvrir'));
  await t.pumpAndSettle();
}

final _googleButton = find.byKey(const Key('google-sign-in'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'ai_consent.accepted_version': 1,
    }),
  );

  group('API / contrôleur', () {
    test('config : available + server_client_id lus ; incomplète -> '
        'indisponible', () {
      final ok = GoogleAuthConfig.fromJson({
        'available': true,
        'server_client_id': _webId,
      });
      expect(ok.available, isTrue);
      expect(ok.serverClientId, _webId);
      expect(GoogleAuthConfig.fromJson({'available': true}).available, isFalse);
      expect(
        GoogleAuthConfig.fromJson({
          'available': false,
          'server_client_id': _webId,
        }).available,
        isFalse,
      );
    });

    test('sans GoogleIdentity : indisponible, AUCUN appel réseau', () async {
      final b = _build(_server());
      final config = await b.auth.googleConfig();
      expect(config.available, isFalse);
      expect(b.hits, isEmpty);
    });

    test('erreur serveur / ancien serveur (404) -> indisponible, sans '
        'exception', () async {
      final b = _build((_) async => _json({}, 404), google: _FakeGoogle('x'));
      expect((await b.auth.googleConfig()).available, isFalse);
    });

    test('compte neuf : jeton envoyé au serveur, session stockée', () async {
      final google = _FakeGoogle('id-token-1');
      final b = _build(_server(isNew: true), google: google);
      final outcome = await b.auth.signInWithGoogle();
      expect(outcome, GoogleSignInOutcome.newAccount);
      expect(google.asked, [_webId]); // audience = client Web du serveur
      expect(b.bodies.first, {'id_token': 'id-token-1'});
      expect(await b.tokens.read(), 'tk-google');
      expect(b.auth.isSignedIn, isTrue);
      expect(b.auth.account?.userId, 'uuid-g');
    });

    test('compte existant -> existingAccount', () async {
      final b = _build(_server(isNew: false), google: _FakeGoogle('t'));
      expect(
        await b.auth.signInWithGoogle(),
        GoogleSignInOutcome.existingAccount,
      );
    });

    test('annulation -> rien envoyé, aucun jeton', () async {
      final b = _build(_server(), google: _FakeGoogle(null));
      expect(await b.auth.signInWithGoogle(), GoogleSignInOutcome.cancelled);
      expect(b.hits.where((h) => h == 'POST /api/app/auth/google'), isEmpty);
      expect(await b.tokens.read(), isNull);
    });

    test('refus serveur (401) -> exception, aucun jeton écrit', () async {
      final b = _build(
        _server(googleStatus: 401, googleError: 'invalid_google_token'),
        google: _FakeGoogle('t'),
      );
      await expectLater(
        b.auth.signInWithGoogle(),
        throwsA(isA<ApiUnauthorizedException>()),
      );
      expect(await b.tokens.read(), isNull);
    });
  });

  group('Création de compte (inscription)', () {
    testWidgets('serveur non configuré -> aucun bouton Google', (t) async {
      final b = _build(_server(available: false), google: _FakeGoogle('t'));
      await t.pumpWidget(_host(b, _state(), _accountScreen, []));
      await _open(t);
      expect(_googleButton, findsNothing);
      expect(find.text('Créer mon espace'), findsOneWidget);
    });

    testWidgets('sans GoogleIdentity -> aucun bouton, aucun appel config', (
      t,
    ) async {
      final b = _build(_server());
      await t.pumpWidget(_host(b, _state(), _accountScreen, []));
      await _open(t);
      expect(_googleButton, findsNothing);
      expect(b.hits, isEmpty);
    });

    testWidgets('compte Google NEUF -> profil d\'inscription envoyé (PATCH) '
        '-> retour « created »', (t) async {
      final b = _build(_server(isNew: true), google: _FakeGoogle('t'));
      final state = _state();
      final results = <Object?>[];
      await t.pumpWidget(_host(b, state, _accountScreen, results));
      await _open(t);
      expect(find.text('Continuer avec Google'), findsOneWidget);

      await t.tap(_googleButton);
      await t.pumpAndSettle();

      expect(b.hits, contains('PATCH /api/app/profile'));
      final patch = b.bodies.last;
      expect(patch['prenom'], 'Nina');
      expect(patch['date_naissance'], '1994-01-01');
      expect(patch['guide'], 'maia');
      expect(state.onboardingCompleted, isTrue);
      expect(results, [AccountCreationResult.created]);
    });

    testWidgets('compte Google EXISTANT avec guide -> son profil fait '
        'autorité, aucun PATCH', (t) async {
      final b = _build(
        _server(
          isNew: false,
          serverProfile: {
            'user_id': 'uuid-g',
            'guide': 'luna',
            'prenom': 'Nina',
            'date_naissance': '1990-05-17',
            'portrait_variant_id': 'luna_01',
          },
        ),
        google: _FakeGoogle('t'),
      );
      final state = _state();
      final results = <Object?>[];
      await t.pumpWidget(_host(b, state, _accountScreen, results));
      await _open(t);
      await t.tap(_googleButton);
      await t.pumpAndSettle();

      expect(b.hits, isNot(contains('PATCH /api/app/profile')));
      expect(state.selectedAdvisor, 'Luna');
      expect(state.onboardingCompleted, isTrue);
      expect(results, [AccountCreationResult.existingAccount]);
    });

    testWidgets('compte supprimé (409) -> message simple, reste sur le '
        'formulaire', (t) async {
      final b = _build(
        _server(googleStatus: 409, googleError: 'account_unavailable'),
        google: _FakeGoogle('t'),
      );
      await t.pumpWidget(_host(b, _state(), _accountScreen, []));
      await _open(t);
      await t.tap(_googleButton);
      await t.pumpAndSettle();
      expect(find.text('Ce compte n’est plus disponible.'), findsOneWidget);
      expect(find.text('Créer mon espace'), findsOneWidget);
    });

    testWidgets('session déjà ouverte (Google depuis la connexion) -> '
        'synchro automatique, sans formulaire', (t) async {
      final b = _build(_server(), google: _FakeGoogle('t'), token: 'tk-google');
      await b.auth.restore();
      expect(b.auth.isSignedIn, isTrue);
      final state = _state();
      final results = <Object?>[];
      await t.pumpWidget(_host(b, state, _accountScreen, results));
      await _open(t);
      expect(b.hits, contains('PATCH /api/app/profile'));
      expect(results, [AccountCreationResult.created]);
    });
  });

  group('Connexion', () {
    testWidgets('compte Google NEUF depuis « Bon retour » -> inscription '
        'courte (prénom + date), session gardée', (t) async {
      final b = _build(_server(isNew: true), google: _FakeGoogle('t'));
      final state = _state(completed: true);
      await t.pumpWidget(
        AuthScope(
          controller: b.auth,
          child: AuryelStateScope(
            state: state,
            child: const MaterialApp(home: EmailAuthScreen()),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(_googleButton);
      await t.pumpAndSettle();
      expect(find.byType(FirstNameScreen), findsOneWidget);
      expect(await b.tokens.read(), 'tk-google');
    });

    testWidgets('compte Google créé puis abandonné (sans guide) depuis '
        '« J\'ai déjà un compte » -> retour à l\'étape compte, pas '
        'd\'erreur de guide', (t) async {
      final b = _build(_server(isNew: false), google: _FakeGoogle('t'));
      final results = <Object?>[];
      await t.pumpWidget(
        _host(
          b,
          _state(),
          const EmailAuthScreen(returnToOnboarding: true),
          results,
        ),
      );
      await _open(t);
      await t.tap(_googleButton);
      await t.pumpAndSettle();
      expect(find.textContaining('n’a pas pu être confirmé'), findsNothing);
      expect(results, [false]);
      expect(b.auth.isSignedIn, isTrue);
    });

    testWidgets('même cas via l\'étape compte -> synchro relancée (PATCH), '
        'inscription terminée', (t) async {
      final b = _build(_server(isNew: false), google: _FakeGoogle('t'));
      final state = _state();
      final results = <Object?>[];
      await t.pumpWidget(_host(b, state, _accountScreen, results));
      await _open(t);
      await t.tap(find.textContaining('déjà un compte'));
      await t.pumpAndSettle();
      await t.tap(_googleButton);
      await t.pumpAndSettle();
      expect(b.hits, contains('PATCH /api/app/profile'));
      expect(state.onboardingCompleted, isTrue);
      expect(results, [AccountCreationResult.created]);
    });
  });
}

const _accountScreen = AccountCreationScreen(returnToAssignment: true);
