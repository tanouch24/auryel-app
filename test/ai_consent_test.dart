import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/ai_consent_store.dart';
import 'package:auryel/screens/ai_consent_screen.dart';

void main() {
  Widget app() => const MaterialApp(
    home: AiConsentGate(child: Scaffold(body: Text('APP'))),
  );

  testWidgets('sans accord : écran d’accord, pas l’app', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(app());
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ai-consent-screen')), findsOneWidget);
    expect(find.text('APP'), findsNothing);
    expect(find.textContaining('OpenAI'), findsOneWidget);
  });

  testWidgets('accepter enregistre l’accord et ouvre l’app', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(app());
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('ai-consent-accept')));
    await t.pumpAndSettle();
    expect(find.text('APP'), findsOneWidget);
    expect(await AiConsentStore.hasConsented(), isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AiConsentStore.kAtKey), isNotNull);
  });

  testWidgets('accord déjà donné : l’app directement', (t) async {
    SharedPreferences.setMockInitialValues({
      AiConsentStore.kKey: AiConsentStore.currentVersion,
    });
    await t.pumpWidget(app());
    await t.pumpAndSettle();
    expect(find.text('APP'), findsOneWidget);
    expect(find.byKey(const Key('ai-consent-screen')), findsNothing);
  });

  testWidgets('le retour arrière ne contourne pas l’écran', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(app());
    await t.pumpAndSettle();
    final popped = await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(popped, isTrue);
    expect(find.byKey(const Key('ai-consent-screen')), findsOneWidget);
  });
}
