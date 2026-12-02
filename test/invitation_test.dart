// Étape 8 (11/11/2026) : parrainage entre amies.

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
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/invitation_auto.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/invite_screen.dart';
import 'package:auryel/state/auth_controller.dart';

http.Response _json(Map<String, dynamic> b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json'},
);

AuthController _auth(List<String> appels) {
  final client = ApiClient(
    baseUrl: 'http://test.local',
    httpClient: MockClient((req) async {
      appels.add('${req.method} ${req.url.path} ${req.body}');
      if (req.url.path == '/api/app/invite') {
        return _json({
          'code': 'BJY234',
          'link': 'https://play.google.com/store/apps/details?id=x',
          'rewards_this_month': 1,
          'monthly_cap': 3,
          'friend_replies': 3,
          'inviter_replies': 3,
        });
      }
      if (req.url.path == '/api/app/invite/apply') {
        final code = (jsonDecode(req.body) as Map)['code'];
        if (code == 'BJY234') return _json({'error': 'own_code'}, 403);
        return _json({'status': 'ok', 'replies': 3});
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
    rewardsApi: RewardsApi(client),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('code lu depuis la source d’installation', () {
    expect(
      codeInvitationDepuis('source=invite&medium=app&campaign=bjy234'),
      'BJY234',
    );
    expect(codeInvitationDepuis('source=tiktok&campaign=BJY234'), isNull);
    expect(codeInvitationDepuis('source=invite&campaign=abc'), isNull);
    expect(codeInvitationDepuis(null), isNull);
  });

  test('appliqué une seule fois après l’inscription', () async {
    SharedPreferences.setMockInitialValues({
      'install_source_v1': 'source=invite&medium=app&campaign=K7P2QX',
    });
    final appels = <String>[];
    final auth = _auth(appels);
    await InvitationAuto.appliquer(auth);
    await InvitationAuto.appliquer(auth);
    expect(appels.where((a) => a.contains('/api/app/invite/apply')).length, 1);
    expect(appels.first, contains('K7P2QX'));
  });

  testWidgets('écran : règle, code, compteur du mois, partage du lien', (
    t,
  ) async {
    final appels = <String>[];
    String? partage;
    await t.pumpWidget(
      AuthScope(
        controller: _auth(appels),
        child: MaterialApp(
          home: InviteScreen(partage: (texte) async => partage = texte),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.text(
        'Ton amie reçoit 3 réponses offertes, tu en gagnes 3 quand elle '
        'commence.',
      ),
      findsOneWidget,
    );
    expect(find.text('BJY234'), findsOneWidget);
    expect(find.text('Ce mois-ci : 1 / 3'), findsOneWidget);
    await t.tap(find.byKey(const Key('invite-partager')));
    await t.pump();
    expect(partage, contains('BJY234'));
    expect(partage, isNot(contains('avis')));
    // J8 : lien du site, qui ouvre le bon magasin, avec le code.
    expect(partage, contains('https://auryelvoyance.com/go/invite/BJY234'));
    expect(partage, isNot(contains('play.google.com')));
  });

  testWidgets('son propre code -> refusé avec un message clair', (t) async {
    await t.pumpWidget(
      AuthScope(
        controller: _auth(<String>[]),
        child: const MaterialApp(home: InviteScreen()),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('invite-champ-code')), 'bjy234');
    await t.tap(find.byKey(const Key('invite-valider-code')));
    await t.pumpAndSettle();
    expect(find.text('C’est ton propre code.'), findsOneWidget);
  });

  test('lien de partage : share_link du serveur en priorité, sinon /go/invite/CODE', () {
    final avec = InviteStatus.fromJson({
      'code': 'bjy234',
      'link': 'https://play.google.com/x',
      'share_link': 'https://auryelvoyance.com/go/invite/BJY234?src=app',
    });
    expect(
      avec.lienPartage,
      'https://auryelvoyance.com/go/invite/BJY234?src=app',
    );
    final sans = InviteStatus.fromJson({
      'code': 'bjy234',
      'link': 'https://play.google.com/x',
      'share_link': null,
    });
    expect(sans.lienPartage, 'https://auryelvoyance.com/go/invite/BJY234');
  });
}
