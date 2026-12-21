import 'dart:io';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/screens/salle_roue_screen.dart';
import 'package:auryel/widgets/salle_commun.dart';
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

SallePartie _partie({String signe = 'lion', int gain = 2, bool deja = false}) =>
    SallePartie(
      jeu: 'roue',
      resultat: {
        'signe': signe,
        'message': 'Le Lion veille sur ta journée, avance le cœur ouvert.',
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
  testWidgets('résultat : tient sur un écran de téléphone', (t) async {
    t.view.physicalSize = const Size(1206, 2622);
    t.view.devicePixelRatio = 3;
    t.view.padding = const FakeViewPadding(top: 186, bottom: 102);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: SalleContexte(
          jeu: const SalleJeu(jeu: 'roue', joue: true),
          jetons: 7,
          onJouer: (_, _) async => _partie(),
          onParler: (_) {},
          child: SalleRoueScreen(
            onJouer: (_, _) async => _partie(),
            partieDuJour: const SalleJeu(
              jeu: 'roue',
              joue: true,
              gain: 2,
              resultat: {
                'signe': 'lion',
                'message':
                    'Le Lion veille sur toi : ose demander ce que tu attends.',
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('salle-parler')), findsOneWidget);
    // Tout tient au-dessus des boutons : rien à faire défiler.
    final pos = t
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(pos.maxScrollExtent, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('état initial : roue, aiguille, bouton, aucun résultat', (
    t,
  ) async {
    await _ouvrir(t, SalleRoueScreen(onJouer: (_, _) async => _partie()));
    expect(find.byKey(const Key('roue-dessin')), findsOneWidget);
    expect(find.byKey(const Key('roue-lancer')), findsOneWidget);
    expect(find.text('Lancer la roue'), findsOneWidget);
    expect(find.byKey(const Key('salle-resultat-message')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('lancer : appel « roue » sans choix, signe et gain', (t) async {
    final appels = <List<Object?>>[];
    await _ouvrir(
      t,
      SalleRoueScreen(
        onJouer: (jeu, choix) async {
          appels.add([jeu, choix]);
          return _partie();
        },
      ),
    );
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pump(const Duration(milliseconds: 400));
    // Pendant le tour : rien n'est promis.
    expect(find.byKey(const Key('salle-resultat-message')), findsNothing);
    await t.pumpAndSettle();
    expect(appels, [
      ['roue', null],
    ]);
    expect(find.text('Lion'), findsOneWidget);
    expect(find.textContaining('Le Lion veille'), findsOneWidget);
    expect(find.textContaining('jeton'), findsNothing);
    expect(find.byKey(const Key('roue-lancer')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('gain 0 : jamais « +0 »', (t) async {
    await _ouvrir(
      t,
      SalleRoueScreen(onJouer: (_, _) async => _partie(gain: 0)),
    );
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('salle-resultat-message')), findsOneWidget);
    expect(find.byKey(const Key('salle-resultat-gain')), findsNothing);
    expect(_textes(t).any((s) => s.contains('+0')), isFalse);
  });

  testWidgets('partie du jour : résultat direct, aucun appel', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      SalleRoueScreen(
        onJouer: (_, _) async {
          appels++;
          return _partie();
        },
        partieDuJour: const SalleJeu(
          jeu: 'roue',
          joue: true,
          gain: 1,
          resultat: {
            'signe': 'poissons',
            'message': 'Les Poissons te portent.',
          },
        ),
      ),
    );
    expect(appels, 0);
    expect(find.text('Poissons'), findsOneWidget);
    expect(find.text('Les Poissons te portent.'), findsOneWidget);
    expect(find.textContaining('jeton'), findsNothing);
    expect(find.byKey(const Key('roue-lancer')), findsNothing);
  });

  testWidgets('partie du jour pas encore jouée : bouton présent', (t) async {
    await _ouvrir(
      t,
      SalleRoueScreen(
        onJouer: (_, _) async => _partie(),
        partieDuJour: const SalleJeu(jeu: 'roue', joue: false),
      ),
    );
    expect(find.byKey(const Key('roue-lancer')), findsOneWidget);
  });

  testWidgets('coupure réseau : message doux puis Réessayer', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      SalleRoueScreen(
        onJouer: (_, _) async {
          appels++;
          if (appels == 1) throw Exception('réseau');
          return _partie();
        },
      ),
    );
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('roue-erreur')), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.byKey(const Key('salle-resultat-message')), findsNothing);
    await t.tap(find.byKey(const Key('roue-erreur')));
    await t.pumpAndSettle();
    expect(appels, 2);
    expect(find.text('Lion'), findsOneWidget);
    expect(find.byKey(const Key('roue-erreur')), findsNothing);
  });

  testWidgets('déjà joué : arrivée courte, résultat affiché', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      SalleRoueScreen(
        onJouer: (_, _) async {
          appels++;
          return _partie(signe: 'poissons', gain: 1, deja: true);
        },
      ),
    );
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pump(const Duration(milliseconds: 1300));
    await t.pump(const Duration(milliseconds: 16));
    await t.pump(const Duration(milliseconds: 1300));
    await t.pump();
    expect(appels, 1);
    expect(find.text('Poissons'), findsOneWidget);
    expect(find.textContaining('jeton'), findsNothing);
    expect(find.byKey(const Key('roue-lancer')), findsNothing);
    await t.pumpAndSettle();
  });

  testWidgets('429 : message neutre, pas « Connexion perdue »', (t) async {
    await _ouvrir(
      t,
      SalleRoueScreen(
        onJouer: (_, _) async => throw ApiException(429, code: 'trop_vite'),
      ),
    );
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('roue-erreur')), findsOneWidget);
    expect(find.textContaining('Connexion perdue'), findsNothing);
    expect(
      find.textContaining('ne peut pas tourner pour le moment'),
      findsOneWidget,
    );
  });

  testWidgets('403 : l’écran se ferme', (t) async {
    await _ouvrir(
      t,
      SalleRoueScreen(
        onJouer: (_, _) async =>
            throw ApiException(403, code: 'minor_declared'),
      ),
    );
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pumpAndSettle();
    expect(find.byType(SalleRoueScreen), findsNothing);
    expect(find.byKey(const Key('ouvrir')), findsOneWidget);
  });

  testWidgets('double toucher : un seul appel', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      SalleRoueScreen(
        onJouer: (_, _) async {
          appels++;
          return _partie();
        },
      ),
    );
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.tap(find.byKey(const Key('roue-lancer')), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(appels, 1);
  });

  testWidgets('mouvement réduit : résultat direct', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _ouvrir(t, SalleRoueScreen(onJouer: (_, _) async => _partie()));
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pump();
    await t.pump();
    expect(find.text('Lion'), findsOneWidget);
    expect(find.textContaining('jeton'), findsNothing);
  });

  testWidgets('aucun mot interdit, aucun débordement à 360 px', (t) async {
    await _ouvrir(t, SalleRoueScreen(onJouer: (_, _) async => _partie()));
    for (final s in _textes(t)) {
      expect(_interdits.hasMatch(s), isFalse, reason: s);
    }
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pumpAndSettle();
    for (final s in _textes(t)) {
      expect(_interdits.hasMatch(s), isFalse, reason: s);
    }
    expect(t.takeException(), isNull);
    final source = File('lib/screens/salle_roue_screen.dart')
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
