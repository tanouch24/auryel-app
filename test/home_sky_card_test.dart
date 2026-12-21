import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/data/streak_sync.dart';
import 'package:auryel/widgets/home_sky_card.dart';
import 'package:auryel/widgets/lune_dessinee.dart';

// « Ton ciel du jour » en haut de l'accueil (lot habitude, 11/10/2026).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StreakSync.instance.resetForTest();
  });

  Future<void> pump(WidgetTester t, SkyLoader loader) => t.pumpWidget(
    MaterialApp(
      home: Scaffold(body: HomeSkyCard(loader: loader)),
    ),
  );

  testWidgets('chargement puis signe, phrase, lune et série', (t) async {
    final c = Completer<SkyToday?>();
    StreakSync.instance.view.value = const StreakView(
      current: 4,
      best: 9,
      activeToday: true,
      fromServer: true,
    );
    await pump(t, () => c.future);
    expect(find.byKey(const Key('home-sky-loading')), findsOneWidget);

    c.complete(
      SkyToday.fromJson({
        'sign': 'Lion',
        'horoscope': 'Une belle énergie t’accompagne.',
        'moon': {'fraction': 0.5, 'event': 'full'},
      }),
    );
    await t.pumpAndSettle();
    expect(find.text('TON CIEL DU JOUR · LION'), findsOneWidget);
    expect(find.text('Une belle énergie t’accompagne.'), findsOneWidget);
    expect(find.byType(LuneDessinee), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('home-sky-streak')),
        matching: find.text('4'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('erreur serveur : la carte reste, lune locale', (t) async {
    await pump(t, () async => throw Exception('503'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('home-sky-card')), findsOneWidget);
    expect(find.text('Ton ciel se dévoile dans un instant.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('appui : détail avec horoscope complet et record', (t) async {
    StreakSync.instance.view.value = const StreakView(
      current: 3,
      best: 7,
      activeToday: true,
      fromServer: true,
    );
    await pump(
      t,
      () async => SkyToday.fromJson({
        'sign': 'Poissons',
        'horoscope': 'Ta journée s’ouvre doucement.',
        'moon': {'fraction': 0.25},
      }),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('home-sky-card')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('home-sky-detail')), findsOneWidget);
    expect(find.text('Poissons'), findsOneWidget);
    expect(find.text('Record : 7 jours'), findsOneWidget);
    // Hors session, l'action est gardée en local : la série reste lisible.
    expect(StreakSync.instance.view.value.activeToday, isTrue);
  });

  // 11/11/2026 : l'entrée ne demande plus la date de naissance ; le ciel
  // explique pourquoi il est vide (le bouton n'apparaît qu'avec un compte).
  testWidgets('sans signe : explication, pas de bouton hors session', (
    t,
  ) async {
    await pump(
      t,
      () async => SkyToday.fromJson({
        'moon': {'fraction': 0.1},
      }),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('home-sky-card')));
    await t.pumpAndSettle();
    expect(find.textContaining('Donne ta date de naissance'), findsOneWidget);
    expect(find.byKey(const Key('home-sky-add-birthdate')), findsNothing);
  });
}
