import 'dart:convert';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/config/app_mode.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/installation_id_store.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/widgets/proposer_compte.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Compte invisible (iPhone, 20/11/2026, règle Apple 5.1.1(v)) : l'appli
// s'utilise sans inscription ; créer un compte reste proposé.

const _install = '0123456789abcdef0123456789abcdef';

http.Response _json(Map<String, dynamic> b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json'},
);

class _Serveur {
  final requetes = <http.Request>[];
  bool converti = false;
  String? emailPris;

  Future<http.Response> handle(http.Request req) async {
    requetes.add(req);
    switch ('${req.method} ${req.url.path}') {
      case 'POST /api/app/auth/guest':
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if (body['installation_id'] != _install) {
          return _json({'error': 'invalid_installation'}, 400);
        }
        return _json({'token': 'jeton-invite', 'user_id': 'u1', 'guest': true});
      case 'POST /api/app/auth/guest/convert':
        if (req.headers['Authorization'] != 'Bearer jeton-invite') {
          return _json({'error': 'unauthorized'}, 401);
        }
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if (body['email'] == emailPris) {
          return _json({'error': 'email_taken'}, 409);
        }
        converti = true;
        return _json({'status': 'converted', 'user_id': 'u1'});
      case 'GET /api/account':
        return _json({
          'user_id': 'u1',
          'email': converti ? 'moi@example.com' : null,
          'guest': !converti,
        });
    }
    return _json({'error': 'not_found'}, 404);
  }
}

({AuthController auth, InMemoryTokenStore tokens, _Serveur serveur}) _build({
  bool avecInstallation = true,
}) {
  final serveur = _Serveur();
  final client = ApiClient(
    httpClient: MockClient(serveur.handle),
    baseUrl: 'http://test.local',
  );
  final tokens = InMemoryTokenStore(null);
  final repo = AuthRepository(api: AuthApi(client), tokenStore: tokens);
  final auth = AuthController(
    repository: repo,
    profileApi: ProfileApi(client),
    consultationApi: ConsultationApi(client),
    tirageApi: TirageApi(client),
    installationIdStore: avecInstallation
        ? InMemoryInstallationIdStore(stored: _install)
        : null,
  );
  return (auth: auth, tokens: tokens, serveur: serveur);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('entrée sans compte : session du compte invisible', () async {
    final b = _build();
    await b.auth.continueAsGuest();
    expect(b.auth.isSignedIn, isTrue);
    expect(b.auth.isGuest, isTrue);
    expect(await b.tokens.read(), 'jeton-invite');
    final envoi = jsonDecode(b.serveur.requetes.first.body) as Map;
    expect(envoi['installation_id'], _install);
  });

  test('sans identifiant d’installation : aucune session', () async {
    final b = _build(avecInstallation: false);
    await expectLater(b.auth.continueAsGuest(), throwsA(isA<ApiException>()));
    expect(await b.tokens.read(), isNull);
    expect(b.serveur.requetes, isEmpty);
  });

  test('créer le compte garde la même session et le même compte', () async {
    final b = _build();
    await b.auth.continueAsGuest();
    await b.auth.convertGuest('moi@example.com', 'motdepasse1');
    expect(b.auth.isGuest, isFalse);
    expect(b.auth.account?.userId, 'u1');
    expect(b.auth.account?.email, 'moi@example.com');
    expect(await b.tokens.read(), 'jeton-invite');
  });

  test('e-mail déjà pris : erreur, le compte reste invisible', () async {
    final b = _build();
    b.serveur.emailPris = 'pris@example.com';
    await b.auth.continueAsGuest();
    await expectLater(
      b.auth.convertGuest('pris@example.com', 'motdepasse1'),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'email_taken'),
      ),
    );
    expect(b.auth.isGuest, isTrue);
  });

  test('l’entrée sans compte : iPhone, web et Android (21/12/2026)', () {
    debugSetIosApp(true);
    expect(entreeSansCompte, isTrue);
    debugSetIosApp(false);
    expect(entreeSansCompte, isTrue, reason: 'Android (21/12/2026)');
    debugSetWebSansCompte(false);
    expect(entreeSansCompte, isFalse, reason: 'ancien parcours');
    debugSetWebSansCompte(true);
    expect(entreeSansCompte, isTrue, reason: 'web (22/11/2026)');
    debugSetWebSansCompte(null);
    debugSetIosApp(null);
  });

  testWidgets('profil : la carte « Crée ton compte » seulement sans compte', (
    tester,
  ) async {
    final b = _build();
    Widget app() => AuthScope(
      controller: b.auth,
      child: const MaterialApp(home: Scaffold(body: ProposerCompteCarte())),
    );
    await tester.pumpWidget(app());
    expect(find.byKey(const Key('profil-creer-compte')), findsNothing);

    await b.auth.continueAsGuest();
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.byKey(const Key('profil-creer-compte')), findsOneWidget);
    expect(find.text(kProposerCompteTexte), findsOneWidget);

    await tester.tap(find.byKey(const Key('profil-creer-compte-bouton')));
    await tester.pumpAndSettle();
    expect(find.byType(CreerCompteScreen), findsOneWidget);
  });

  testWidgets('après la 1re réponse : proposée une seule fois', (
    tester,
  ) async {
    final b = _build();
    await b.auth.continueAsGuest();
    late BuildContext ctx;
    await tester.pumpWidget(
      AuthScope(
        controller: b.auth,
        child: MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const Scaffold();
            },
          ),
        ),
      ),
    );
    proposerCompteSiInvite(ctx, MomentProposerCompte.premiereReponse);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('proposer-compte-creer')), findsOneWidget);
    await tester.tap(find.byKey(const Key('proposer-compte-plus-tard')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('proposer-compte-creer')), findsNothing);

    proposerCompteSiInvite(ctx, MomentProposerCompte.premiereReponse);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('proposer-compte-creer')), findsNothing);
  });
}
