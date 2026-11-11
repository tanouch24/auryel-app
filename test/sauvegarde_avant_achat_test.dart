// Étape 4 (10/11/2026) : un compte invité sauvegarde sa consultation (code
// par e-mail) avant tout achat ; un compte déjà sauvegardé achète directement.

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
import 'package:auryel/data/token_store.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/widgets/sauvegarde_consultation.dart';

http.Response _json(Map<String, dynamic> b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json'},
);

class _Serveur {
  bool invite = true;
  final appels = <String>[];
}

AuthController _auth(_Serveur srv) {
  final client = ApiClient(
    baseUrl: 'http://test.local',
    httpClient: MockClient((req) async {
      srv.appels.add('${req.method} ${req.url.path}');
      switch (req.url.path) {
        case '/api/account':
          return _json({
            'user_id': 'u1',
            'email': srv.invite ? '' : 'camille@example.com',
            'is_guest': srv.invite,
          });
        case '/api/app/auth/guest/save/request':
          return _json({'status': 'sent'});
        case '/api/app/auth/guest/save/verify':
          srv.invite = false;
          return _json({'status': 'saved'});
      }
      return _json({}, 404);
    }),
  );
  return AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore('tk'),
    ),
    profileApi: ProfileApi(client),
    consultationApi: ConsultationApi(client),
    tirageApi: TirageApi(client),
  );
}

Widget _app(AuthController auth, VoidCallback achat) => AuthScope(
  controller: auth,
  child: MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => apresSauvegarde(context, achat),
          child: const Text('Acheter'),
        ),
      ),
    ),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('invité : sauvegarde demandée, puis achat', (t) async {
    final srv = _Serveur();
    final auth = _auth(srv);
    await auth.restore();
    expect(auth.account?.isGuest, isTrue);
    var achats = 0;
    await t.pumpWidget(_app(auth, () => achats++));

    await t.tap(find.text('Acheter'));
    await t.pumpAndSettle();
    expect(find.text('Sauvegarder ma consultation'), findsOneWidget);
    expect(achats, 0);

    await t.enterText(
      find.byKey(const Key('sauvegarde-email')),
      'camille@example.com',
    );
    await t.tap(find.byKey(const Key('sauvegarde-valider')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('sauvegarde-code')), '123456');
    await t.tap(find.byKey(const Key('sauvegarde-valider')));
    await t.pumpAndSettle();

    expect(srv.appels, contains('POST /api/app/auth/guest/save/verify'));
    expect(auth.account?.isGuest, isFalse);
    expect(achats, 1);
  });

  testWidgets('invité qui ferme la fenêtre : aucun achat', (t) async {
    final auth = _auth(_Serveur());
    await auth.restore();
    var achats = 0;
    await t.pumpWidget(_app(auth, () => achats++));
    await t.tap(find.text('Acheter'));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    expect(find.text('Sauvegarder ma consultation'), findsNothing);
    expect(achats, 0);
  });

  testWidgets('compte sauvegardé : achat direct', (t) async {
    final srv = _Serveur()..invite = false;
    final auth = _auth(srv);
    await auth.restore();
    var achats = 0;
    await t.pumpWidget(_app(auth, () => achats++));
    await t.tap(find.text('Acheter'));
    await t.pumpAndSettle();
    expect(find.text('Sauvegarder ma consultation'), findsNothing);
    expect(achats, 1);
  });
}
