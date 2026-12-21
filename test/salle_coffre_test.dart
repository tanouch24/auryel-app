import 'dart:async';
import 'dart:io';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/screens/salle_coffre_screen.dart';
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

SallePartie _partie({
  int choix = 1,
  int gain = 2,
  bool deja = false,
  String message = 'Une porte s’ouvre devant toi, avance sans crainte.',
}) => SallePartie(
  jeu: 'coffre',
  resultat: {
    'cartes': ['l_etoile', 'le_soleil', 'la_lune'],
    'choix': choix,
    'message': message,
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
  testWidgets('état initial : trois coffres fermés, « Choisis ton coffre »', (
    t,
  ) async {
    var appels = 0;
    await _ouvrir(
      t,
      SalleCoffreScreen(
        onJouer: (_, _) async {
          appels++;
          return _partie();
        },
      ),
    );
    expect(find.text('Le Coffre aux Arcanes'), findsOneWidget);
    expect(find.text('Choisis ton coffre'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      expect(find.byKey(Key('coffre-$i')), findsOneWidget);
    }
    expect(appels, 0);
    expect(find.byKey(const Key('salle-resultat-message')), findsNothing);
    expect(t.takeException(), isNull);
  });

  for (final i in [0, 1, 2]) {
    testWidgets('coffre $i touché : choix $i envoyé, message affiché', (
      t,
    ) async {
      final appels = <List<Object?>>[];
      await _ouvrir(
        t,
        SalleCoffreScreen(
          onJouer: (jeu, c) async {
            appels.add([jeu, c]);
            return _partie(choix: i);
          },
        ),
      );
      await t.tap(find.byKey(Key('coffre-$i')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('salle-resultat-message')), findsNothing);
      await t.pumpAndSettle();
      expect(appels, [
        ['coffre', i],
      ]);
      expect(find.textContaining('Une porte s’ouvre'), findsOneWidget);
      expect(find.textContaining('jeton'), findsNothing);
      // Le titre du résultat : l'arcane du coffre choisi.
      const noms = ["L'Étoile", 'Le Soleil', 'La Lune'];
      expect(find.text(noms[i]), findsWidgets);
      expect(
        t.getSemantics(find.byKey(Key('coffre-$i'))).label,
        contains('ton coffre'),
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('second toucher ignoré, pendant et après l’appel', (t) async {
    final appels = <Object?>[];
    final reponse = Completer<SallePartie>();
    await _ouvrir(
      t,
      SalleCoffreScreen(
        onJouer: (_, c) {
          appels.add(c);
          return reponse.future;
        },
      ),
    );
    await t.tap(find.byKey(const Key('coffre-2')));
    await t.pump();
    await t.tap(find.byKey(const Key('coffre-0')));
    await t.tap(find.byKey(const Key('coffre-1')));
    await t.pump();
    expect(appels, [2]);
    reponse.complete(_partie(choix: 2));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('coffre-0')));
    await t.pumpAndSettle();
    expect(appels, [2]);
    expect(find.textContaining('Une porte s’ouvre'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('le coffre mis en avant vient du serveur', (t) async {
    await _ouvrir(
      t,
      SalleCoffreScreen(onJouer: (_, _) async => _partie(choix: 2)),
    );
    await t.tap(find.byKey(const Key('coffre-0')));
    await t.pumpAndSettle();
    // Titre du résultat = carte du coffre 2 (La Lune), pas du coffre 0.
    final titre = find.descendant(
      of: find.byType(Column),
      matching: find.text('La Lune'),
    );
    expect(titre, findsWidgets);
    final semantique = t.getSemantics(find.byKey(const Key('coffre-2')));
    expect(semantique.label, contains('ton coffre'));
    final autre = t.getSemantics(find.byKey(const Key('coffre-0')));
    expect(autre.label, isNot(contains('ton coffre')));
  });

  testWidgets('gain 0 : jamais « +0 »', (t) async {
    await _ouvrir(
      t,
      SalleCoffreScreen(onJouer: (_, _) async => _partie(gain: 0)),
    );
    await t.tap(find.byKey(const Key('coffre-1')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('salle-resultat-message')), findsOneWidget);
    expect(find.byKey(const Key('salle-resultat-gain')), findsNothing);
    expect(_textes(t).any((s) => s.contains('+0')), isFalse);
  });

  testWidgets('partie du jour : coffres ouverts, aucun appel', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      SalleCoffreScreen(
        onJouer: (_, _) async {
          appels++;
          return _partie();
        },
        partieDuJour: const SalleJeu(
          jeu: 'coffre',
          joue: true,
          gain: 1,
          resultat: {
            'cartes': ['le_monde', 'la_force', 'l_ermite'],
            'choix': 1,
            'message': 'Ta force tranquille te porte.',
          },
        ),
      ),
    );
    expect(appels, 0);
    expect(find.text('Ta force tranquille te porte.'), findsOneWidget);
    expect(find.textContaining('jeton'), findsNothing);
    expect(find.text('La Force'), findsWidgets);
    await t.tap(find.byKey(const Key('coffre-0')));
    await t.pumpAndSettle();
    expect(appels, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('coupure réseau : message doux puis Réessayer', (t) async {
    final appels = <Object?>[];
    await _ouvrir(
      t,
      SalleCoffreScreen(
        onJouer: (_, c) async {
          appels.add(c);
          if (appels.length == 1) throw Exception('réseau');
          return _partie(choix: 1);
        },
      ),
    );
    await t.tap(find.byKey(const Key('coffre-1')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('coffre-erreur')), findsOneWidget);
    expect(find.byKey(const Key('coffre-erreur-message')), findsOneWidget);
    expect(find.textContaining('Connexion perdue'), findsOneWidget);
    expect(find.byKey(const Key('salle-resultat-message')), findsNothing);
    await t.tap(find.byKey(const Key('coffre-erreur')));
    await t.pumpAndSettle();
    expect(appels, [1, 1]);
    expect(find.textContaining('Une porte s’ouvre'), findsOneWidget);
  });

  testWidgets('déjà joué : coffre du serveur, arrivée courte', (t) async {
    await _ouvrir(
      t,
      SalleCoffreScreen(
        onJouer: (_, _) async =>
            _partie(choix: 0, gain: 1, deja: true, message: 'Déjà ouvert.'),
      ),
    );
    await t.tap(find.byKey(const Key('coffre-2')));
    await t.pump();
    await t.pump();
    expect(find.text('Déjà ouvert.'), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.textContaining('jeton'), findsNothing);
    expect(
      t.getSemantics(find.byKey(const Key('coffre-0'))).label,
      contains('ton coffre'),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('429 : message neutre, pas « Connexion perdue »', (t) async {
    await _ouvrir(
      t,
      SalleCoffreScreen(
        onJouer: (_, _) async => throw ApiException(429, code: 'trop_vite'),
      ),
    );
    await t.tap(find.byKey(const Key('coffre-0')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('coffre-erreur')), findsOneWidget);
    expect(find.textContaining('Connexion perdue'), findsNothing);
    expect(find.textContaining('pour le moment'), findsOneWidget);
  });

  testWidgets('403 : l’écran se ferme', (t) async {
    await _ouvrir(
      t,
      SalleCoffreScreen(
        onJouer: (_, _) async =>
            throw ApiException(403, code: 'minor_declared'),
      ),
    );
    await t.tap(find.byKey(const Key('coffre-0')));
    await t.pumpAndSettle();
    expect(find.byType(SalleCoffreScreen), findsNothing);
    expect(find.byKey(const Key('ouvrir')), findsOneWidget);
  });

  testWidgets('mouvement réduit : résultat direct', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _ouvrir(t, SalleCoffreScreen(onJouer: (_, _) async => _partie()));
    await t.tap(find.byKey(const Key('coffre-1')));
    await t.pump();
    await t.pump();
    expect(find.textContaining('Une porte s’ouvre'), findsOneWidget);
  });

  testWidgets('aucun mot interdit, aucun débordement', (t) async {
    await _ouvrir(t, SalleCoffreScreen(onJouer: (_, _) async => _partie()));
    for (final s in _textes(t)) {
      expect(_interdits.hasMatch(s), isFalse, reason: s);
    }
    await t.tap(find.byKey(const Key('coffre-1')));
    await t.pumpAndSettle();
    for (final s in _textes(t)) {
      expect(_interdits.hasMatch(s), isFalse, reason: s);
    }
    expect(t.takeException(), isNull);
    final source = File('lib/screens/salle_coffre_screen.dart')
        .readAsStringSync();
    expect(_interdits.hasMatch(source), isFalse);
  });
}
