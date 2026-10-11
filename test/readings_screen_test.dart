import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/readings_api.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/reading.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/readings_screen.dart';
import 'package:auryel/state/auth_controller.dart';

// Écrans des lectures approfondies (11/10/2026).

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> _reading(String status, {String? content}) => {
  'id': 'r1',
  'product_id': kReportYearProductId,
  'kind': 'year',
  'status': status,
  'title': 'Ton année à venir · Octobre 2026 – Septembre 2027',
  'advisor_name': 'Théa',
  'created_at': '2026-10-11T12:00:00+00:00',
  'content': ?content,
};

Widget _app(
  Widget child,
  Future<http.Response> Function(http.Request) handler,
) {
  final client = ApiClient(
    httpClient: MockClient(handler),
    baseUrl: 'http://test.local',
  );
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore('tok'),
    ),
    profileApi: ProfileApi(client),
    consultationApi: ConsultationApi(client),
    tirageApi: TirageApi(client),
    rewardsApi: RewardsApi(client),
    readingsApi: ReadingsApi(client),
  );
  return AuthScope(
    controller: auth,
    child: MaterialApp(home: child),
  );
}

Future<void> _pump(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('catalogue en détresse : aucune offre, message de soin', (
    t,
  ) async {
    await t.pumpWidget(
      _app(const ReadingsCatalogScreen(), (req) async {
        return _json({'distress': true, 'products': []});
      }),
    );
    await _pump(t);
    expect(find.byKey(const Key('readings-distress')), findsOneWidget);
    expect(find.textContaining('3114'), findsOneWidget);
    expect(find.textContaining('Recevoir ma lecture'), findsNothing);
  });

  testWidgets('catalogue sans prix Store : bouton « Bientôt disponible »', (
    t,
  ) async {
    await t.pumpWidget(
      _app(const ReadingsCatalogScreen(), (req) async {
        return _json({
          'distress': false,
          'products': [
            {
              'product_id': kReportYearProductId,
              'kind': 'year',
              'title': 'Ton année à venir',
              'description': 'Les douze prochains mois.',
              'includes': ['Amour, travail, argent et énergie sur 12 mois'],
              'needs_relative': false,
            },
          ],
        });
      }),
    );
    await _pump(t);
    expect(find.text('Ton année à venir'), findsOneWidget);
    expect(
      find.text('Amour, travail, argent et énergie sur 12 mois'),
      findsOneWidget,
    );
    // Jamais de prix en dur : sans produit Store, pas de prix affiché.
    expect(find.text('Bientôt disponible'), findsOneWidget);
    expect(find.textContaining('€'), findsNothing);
  });

  testWidgets('lecture : rédaction puis affichage par sections', (t) async {
    final paths = <String>[];
    await t.pumpWidget(
      _app(const ReadingScreen(readingId: 'r1'), (req) async {
        paths.add('${req.method} ${req.url.path}');
        if (req.method == 'GET') return _json({'reading': _reading('pending')});
        return _json({
          'reading': _reading(
            'ready',
            content:
                '## L’élan de ton année\nUn souffle neuf.\n\n## Amour\n'
                'Un lien se clarifie.\n— Théa',
          ),
        });
      }),
    );
    await _pump(t);
    expect(paths, [
      'GET /api/app/readings/r1',
      'POST /api/app/readings/r1/generate',
    ]);
    expect(find.byKey(const Key('reading-title')), findsOneWidget);
    expect(find.text('Amour'), findsOneWidget);
    expect(find.text('Un lien se clarifie. — Théa'), findsOneWidget);
    expect(find.byKey(const Key('reading-share')), findsOneWidget);
  });

  testWidgets('lecture de couple sans proche : choix demandé', (t) async {
    await t.pumpWidget(
      _app(const ReadingScreen(readingId: 'r1'), (req) async {
        return _json({'reading': _reading('needs_relative')});
      }),
    );
    await _pump(t);
    expect(find.byKey(const Key('reading-choose-relative')), findsOneWidget);
  });

  testWidgets('échec de rédaction : réessayer sans repayer', (t) async {
    var calls = 0;
    await t.pumpWidget(
      _app(const ReadingScreen(readingId: 'r1'), (req) async {
        if (req.method == 'GET') return _json({'reading': _reading('failed')});
        calls++;
        if (calls == 1) return _json({'error': 'generation_failed'}, 503);
        return _json({
          'reading': _reading('ready', content: '## Amour\nTout va.'),
        });
      }),
    );
    await _pump(t);
    expect(find.byKey(const Key('reading-retry')), findsOneWidget);
    expect(find.textContaining('tu ne paieras pas'), findsOneWidget);
    await t.tap(find.byKey(const Key('reading-retry')));
    await _pump(t);
    expect(find.text('Tout va.'), findsOneWidget);
  });

  testWidgets('signal de détresse aigu : lecture reportée, 3114', (t) async {
    await t.pumpWidget(
      _app(const ReadingScreen(readingId: 'r1'), (req) async {
        if (req.method == 'GET') return _json({'reading': _reading('pending')});
        return _json({'error': 'not_now'}, 409);
      }),
    );
    await _pump(t);
    expect(find.byKey(const Key('reading-not-now')), findsOneWidget);
    expect(find.textContaining('3114'), findsOneWidget);
  });

  testWidgets('Mes lectures : liste, statut à compléter', (t) async {
    await t.pumpWidget(
      _app(const MyReadingsScreen(), (req) async {
        return _json({
          'readings': [
            {..._reading('ready'), 'excerpt': 'Un souffle neuf…'},
            {
              ..._reading('needs_relative'),
              'id': 'r2',
              'title': 'Lecture de couple',
            },
          ],
        });
      }),
    );
    await _pump(t);
    expect(find.text('Un souffle neuf…'), findsOneWidget);
    expect(find.text('À compléter : choisis le proche'), findsOneWidget);
  });
}
