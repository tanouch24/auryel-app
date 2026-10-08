import 'dart:convert';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/structured_explorer_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/compatibility_screen.dart';
import 'package:auryel/screens/dreams_screen.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Décision produit (08/10/2026) : une expérience s'ouvre toujours sur son
/// entrée ; la dernière lecture est proposée par « Revoir ma dernière
/// lecture ».
void main() {
  AuthController auth(String type, {required bool hasLatest}) {
    final client = ApiClient(
      baseUrl: 'https://api.example.test',
      httpClient: MockClient((r) async {
        if (hasLatest && r.url.path == '/api/explorer/$type/latest') {
          return http.Response(
            jsonEncode({
              'reading_id': 'r-1',
              'experience_type': type,
              'advisor_id': 'luna',
              'input': {},
              'result': {
                'title': 'Titre enregistré',
                'summary': 'S.',
                'reflection': 'R.',
              },
              'created_at': '2026-10-08T08:00:00Z',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }),
    );
    return AuthController(
      repository: AuthRepository(
        api: AuthApi(client),
        tokenStore: InMemoryTokenStore('tok'),
      ),
      profileApi: ProfileApi(client),
      consultationApi: ConsultationApi(client),
      tirageApi: TirageApi(client),
      structuredExplorerApi: StructuredExplorerApi(client),
    );
  }

  for (final (type, screen) in [
    ('dreams', const DreamsScreen()),
    ('compatibility', const CompatibilityScreen()),
  ]) {
    testWidgets('$type : entrée d’abord, lien vers la dernière lecture', (
      t,
    ) async {
      t.view.physicalSize = const Size(800, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        AuthScope(
          controller: auth(type, hasLatest: true),
          child: MaterialApp(home: screen),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey('$type-entry')), findsOneWidget);
      expect(find.byKey(ValueKey('$type-result')), findsNothing);
      final link = find.byKey(Key('$type-last-reading'));
      await t.ensureVisible(link);
      await t.tap(link);
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey('$type-result')), findsOneWidget);
      expect(find.text('Titre enregistré'), findsOneWidget);
    });

    testWidgets('$type : sans lecture enregistrée, pas de lien', (t) async {
      await t.pumpWidget(
        AuthScope(
          controller: auth(type, hasLatest: false),
          child: MaterialApp(home: screen),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(Key('$type-last-reading')), findsNothing);
    });
  }
}
