import 'dart:io';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/screens/salle_gratter_screen.dart';
import 'package:auryel/widgets/salle_commun.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _interdits = RegExp(
  r'machine à sous|casino|jackpot|\bmises?\b|\bparis?\b|777|pièce|loterie|'
  r'tombola|\bloto\b|gros lot',
  caseSensitive: false,
);

List<String> _textes(WidgetTester t) => [
  for (final w in t.widgetList<Text>(find.byType(Text)))
    w.data ?? w.textSpan?.toPlainText() ?? '',
  for (final w in t.widgetList<RichText>(find.byType(RichText)))
    w.text.toPlainText(),
];

const _resultat = {
  'cartes': ['l_etoile', 'le_soleil', 'la_lune'],
  'mots': ['Espoir', 'Joie', 'Intuition'],
  'message': 'Ta journée s’éclaire, garde confiance en ce que tu ressens.',
};

SallePartie _partie({
  Map<String, dynamic> resultat = _resultat,
  int gain = 2,
  bool deja = false,
}) => SallePartie(
  jeu: 'gratter',
  resultat: resultat,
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

Future<void> _recevoir(WidgetTester t) async {
  await t.tap(find.byKey(const Key('gratter-commencer')));
  await t.pumpAndSettle();
}

/// Gratte la carte en zigzag sur toute sa surface.
Future<void> _gratter(WidgetTester t, int i) async {
  final zone = t.getRect(find.byKey(Key('gratter-carte-$i')));
  final g = await t.startGesture(zone.topLeft + const Offset(6, 6));
  for (var y = zone.top + 6; y < zone.bottom - 4; y += 12) {
    await g.moveTo(Offset(zone.right - 6, y));
    await g.moveTo(Offset(zone.left + 6, y + 6));
  }
  await g.up();
  await t.pump();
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
          jeu: const SalleJeu(jeu: 'gratter', joue: true),
          jetons: 7,
          onJouer: (_, _) async => _partie(),
          onParler: (_) {},
          child: SalleGratterScreen(
            onJouer: (_, _) async => _partie(),
            partieDuJour: const SalleJeu(
              jeu: 'gratter',
              joue: true,
              gain: 2,
              resultat: _resultat,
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

  testWidgets('état initial : bouton « Recevoir mes cartes », aucun appel', (
    t,
  ) async {
    var appels = 0;
    await _ouvrir(
      t,
      SalleGratterScreen(
        onJouer: (_, _) async {
          appels++;
          return _partie();
        },
      ),
    );
    expect(find.text('Les Cartes à gratter'), findsOneWidget);
    expect(find.text('Recevoir mes cartes'), findsOneWidget);
    expect(find.byKey(const Key('gratter-carte-0')), findsNothing);
    expect(find.byKey(const Key('gratter-tout')), findsNothing);
    expect(appels, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('recevoir : appel « gratter » sans choix, 3 cartes voilées', (
    t,
  ) async {
    final appels = <List<Object?>>[];
    await _ouvrir(
      t,
      SalleGratterScreen(
        onJouer: (jeu, c) async {
          appels.add([jeu, c]);
          return _partie();
        },
      ),
    );
    await _recevoir(t);
    expect(appels, [
      ['gratter', null],
    ]);
    for (var i = 0; i < 3; i++) {
      expect(find.byKey(Key('gratter-carte-$i')), findsOneWidget);
    }
    expect(find.byKey(const Key('gratter-tout')), findsOneWidget);
    expect(find.byKey(const Key('gratter-commencer')), findsNothing);
    // Les mots restent cachés tant que rien n'est gratté.
    for (final m in ['Espoir', 'Joie', 'Intuition']) {
      final o = t.widget<AnimatedOpacity>(
        find.ancestor(of: find.text(m), matching: find.byType(AnimatedOpacity)),
      );
      expect(o.opacity, 0);
    }
    expect(find.byKey(const Key('salle-resultat-message')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('gratter au doigt dévoile la carte ; les 3 : le message', (
    t,
  ) async {
    await _ouvrir(t, SalleGratterScreen(onJouer: (_, _) async => _partie()));
    await _recevoir(t);

    // Un petit trait ne suffit pas.
    final zone = t.getRect(find.byKey(const Key('gratter-carte-0')));
    await t.dragFrom(zone.center, const Offset(8, 0));
    await t.pumpAndSettle();
    AnimatedOpacity mot(String m) => t.widget<AnimatedOpacity>(
      find.ancestor(of: find.text(m), matching: find.byType(AnimatedOpacity)),
    );
    expect(mot('Espoir').opacity, 0);

    await _gratter(t, 0);
    await t.pumpAndSettle();
    expect(mot('Espoir').opacity, 1);
    expect(mot('Joie').opacity, 0);
    expect(find.byKey(const Key('salle-resultat-message')), findsNothing);

    await _gratter(t, 1);
    await _gratter(t, 2);
    await t.pumpAndSettle();
    expect(mot('Joie').opacity, 1);
    expect(mot('Intuition').opacity, 1);
    expect(find.textContaining('Ta journée s’éclaire'), findsOneWidget);
    expect(find.textContaining('jeton'), findsNothing);
    expect(find.byKey(const Key('gratter-tout')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('« Tout dévoiler » dévoile les 3 cartes', (t) async {
    await _ouvrir(t, SalleGratterScreen(onJouer: (_, _) async => _partie()));
    await _recevoir(t);
    await t.tap(find.byKey(const Key('gratter-tout')));
    await t.pumpAndSettle();
    for (final m in ['Espoir', 'Joie', 'Intuition']) {
      final o = t.widget<AnimatedOpacity>(
        find.ancestor(of: find.text(m), matching: find.byType(AnimatedOpacity)),
      );
      expect(o.opacity, 1);
    }
    expect(find.textContaining('Ta journée s’éclaire'), findsOneWidget);
    expect(find.textContaining('jeton'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('gain 0 : jamais « +0 »', (t) async {
    await _ouvrir(
      t,
      SalleGratterScreen(onJouer: (_, _) async => _partie(gain: 0)),
    );
    await _recevoir(t);
    await t.tap(find.byKey(const Key('gratter-tout')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('salle-resultat-message')), findsOneWidget);
    expect(find.byKey(const Key('salle-resultat-gain')), findsNothing);
    expect(_textes(t).any((s) => s.contains('+0')), isFalse);
  });

  testWidgets('partie du jour : cartes dévoilées, aucun appel', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      SalleGratterScreen(
        onJouer: (_, _) async {
          appels++;
          return _partie();
        },
        partieDuJour: const SalleJeu(
          jeu: 'gratter',
          joue: true,
          gain: 1,
          resultat: {
            'cartes': ['le_monde', 'la_force', 'l_ermite'],
            'mots': ['Accomplissement', 'Courage', 'Sagesse'],
            'message': 'Tu as tout ce qu’il faut en toi.',
          },
        ),
      ),
    );
    expect(appels, 0);
    expect(find.text('Accomplissement'), findsOneWidget);
    expect(find.text('Courage'), findsOneWidget);
    expect(find.text('Sagesse'), findsOneWidget);
    expect(find.text('Tu as tout ce qu’il faut en toi.'), findsOneWidget);
    expect(find.textContaining('jeton'), findsNothing);
    expect(find.byKey(const Key('gratter-commencer')), findsNothing);
    expect(find.byKey(const Key('gratter-tout')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('coupure réseau : message doux puis Réessayer', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      SalleGratterScreen(
        onJouer: (_, _) async {
          appels++;
          if (appels == 1) throw Exception('réseau');
          return _partie();
        },
      ),
    );
    await _recevoir(t);
    expect(find.byKey(const Key('gratter-erreur')), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.textContaining('Connexion perdue'), findsOneWidget);
    expect(find.byKey(const Key('gratter-carte-0')), findsNothing);
    await t.tap(find.byKey(const Key('gratter-erreur')));
    await t.pumpAndSettle();
    expect(appels, 2);
    expect(find.byKey(const Key('gratter-erreur-message')), findsNothing);
    expect(find.byKey(const Key('gratter-carte-0')), findsOneWidget);
  });

  testWidgets('déjà joué : cartes du serveur dévoilées, arrivée courte', (
    t,
  ) async {
    await _ouvrir(
      t,
      SalleGratterScreen(
        onJouer: (_, _) async => _partie(
          gain: 1,
          deja: true,
          resultat: const {
            'cartes': ['le_pape', 'la_justice', 'temperance'],
            'mots': ['Écoute', 'Équilibre', 'Patience'],
            'message': 'Prends ton temps aujourd’hui.',
          },
        ),
      ),
    );
    await t.tap(find.byKey(const Key('gratter-commencer')));
    await t.pump();
    await t.pump();
    expect(find.text('Écoute'), findsOneWidget);
    expect(find.text('Prends ton temps aujourd’hui.'), findsOneWidget);
    expect(find.byKey(const Key('gratter-tout')), findsNothing);
    await t.pumpAndSettle();
    expect(find.textContaining('jeton'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('429 : message neutre, pas « Connexion perdue »', (t) async {
    await _ouvrir(
      t,
      SalleGratterScreen(
        onJouer: (_, _) async => throw ApiException(429, code: 'trop_vite'),
      ),
    );
    await _recevoir(t);
    expect(find.byKey(const Key('gratter-erreur')), findsOneWidget);
    expect(find.textContaining('Connexion perdue'), findsNothing);
    expect(find.textContaining('pour le moment'), findsOneWidget);
  });

  testWidgets('503 : les cartes se reposent', (t) async {
    await _ouvrir(
      t,
      SalleGratterScreen(onJouer: (_, _) async => throw ApiException(503)),
    );
    await _recevoir(t);
    expect(find.textContaining('se reposent'), findsOneWidget);
    expect(find.textContaining('Connexion perdue'), findsNothing);
  });

  testWidgets('403 : l’écran se ferme', (t) async {
    await _ouvrir(
      t,
      SalleGratterScreen(
        onJouer: (_, _) async => throw ApiException(403, code: 'distress'),
      ),
    );
    await _recevoir(t);
    expect(find.byType(SalleGratterScreen), findsNothing);
    expect(find.byKey(const Key('ouvrir')), findsOneWidget);
  });

  testWidgets('mouvement réduit : un toucher dévoile la carte', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _ouvrir(t, SalleGratterScreen(onJouer: (_, _) async => _partie()));
    await t.tap(find.byKey(const Key('gratter-commencer')));
    await t.pump();
    await t.pump();
    for (var i = 0; i < 3; i++) {
      await t.tap(find.byKey(Key('gratter-carte-$i')));
      await t.pump();
    }
    await t.pump();
    expect(find.textContaining('Ta journée s’éclaire'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('aucun mot interdit, aucun débordement', (t) async {
    await _ouvrir(t, SalleGratterScreen(onJouer: (_, _) async => _partie()));
    for (final s in _textes(t)) {
      expect(_interdits.hasMatch(s), isFalse, reason: s);
    }
    await _recevoir(t);
    for (final s in _textes(t)) {
      expect(_interdits.hasMatch(s), isFalse, reason: s);
    }
    await t.tap(find.byKey(const Key('gratter-tout')));
    await t.pumpAndSettle();
    for (final s in _textes(t)) {
      expect(_interdits.hasMatch(s), isFalse, reason: s);
    }
    expect(t.takeException(), isNull);
    final source = File('lib/screens/salle_gratter_screen.dart')
        .readAsStringSync();
    expect(_interdits.hasMatch(source), isFalse);
  });

  testWidgets('cache des voiles borné, quelle que soit la largeur', (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final largeur in [320.0, 360.0, 390.0, 414.0, 600.0, 800.0]) {
      t.view.physicalSize = Size(largeur, 900);
      await t.pumpWidget(
        MaterialApp(
          home: SalleGratterScreen(
            key: ValueKey(largeur),
            onJouer: (_, _) async => _partie(),
          ),
        ),
      );
      await t.tap(find.byKey(const Key('gratter-commencer')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('gratter-carte-0')), findsOneWidget);
    }
    expect(salleGratterFondsEnCache(), inInclusiveRange(1, 4));
    expect(t.takeException(), isNull);
  });
}
