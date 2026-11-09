import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/onboarding/password_reset_screens.dart';
import 'package:auryel/state/auth_controller.dart';

// Mot de passe oublié (09/11/2026) : demande du lien, puis nouveau mot de
// passe depuis la version web.

http.Response _json(Map<String, dynamic> b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json'},
);

AuthController _auth(
  Future<http.Response> Function(http.Request) handler,
  List<Map<String, dynamic>> bodies,
) {
  final client = ApiClient(
    httpClient: MockClient((req) {
      bodies.add({
        'path': req.url.path,
        ...(jsonDecode(req.body) as Map<String, dynamic>),
      });
      return handler(req);
    }),
    baseUrl: 'http://test.local',
  );
  return AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore(null),
    ),
    profileApi: ProfileApi(client),
    consultationApi: ConsultationApi(client),
    tirageApi: TirageApi(client),
  );
}

Widget _app(AuthController auth, Widget home) => AuthScope(
  controller: auth,
  child: MaterialApp(home: home),
);

void main() {
  testWidgets('demande du lien : même message, adresse envoyée', (t) async {
    final bodies = <Map<String, dynamic>>[];
    final auth = _auth((_) async => _json({'ok': true}, 202), bodies);
    await t.pumpWidget(
      _app(auth, const ForgotPasswordScreen(initialEmail: 'nina@exemple.com')),
    );
    await t.tap(find.text('Recevoir le lien'));
    await t.pumpAndSettle();
    expect(bodies.single['path'], '/api/app/auth/password/forgot');
    expect(bodies.single['email'], 'nina@exemple.com');
    expect(find.byKey(const Key('forgot-sent')), findsOneWidget);
    expect(find.textContaining('Si un compte existe'), findsOneWidget);
  });

  testWidgets('nouveau mot de passe : saisies différentes refusées', (t) async {
    final bodies = <Map<String, dynamic>>[];
    final auth = _auth((_) async => _json({'ok': true}), bodies);
    await t.pumpWidget(_app(auth, const NewPasswordScreen(token: 'jeton')));
    await t.enterText(find.byKey(const Key('reset-password')), 'motdepasse1');
    await t.enterText(find.byKey(const Key('reset-confirm')), 'motdepasse2');
    await t.pump();
    await t.tap(find.text('Enregistrer'));
    await t.pump();
    expect(bodies, isEmpty);
  });

  testWidgets('lien expiré : message clair', (t) async {
    final bodies = <Map<String, dynamic>>[];
    final auth = _auth(
      (_) async => _json({'error': 'invalid_or_expired'}, 400),
      bodies,
    );
    await t.pumpWidget(_app(auth, const NewPasswordScreen(token: 'jeton')));
    await t.enterText(find.byKey(const Key('reset-password')), 'motdepasse1');
    await t.enterText(find.byKey(const Key('reset-confirm')), 'motdepasse1');
    await t.pump();
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(
      find.text('Ce lien n’est plus valable. Demande un nouvel e-mail.'),
      findsOneWidget,
    );
  });

  testWidgets('succès : jeton et mot de passe envoyés, invitation à se '
      'connecter', (t) async {
    final bodies = <Map<String, dynamic>>[];
    final auth = _auth((_) async => _json({'ok': true}), bodies);
    await t.pumpWidget(_app(auth, const NewPasswordScreen(token: 'jeton')));
    await t.enterText(find.byKey(const Key('reset-password')), 'motdepasse1');
    await t.enterText(find.byKey(const Key('reset-confirm')), 'motdepasse1');
    await t.pump();
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();
    expect(bodies.single['path'], '/api/app/auth/password/reset');
    expect(bodies.single['token'], 'jeton');
    expect(bodies.single['password'], 'motdepasse1');
    expect(find.byKey(const Key('reset-done')), findsOneWidget);
  });
}
