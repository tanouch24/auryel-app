import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/screens/ai_consent_screen.dart';

/// 11/11/2026 (décision juridique) : plus aucun écran d'information sur
/// l'IA. La porte laisse toujours passer, avec ou sans accord enregistré.
void main() {
  Widget app() => const MaterialApp(
    home: AiConsentGate(child: Scaffold(body: Text('APP'))),
  );

  testWidgets('sans accord enregistré : l’app directement, aucun écran IA', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(app());
    await t.pumpAndSettle();
    expect(find.text('APP'), findsOneWidget);
    expect(find.byKey(const Key('ai-consent-screen')), findsNothing);
    expect(find.textContaining('intelligence artificielle'), findsNothing);
  });

  testWidgets('accord déjà donné : l’app directement', (t) async {
    SharedPreferences.setMockInitialValues({'ai_consent.accepted_version': 1});
    await t.pumpWidget(app());
    await t.pumpAndSettle();
    expect(find.text('APP'), findsOneWidget);
    expect(find.byKey(const Key('ai-consent-screen')), findsNothing);
  });
}
