import 'dart:io';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/screens/salle_pendule_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _interdits = RegExp(
  r'machine à sous|casino|jackpot|\bmises?\b|\bparis?\b|777|pièce|loterie|'
  r'tombola|\bloto\b|gros lot|\boui\b|\bnon\b',
  caseSensitive: false,
);

List<String> _textes(WidgetTester t) => [
  for (final w in t.widgetList<Text>(find.byType(Text)))
    w.data ?? w.textSpan?.toPlainText() ?? '',
  for (final w in t.widgetList<RichText>(find.byType(RichText)))
    w.text.toPlainText(),
];

SallePartie _partie({
  String domaine = 'amour',
  int gain = 2,
  bool deja = false,
}) => SallePartie(
  jeu: 'pendule',
  resultat: {
    'domaine': domaine,
    'energie': 'clarte',
    'titre': 'La clarté',
    'message': 'Ce qui était flou se dessine, fais confiance à ce que tu vois.',
  },
  gain: gain,
  jetons: 7,
  dejaJoue: deja,
  serie: const SalleSerie(jours: 2),
);

Future<void> _ouvrir(WidgetTester t, Widget ecran) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              key: const Key('ouvrir'),
              onPressed: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => ecran)),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.byKey(const Key('ouvrir')));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('état initial : trois choix, bouton inactif sans choix', (
    t,
  ) async {
    var appels = 0;
    await _ouvrir(
      t,
      SallePenduleScreen(
        onJouer: (_, _) async {
          appels++;
          return _partie();
        },
      ),
    );
    expect(find.byKey(const Key('pendule-dessin')), findsOneWidget);
    expect(find.text('Amour'), findsOneWidget);
    expect(find.text('Travail'), findsOneWidget);
    expect(find.text('Toi'), findsOneWidget);
    expect(find.text('Lancer le pendule'), findsOneWidget);
    await t.tap(find.byKey(const Key('pendule-lancer')));
    await t.pumpAndSettle();
    expect(appels, 0);
    expect(find.byKey(const Key('salle-resultat-message')), findsNothing);
    expect(t.takeException(), isNull);
  });

  for (final choix in ['amour', 'travail', 'toi']) {
    testWidgets('choix « $choix » envoyé au serveur', (t) async {
      final appels = <List<Object?>>[];
      await _ouvrir(
        t,
        SallePenduleScreen(
          onJouer: (jeu, c) async {
            appels.add([jeu, c]);
            return _partie(domaine: choix);
          },
        ),
      );
      await t.tap(find.byKey(Key('pendule-$choix')));
      await t.pump();
      await t.tap(find.byKey(const Key('pendule-lancer')));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('salle-resultat-message')), findsNothing);
      await t.pumpAndSettle();
      expect(appels, [
        ['pendule', choix],
      ]);
      expect(find.text('La clarté'), findsOneWidget);
      expect(find.textContaining('Ce qui était flou'), findsOneWidget);
      expect(find.textContaining('jeton'), findsNothing);
      expect(find.byKey(const Key('pendule-lancer')), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('gain 0 : jamais « +0 »', (t) async {
    await _ouvrir(
      t,
      SallePenduleScreen(onJouer: (_, _) async => _partie(gain: 0)),
    );
    await t.tap(find.byKey(const Key('pendule-toi')));
    await t.pump();
    await t.tap(find.byKey(const Key('pendule-lancer')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('salle-resultat-message')), findsOneWidget);
    expect(find.byKey(const Key('salle-resultat-gain')), findsNothing);
    expect(_textes(t).any((s) => s.contains('+0')), isFalse);
  });

  testWidgets('partie du jour : résultat direct, aucun appel', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      SallePenduleScreen(
        onJouer: (_, _) async {
          appels++;
          return _partie();
        },
        partieDuJour: const SalleJeu(
          jeu: 'pendule',
          joue: true,
          gain: 1,
          resultat: {
            'domaine': 'travail',
            'energie': 'patience',
            'titre': 'La patience',
            'message': 'Ce que tu construis prend racine.',
          },
        ),
      ),
    );
    expect(appels, 0);
    expect(find.text('La patience'), findsOneWidget);
    expect(find.text('Ce que tu construis prend racine.'), findsOneWidget);
    expect(find.textContaining('jeton'), findsNothing);
    expect(find.byKey(const Key('pendule-lancer')), findsNothing);
  });

  testWidgets('coupure réseau : message doux puis Réessayer', (t) async {
    final appels = <Object?>[];
    await _ouvrir(
      t,
      SallePenduleScreen(
        onJouer: (_, c) async {
          appels.add(c);
          if (appels.length == 1) throw Exception('réseau');
          return _partie();
        },
      ),
    );
    await t.tap(find.byKey(const Key('pendule-amour')));
    await t.pump();
    await t.tap(find.byKey(const Key('pendule-lancer')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pendule-erreur')), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.byKey(const Key('salle-resultat-message')), findsNothing);
    await t.tap(find.byKey(const Key('pendule-erreur')));
    await t.pumpAndSettle();
    expect(appels, ['amour', 'amour']);
    expect(find.text('La clarté'), findsOneWidget);
  });

  testWidgets(
    'déjà joué (autre domaine) : domaine du serveur, arrivée courte',
    (t) async {
      final appels = <Object?>[];
      await _ouvrir(
        t,
        SallePenduleScreen(
          onJouer: (_, c) async {
            appels.add(c);
            if (appels.length == 1) throw Exception('réseau');
            return _partie(domaine: 'travail', gain: 1, deja: true);
          },
        ),
      );
      await t.tap(find.byKey(const Key('pendule-amour')));
      await t.pump();
      await t.tap(find.byKey(const Key('pendule-lancer')));
      await t.pumpAndSettle();
      // Après la coupure, on change d'avis avant de réessayer.
      await t.tap(find.byKey(const Key('pendule-toi')));
      await t.pump();
      await t.tap(find.byKey(const Key('pendule-erreur')));
      await t.pump(const Duration(milliseconds: 1600));
      await t.pump(const Duration(milliseconds: 16));
      await t.pump(const Duration(milliseconds: 1300));
      await t.pump();
      expect(appels, ['amour', 'toi']);
      expect(find.text('La clarté'), findsOneWidget);
      expect(find.text('Ton énergie du jour · Travail'), findsOneWidget);
      expect(find.textContaining('Toi'), findsNothing);
      await t.pumpAndSettle();
    },
  );

  testWidgets('429 : message neutre, pas « Connexion perdue »', (t) async {
    await _ouvrir(
      t,
      SallePenduleScreen(
        onJouer: (_, _) async => throw ApiException(429, code: 'trop_vite'),
      ),
    );
    await t.tap(find.byKey(const Key('pendule-amour')));
    await t.pump();
    await t.tap(find.byKey(const Key('pendule-lancer')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pendule-erreur')), findsOneWidget);
    expect(find.textContaining('Connexion perdue'), findsNothing);
    expect(
      find.textContaining('ne peut pas se balancer pour le moment'),
      findsOneWidget,
    );
  });

  testWidgets('403 : l’écran se ferme', (t) async {
    await _ouvrir(
      t,
      SallePenduleScreen(
        onJouer: (_, _) async => throw ApiException(403, code: 'distress'),
      ),
    );
    await t.tap(find.byKey(const Key('pendule-amour')));
    await t.pump();
    await t.tap(find.byKey(const Key('pendule-lancer')));
    await t.pumpAndSettle();
    expect(find.byType(SallePenduleScreen), findsNothing);
    expect(find.byKey(const Key('ouvrir')), findsOneWidget);
  });

  testWidgets('mouvement réduit : résultat direct', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _ouvrir(t, SallePenduleScreen(onJouer: (_, _) async => _partie()));
    await t.tap(find.byKey(const Key('pendule-travail')));
    await t.pump();
    await t.tap(find.byKey(const Key('pendule-lancer')));
    await t.pump();
    await t.pump();
    expect(find.text('La clarté'), findsOneWidget);
  });

  testWidgets('aucun mot interdit (ni oui ni non), aucun débordement', (
    t,
  ) async {
    await _ouvrir(t, SallePenduleScreen(onJouer: (_, _) async => _partie()));
    for (final s in _textes(t)) {
      expect(_interdits.hasMatch(s), isFalse, reason: s);
    }
    await t.tap(find.byKey(const Key('pendule-amour')));
    await t.pump();
    await t.tap(find.byKey(const Key('pendule-lancer')));
    await t.pumpAndSettle();
    for (final s in _textes(t)) {
      expect(_interdits.hasMatch(s), isFalse, reason: s);
    }
    expect(t.takeException(), isNull);
    final source = File('lib/screens/salle_pendule_screen.dart')
        .readAsStringSync();
    expect(
      RegExp(
        r'machine à sous|casino|jackpot|\bmises?\b|\bparis?\b|777|pièce|'
        r'loterie|tombola|\bloto\b|gros lot',
        caseSensitive: false,
      ).hasMatch(source),
      isFalse,
    );
  });
}
