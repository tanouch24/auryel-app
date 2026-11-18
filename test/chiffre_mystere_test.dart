import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/chiffre_mystere.dart';
import 'package:auryel/data/tirages_du_jour.dart';
import 'package:auryel/screens/chiffre_mystere_screen.dart';

// Chiffre mystère dans l'onglet Tirages (18/11/2026) : gratuit, sans IA.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('1 à 31 se réduit à 1..9 et chaque nombre a un sens et un conseil', () {
    expect(reduireChiffre(7), 7);
    expect(reduireChiffre(17), 8);
    expect(reduireChiffre(29), 2);
    expect(reduireChiffre(19), 1);
    for (var n = 1; n <= 31; n++) {
      final s = kSensDesChiffres[reduireChiffre(n)];
      expect(s, isNotNull, reason: '$n');
      expect(s!.message.length, greaterThan(60));
      expect(s.conseil.length, greaterThan(40));
    }
  });

  testWidgets('pense à 17 : 5 grilles, le chiffre, puis son sens', (t) async {
    t.view.physicalSize = const Size(1080, 3200);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: ChiffreMystereScreen()));
    await t.tap(find.byKey(const Key('chiffre-commencer')));
    await t.pumpAndSettle();
    // 17 = 1 + 16 : grilles 1 et 5.
    for (final oui in [true, false, false, false, true]) {
      await t.tap(find.byKey(Key(oui ? 'chiffre-oui' : 'chiffre-non')));
      await t.pumpAndSettle();
    }
    expect(find.text('17'), findsOneWidget);
    await t.tap(find.byKey(const Key('chiffre-exact')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('chiffre-sens')), findsOneWidget);
    expect(find.textContaining('1 + 7 = 8'), findsOneWidget);
    expect(find.textContaining('avec ton guide'), findsOneWidget);
    expect(find.byKey(const Key('partager-chiffre_mystere')), findsOneWidget);
    expect(await TiragesDuJour.fait(TiragesDuJour.chiffreMystere), isTrue);
  });
}
