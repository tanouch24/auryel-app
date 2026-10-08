import 'dart:convert';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auryel_profile_signals.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  (AuthController, List<Map<String, dynamic>>) rig() {
    final bodies = <Map<String, dynamic>>[];
    final client = ApiClient(
      baseUrl: 'https://x.test',
      httpClient: MockClient((r) async {
        bodies.add(jsonDecode(r.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({'guide': 'luna', 'prenom': 'Nat'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final auth = AuthController(
      repository: AuthRepository(
        api: AuthApi(client),
        tokenStore: InMemoryTokenStore('tok'),
      ),
      profileApi: ProfileApi(client),
      consultationApi: ConsultationApi(client),
      tirageApi: TirageApi(client),
    );
    return (auth, bodies);
  }

  test('le prénom en tête part avec le profil, nettoyé', () async {
    final (auth, bodies) = rig();
    final out = await auth.syncProfile(
      guide: 'luna',
      prenom: 'Nat',
      dateNaissance: '1994-05-12',
      personInMind: '  Thomas ',
    );
    expect(out, ProfileSyncOutcome.ok);
    expect(bodies.single['prenom_en_tete'], 'Thomas');
  });

  test('vide ou absent : rien n’est envoyé', () async {
    final (auth, bodies) = rig();
    await auth.syncProfile(
      guide: 'luna',
      prenom: 'Nat',
      dateNaissance: '1994-05-12',
      personInMind: '   ',
    );
    await auth.syncProfile(
      guide: 'luna',
      prenom: 'Nat',
      dateNaissance: '1994-05-12',
    );
    expect(bodies.every((b) => !b.containsKey('prenom_en_tete')), isTrue);
  });

  test('le prénom est conservé localement', () {
    final s = AuryelProfileSignals.fromJson(
      const AuryelProfileSignals(
        primaryNeed: 'avancer',
        tonePreference: 'douceur',
        personInMind: 'Thomas',
      ).toJson(),
    );
    expect(s.personInMind, 'Thomas');
    expect(s.isComplete, isTrue);
  });
}
