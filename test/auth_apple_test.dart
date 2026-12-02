import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/installation_id_store.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/services/apple_identity.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/widgets/google_sign_in_button.dart';

// « Se connecter avec Apple » (J1), identifiant d'installation (J2),
// invité converti à l'inscription e-mail (J3), invité qui passe par Apple (J4).

http.Response _json(Map<String, dynamic> b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json'},
);

class _FakeApple implements AppleIdentity {
  _FakeApple(this.result);
  final ({String identityToken, String? givenName})? result;

  @override
  Future<({String identityToken, String? givenName})?>
  obtainCredential() async => result;
}

class _FixedInstall implements InstallationIdStore {
  @override
  Future<String> getOrCreate() async => 'inst-123';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

({
  AuthController auth,
  List<String> hits,
  List<Map<String, dynamic>> bodies,
  List<String?> bearers,
})
_build(
  Future<http.Response> Function(http.Request) handler, {
  AppleIdentity? apple,
  String? token,
}) {
  final hits = <String>[];
  final bodies = <Map<String, dynamic>>[];
  final bearers = <String?>[];
  final client = ApiClient(
    httpClient: MockClient((req) {
      hits.add('${req.method} ${req.url.path}');
      bearers.add(req.headers['Authorization'] ?? req.headers['authorization']);
      if (req.body.isNotEmpty) {
        bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
      }
      return handler(req);
    }),
    baseUrl: 'http://test.local',
  );
  return (
    auth: AuthController(
      repository: AuthRepository(
        api: AuthApi(client),
        tokenStore: InMemoryTokenStore(token),
      ),
      profileApi: ProfileApi(client),
      consultationApi: ConsultationApi(client),
      tirageApi: TirageApi(client),
      appleIdentity: apple,
      installationIdStore: _FixedInstall(),
    ),
    hits: hits,
    bodies: bodies,
    bearers: bearers,
  );
}

void main() {
  test('Apple : corps attendu et session ouverte', () async {
    final b = _build((req) async {
      if (req.url.path == '/api/app/auth/apple') {
        return _json({'token': 'tk-apple', 'is_new_account': true});
      }
      return _json({'user_id': 'u1', 'email': 'x@privaterelay.appleid.com'});
    }, apple: _FakeApple((identityToken: 'jwt-apple', givenName: 'Nina')));
    final outcome = await b.auth.signInWithApple();
    expect(outcome, GoogleSignInOutcome.newAccount);
    expect(b.hits.first, 'POST /api/app/auth/apple');
    expect(b.bodies.first, {
      'identity_token': 'jwt-apple',
      'prenom': 'Nina',
      'device_id': 'inst-123',
      'installation_id': 'inst-123',
      'platform': 'ios',
    });
    expect(b.auth.status, AuthStatus.signedIn);
  });

  test('Apple : annulation silencieuse, aucun appel', () async {
    final b = _build((_) async => _json({}), apple: _FakeApple(null));
    expect(await b.auth.signInWithApple(), GoogleSignInOutcome.cancelled);
    expect(b.hits, isEmpty);
  });

  test('Apple : route absente (404) -> message « arrive bientôt »', () async {
    final b = _build(
      (_) async => _json({'error': 'not_found'}, 404),
      apple: _FakeApple((identityToken: 'jwt', givenName: null)),
    );
    try {
      await b.auth.signInWithApple();
      fail('doit lever');
    } on ApiException catch (e) {
      expect(appleErrorMessage(e), contains('arrive bientôt'));
    }
  });

  test(
    'Apple : invité -> jeton invité transmis, non rattaché annoncé',
    () async {
      final b = _build(
        (req) async {
          if (req.url.path == '/api/app/auth/apple') {
            return _json({'token': 'tk-apple', 'is_new_account': true});
          }
          final guest = req.headers['Authorization'] == 'Bearer tk-guest';
          return _json({'user_id': guest ? 'g' : 'u1', 'guest': guest});
        },
        apple: _FakeApple((identityToken: 'jwt', givenName: null)),
        token: 'tk-guest',
      );
      await b.auth.signInWithApple();
      final i = b.hits.indexOf('POST /api/app/auth/apple');
      expect(b.bearers[i], 'Bearer tk-guest');
      expect(b.auth.guestLeftBehind, isTrue);
    },
  );

  test(
    'Apple : rattachement confirmé par le serveur -> rien à annoncer',
    () async {
      final b = _build(
        (req) async {
          if (req.url.path == '/api/app/auth/apple') {
            return _json({
              'token': 'tk-apple',
              'is_new_account': true,
              'guest_merged': true,
            });
          }
          final guest = req.headers['Authorization'] == 'Bearer tk-guest';
          return _json({'user_id': 'g', 'guest': guest});
        },
        apple: _FakeApple((identityToken: 'jwt', givenName: null)),
        token: 'tk-guest',
      );
      await b.auth.signInWithApple();
      expect(b.auth.guestLeftBehind, isFalse);
    },
  );

  test(
    'J3 : invité qui s’inscrit par e-mail -> conversion, pas register',
    () async {
      final b = _build((req) async {
        if (req.url.path == '/api/app/auth/guest/convert') {
          return _json({'status': 'ok'});
        }
        return _json({'user_id': 'g', 'guest': true});
      }, token: 'tk-guest');
      await b.auth.registerWithPassword('nina@mail.fr', 'motdepasse1');
      expect(b.hits, contains('POST /api/app/auth/guest/convert'));
      expect(b.hits, isNot(contains('POST /api/app/auth/register')));
    },
  );

  test(
    'Sans session : inscription e-mail classique avec installation_id',
    () async {
      final b = _build((req) async {
        if (req.url.path == '/api/app/auth/register') {
          return _json({'token': 'tk-new'});
        }
        return _json({'user_id': 'u1', 'email': 'nina@mail.fr'});
      });
      await b.auth.registerWithPassword('nina@mail.fr', 'motdepasse1');
      expect(b.hits.first, 'POST /api/app/auth/register');
      expect(b.bodies.first['installation_id'], 'inst-123');
    },
  );

  test('Apple : messages des refus serveur (contrat 02/12/2026)', () {
    expect(
      appleErrorMessage(ApiException(409, code: 'account_exists_password')),
      'Un compte existe déjà avec cette adresse : connecte-toi avec ton '
      'e-mail et ton mot de passe.',
    );
    for (final code in [
      'invalid_apple_token',
      'apple_email_unverified',
      'apple_email_missing',
    ]) {
      final m = appleErrorMessage(ApiException(401, code: code));
      expect(m, isNot(contains('n’a pas abouti')), reason: code);
    }
    expect(
      appleErrorMessage(ApiException(503, code: 'apple_unavailable')),
      contains('indisponible'),
    );
  });

  test('Apple : config available false -> bouton masqué', () async {
    final b = _build(
      (_) async => _json({'available': false, 'client_id': null}),
      apple: _FakeApple(null),
    );
    expect(await b.auth.appleConfigAvailable(), isFalse);
    expect(b.hits.first, 'GET /api/app/auth/apple/config');
  });

  test('Apple : config available true -> bouton affiché', () async {
    final b = _build(
      (_) async => _json({'available': true, 'client_id': 'com.x'}),
      apple: _FakeApple(null),
    );
    expect(await b.auth.appleConfigAvailable(), isTrue);
  });
}
