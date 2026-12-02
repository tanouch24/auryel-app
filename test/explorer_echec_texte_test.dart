import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/structured_explorer_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/dreams_screen.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/widgets/explorer_du_jour.dart'
    show kConnexionImpossible, kLectureNonEcrite, kOffreDejaUtilisee;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// 02/12/2026 : après un échec, le texte écrit reste dans le champ et le
/// message dit ce qui s'est passé (serveur ou réseau).
void main() {
  Future<void> lancer(
    WidgetTester t,
    Future<http.Response> Function() reponse,
  ) async {
    t.view.physicalSize = const Size(800, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final client = ApiClient(
      baseUrl: 'https://api.example.test',
      httpClient: MockClient((r) async {
        if (r.method == 'GET') return http.Response('{}', 404);
        return reponse();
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
      structuredExplorerApi: StructuredExplorerApi(client),
    );
    addTearDown(() {
      auth.dispose();
      client.close();
    });
    await t.pumpWidget(
      AuthScope(
        controller: auth,
        child: const MaterialApp(home: DreamsScreen()),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const Key('dreams-input')),
      'Je marchais dans une maison inconnue.',
    );
    final bouton = find.byKey(const Key('dreams-analyze'));
    await t.ensureVisible(bouton);
    await t.tap(bouton);
    await t.pump();
    await t.pump(const Duration(seconds: 8));
    await t.pumpAndSettle();
  }

  testWidgets('rêves : erreur serveur -> texte gardé, rien n’a été utilisé', (
    t,
  ) async {
    await lancer(
      t,
      () async => http.Response(
        '{"error":"internal_error"}',
        500,
        headers: {'content-type': 'application/json'},
      ),
    );
    expect(find.byKey(const ValueKey('dreams-entry')), findsOneWidget);
    expect(find.text('Je marchais dans une maison inconnue.'), findsOneWidget);
    expect(find.text(kLectureNonEcrite), findsOneWidget);
  });

  testWidgets('rêves : réseau coupé -> texte gardé, message réseau', (t) async {
    await lancer(t, () async => throw http.ClientException('hors ligne'));
    expect(find.text('Je marchais dans une maison inconnue.'), findsOneWidget);
    expect(find.text(kConnexionImpossible), findsOneWidget);
  });

  testWidgets('rêves : 409 explorer_offer_already_used -> message clair', (
    t,
  ) async {
    await lancer(
      t,
      () async => http.Response(
        '{"error":"explorer_offer_already_used"}',
        409,
        headers: {'content-type': 'application/json'},
      ),
    );
    expect(find.text('Je marchais dans une maison inconnue.'), findsOneWidget);
    expect(find.text(kOffreDejaUtilisee), findsOneWidget);
  });
}
