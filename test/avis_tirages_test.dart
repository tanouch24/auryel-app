import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/avis_compte_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/notifications/notification_payload.dart';
import 'package:auryel/notifications/notification_router.dart';
import 'package:auryel/widgets/main_nav_scope.dart';
import 'package:auryel/screens/avis_de_recherche_screen.dart';
import 'package:auryel/screens/explorer_screen.dart';
import 'package:auryel/state/auth_controller.dart';

// Avis de recherche depuis l'onglet Tirages (18/11/2026, Nathanyel).
http.Response _json(Object b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json'},
);

// Image PNG 1 × 1 valide (le portrait de test).
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

({AuthController auth, List<String> posts}) _rig({
  bool gratuit = true,
  int creerCode = 202,
  String etatFinal = 'pret',
}) {
  final posts = <String>[];
  final client = ApiClient(
    baseUrl: 'http://test.local',
    httpClient: MockClient((req) async {
      final p = req.url.path;
      if (p == '/api/app/avis-de-recherche/statut') {
        return _json({
          'actif': true,
          'gratuit': gratuit,
          'is_premium': false,
          'fait_aujourdhui': false,
          'tirage_credits': 0,
          'peut_creer': gratuit,
        });
      }
      if (p == '/api/app/avis-de-recherche' && req.method == 'POST') {
        posts.add(req.body);
        if (creerCode != 202) {
          return _json({'error': 'explorer_premium_required'}, creerCode);
        }
        return _json({
          'id': 'p1',
          'statut': 'en_cours',
          'paiement': 'gratuit',
        }, 202);
      }
      if (p == '/api/app/avis-de-recherche/p1') {
        return _json({
          'id': 'p1',
          'statut': etatFinal,
          if (etatFinal == 'pret') 'image_b64': _png,
        });
      }
      if (p == '/api/app/explorer/generation-status') {
        return _json({'is_premium': false, 'can_generate': false});
      }
      return _json({}, 404);
    }),
  );
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore('tk'),
    ),
    profileApi: ProfileApi(client),
    consultationApi: ConsultationApi(client),
    tirageApi: TirageApi(client),
    rewardsApi: RewardsApi(client),
    avisCompteApi: AvisCompteApi(client: client),
  );
  return (auth: auth, posts: posts);
}

Future<void> _pomper(WidgetTester t, [int n = 10]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> grand(WidgetTester t) async {
    t.view.physicalSize = const Size(1080, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  testWidgets('Tirages : 1er avis de recherche dans « Gratuits aujourd’hui »', (
    t,
  ) async {
    await grand(t);
    final r = _rig();
    await t.pumpWidget(
      AuthScope(
        controller: r.auth,
        child: const MaterialApp(home: Scaffold(body: ExplorerScreen())),
      ),
    );
    await _pomper(t);
    expect(find.byKey(const Key('tirages-avis')), findsOneWidget);
    expect(find.text('Gratuit ce jour'), findsNWidgets(5));
  });

  testWidgets('Tirages : « Défi du jour » ouvre les 3 jeux', (t) async {
    await grand(t);
    final r = _rig();
    await t.pumpWidget(
      AuthScope(
        controller: r.auth,
        child: const MaterialApp(home: Scaffold(body: ExplorerScreen())),
      ),
    );
    await _pomper(t);
    final carte = find.byKey(const Key('tirages-defi-du-jour'));
    expect(carte, findsOneWidget);
    await t.ensureVisible(carte);
    await t.tap(carte);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Le Jeu Auryel'), findsOneWidget);
    expect(find.text('Suite intuitive'), findsOneWidget);
    expect(find.text('Carte cachée'), findsOneWidget);
  });

  testWidgets('Tirages : avis déjà fait -> 0,99 € et achat avant les '
      'questions', (t) async {
    await grand(t);
    final r = _rig(gratuit: false);
    await t.pumpWidget(
      AuthScope(
        controller: r.auth,
        child: const MaterialApp(home: Scaffold(body: ExplorerScreen())),
      ),
    );
    await _pomper(t);
    expect(find.text('Gratuit ce jour'), findsNWidgets(4));
    await t.tap(find.byKey(const Key('tirages-avis')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('achat-tirage-sheet')), findsOneWidget);
    expect(find.text('Avis de recherche'), findsWidgets);
  });

  testWidgets('3 questions, portrait, affiche avec Partager et Envoyer', (
    t,
  ) async {
    await grand(t);
    final r = _rig();
    await t.pumpWidget(
      AuthScope(
        controller: r.auth,
        child: MaterialApp(
          home: AvisDeRechercheScreen(
            api: r.auth.avisCompteApi,
            attente: const Duration(milliseconds: 10),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const Key('avis-option-femme')));
    await t.pump();
    await t.tap(find.byKey(const Key('avis-option-25_34')));
    await t.pump();
    await t.tap(find.byKey(const Key('avis-option-cheveux_longs')));
    await _pomper(t);
    expect(r.posts.single, contains('cheveux_longs'));
    expect(find.byKey(const Key('avis-affiche')), findsOneWidget);
    expect(find.byKey(const Key('avis-partager')), findsOneWidget);
    expect(find.byKey(const Key('avis-envoyer')), findsOneWidget);
    expect(find.byKey(const Key('avis-enregistrer')), findsOneWidget);
  });

  testWidgets('image impossible : message clair, tirage rendu', (t) async {
    await grand(t);
    final r = _rig(etatFinal: 'echec');
    await t.pumpWidget(
      AuthScope(
        controller: r.auth,
        child: MaterialApp(
          home: AvisDeRechercheScreen(
            api: r.auth.avisCompteApi,
            attente: const Duration(milliseconds: 10),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const Key('avis-option-homme')));
    await t.pump();
    await t.tap(find.byKey(const Key('avis-option-35_44')));
    await t.pump();
    await t.tap(find.byKey(const Key('avis-option-barbe')));
    await _pomper(t);
    expect(find.byKey(const Key('avis-erreur')), findsOneWidget);
    expect(find.textContaining('rendu'), findsOneWidget);
  });

  test('notification « Avis de recherche gratuit aujourd’hui » -> Tirages', () {
    final p = NotificationPayload.fromData({'type': 'avis_gratuit'});
    expect(p.type, NotificationType.avisGratuit);
    expect(
      const NotificationRouter().routeForPayload(p)!.tabIndex,
      kTabExplorer,
    );
  });
}
