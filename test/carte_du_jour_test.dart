import 'dart:math';

import 'package:auryel/screens/carte_du_jour_screen.dart';
import 'package:auryel/screens/tirage_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Carte du jour (22/11/2026) : UNE carte, une fois par jour. Avant, la tuile
// ouvrait un tirage de 3 cartes gratuit et sans limite.
void main() {
  Future<void> ouvrir(WidgetTester t, DateTime jour, {int graine = 1}) async {
    await t.pumpWidget(
      MaterialApp(
        home: CarteDuJourScreen(random: Random(graine), now: () => jour),
      ),
    );
    await t.pump(const Duration(milliseconds: 600));
  }

  testWidgets('une seule carte, la même toute la journée', (t) async {
    SharedPreferences.setMockInitialValues({});
    final jour = DateTime(2026, 11, 22, 9);
    await ouvrir(t, jour);
    expect(find.byType(TirageScreen), findsNothing);
    expect(find.byKey(const Key('carte-du-jour-reveler')), findsOneWidget);
    await t.tap(find.byKey(const Key('carte-du-jour-reveler')));
    await t.pump(const Duration(seconds: 3));
    expect(find.byKey(const Key('carte-du-jour-carte')), findsOneWidget);
    final p = await SharedPreferences.getInstance();
    final garde = p.getString(CarteDuJourScreen.cle);
    expect(garde, startsWith('2026-11-22|'));

    // Rouverte le même jour (autre hasard) : déjà révélée, même carte.
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    await ouvrir(t, jour.add(const Duration(hours: 10)), graine: 99);
    expect(find.byKey(const Key('carte-du-jour-reveler')), findsNothing);
    expect(p.getString(CarteDuJourScreen.cle), garde);
    expect(find.textContaining('demain'), findsOneWidget);

    // Le lendemain : une nouvelle carte à révéler.
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    await ouvrir(t, DateTime(2026, 11, 23, 8));
    expect(find.byKey(const Key('carte-du-jour-reveler')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  });
}
