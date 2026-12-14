import 'dart:io';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/screens/machine_arcanes_screen.dart';
import 'package:auryel/screens/salle_tarot_screen.dart';
import 'package:auryel/widgets/salle_commun.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _ordre = ['machine', 'roue', 'gratter', 'coffre', 'pendule'];

SalleEtat _etat({
  bool disponible = true,
  int jetons = 4,
  bool pris = true,
  int jours = 3,
  Set<String> joues = const {'machine', 'roue'},
  List<MachineEchangeOffre> echanges = const [
    MachineEchangeOffre(choix: 'reponse', cout: 10),
  ],
}) => SalleEtat(
  disponible: disponible,
  jetons: jetons,
  jetonsDuJourPris: pris,
  serie: SalleSerie(jours: jours, objectif: 7, bonus: 5),
  jeux: disponible
      ? [
          for (final j in _ordre)
            SalleJeu(
              jeu: j,
              joue: joues.contains(j),
              gain: j == 'machine' ? 1 : 0,
              resultat: j == 'roue'
                  ? const {'signe': 'lion', 'message': 'Le Lion veille.'}
                  : null,
            ),
        ]
      : const [],
  echanges: disponible ? echanges : const [],
);

const _machineEtat = MachineEtat(disponible: true, jetons: 4);

Widget _ecranJeu(String jeu) => Builder(
  builder: (context) {
    final ctx = SalleContexte.maybeOf(context);
    return SalleJeuCadre(
      titre: 'Écran $jeu',
      child: Text(
        'contexte ${ctx?.jeu.jeu} ${ctx?.jeu.joue}',
        key: Key('ecran-$jeu'),
      ),
    );
  },
);

Widget _app({
  required Future<SalleEtat> Function() chargerEtat,
  Map<String, WidgetBuilder>? ecransJeux,
  void Function(String)? onSuite,
  MachineEtat machine = _machineEtat,
  GlobalKey<NavigatorState>? navigatorKey,
}) => MaterialApp(
  navigatorKey: navigatorKey,
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          key: const Key('ouvrir'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SalleTarotScreen(
                chargerEtat: chargerEtat,
                onJouer: (jeu, choix) async => SallePartie(
                  jeu: jeu,
                  resultat: const {},
                  gain: 0,
                  jetons: 4,
                  dejaJoue: false,
                  serie: const SalleSerie(jours: 3, objectif: 7, bonus: 5),
                  bonusSerie: 0,
                ),
                chargerMachine: () async => machine,
                onTirerMachine: () async => throw StateError('non utilisé'),
                onEchanger: (choix, ref) async => MachineEchangeResultat(
                  choix: choix,
                  jetons: 0,
                  dejaFait: false,
                ),
                onSuite: onSuite,
                ecransJeux: ecransJeux,
              ),
            ),
          ),
          child: const Text('ouvrir'),
        ),
      ),
    ),
  ),
);

Future<void> _ouvrir(
  WidgetTester t, {
  required Future<SalleEtat> Function() chargerEtat,
  Map<String, WidgetBuilder>? ecransJeux,
  void Function(String)? onSuite,
  MachineEtat machine = _machineEtat,
  GlobalKey<NavigatorState>? navigatorKey,
}) async {
  // 360 × 780 points.
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    _app(
      chargerEtat: chargerEtat,
      ecransJeux: ecransJeux,
      onSuite: onSuite,
      machine: machine,
      navigatorKey: navigatorKey,
    ),
  );
  await t.tap(find.byKey(const Key('ouvrir')));
  await t.pumpAndSettle();
}

Finder _dans(String cle, Finder f) =>
    find.descendant(of: find.byKey(Key(cle)), matching: f);

final _interdits = RegExp(
  r'machine à sous|casino|jackpot|\bmises?\b|\bparis?\b|777|pièce|loterie|'
  r'tombola|\bloto\b|gros lot',
  caseSensitive: false,
);

void _aucunMotInterdit(WidgetTester t) {
  for (final w in t.widgetList<Text>(find.byType(Text))) {
    final s = w.data ?? w.textSpan?.toPlainText() ?? '';
    expect(_interdits.hasMatch(s), isFalse, reason: 'texte interdit : $s');
  }
  for (final w in t.widgetList<RichText>(find.byType(RichText))) {
    final s = w.text.toPlainText();
    expect(_interdits.hasMatch(s), isFalse, reason: 'texte interdit : $s');
  }
}

final _tousLesEcrans = <String, WidgetBuilder>{
  for (final j in ['roue', 'gratter', 'coffre', 'pendule'])
    j: (_) => _ecranJeu(j),
};

void main() {
  testWidgets('la salle : titre, solde, série, info et cinq cartes', (t) async {
    await _ouvrir(
      t,
      chargerEtat: () async => _etat(),
      ecransJeux: _tousLesEcrans,
    );
    expect(find.text('La Salle du Tarot'), findsOneWidget);
    expect(
      t.widget<Text>(find.byKey(const Key('salle-solde'))).data,
      '4 jetons',
    );
    expect(find.byKey(const Key('salle-echanger')), findsOneWidget);
    expect(
      t.widget<Text>(find.byKey(const Key('salle-serie'))).data,
      'Jour 3 sur 7 — 5 jetons au 7e jour',
    );
    expect(
      t.widget<Text>(find.byKey(const Key('salle-info-jetons'))).data,
      'Tes jetons du jour sont gagnés',
    );
    for (final j in _ordre) {
      expect(find.byKey(Key('salle-jeu-$j')), findsOneWidget, reason: j);
    }
    for (final (j, nom) in const [
      ('machine', 'La Machine des Arcanes'),
      ('roue', 'La Roue du Zodiaque'),
      ('gratter', 'Les Cartes à gratter'),
      ('coffre', 'Le Coffre aux Arcanes'),
      ('pendule', 'Le Pendule'),
    ]) {
      expect(_dans('salle-jeu-$j', find.text(nom)), findsOneWidget);
    }
    expect(
      _dans('salle-jeu-machine', find.text('Reviens demain')),
      findsOneWidget,
    );
    expect(
      _dans('salle-jeu-roue', find.text('Reviens demain')),
      findsOneWidget,
    );
    for (final j in ['gratter', 'coffre', 'pendule']) {
      expect(_dans('salle-jeu-$j', find.text('À jouer')), findsOneWidget);
    }
    // Un dessin propre à chaque carte.
    for (final j in _ordre) {
      expect(
        _dans('salle-jeu-$j', find.byKey(Key('salle-dessin-$j'))),
        findsOneWidget,
      );
    }
    // Trois cartes à gratter : texte au pluriel ; pendule : un domaine.
    expect(
      _dans(
        'salle-jeu-gratter',
        find.text('Gratte les cartes, les arcanes cachés se dévoilent.'),
      ),
      findsOneWidget,
    );
    expect(
      _dans(
        'salle-jeu-pendule',
        find.text('Choisis un domaine, le pendule te guide.'),
      ),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('jetons du jour pas encore pris : invitation', (t) async {
    await _ouvrir(t, chargerEtat: () async => _etat(pris: false, joues: {}));
    expect(
      t.widget<Text>(find.byKey(const Key('salle-info-jetons'))).data,
      'Le premier jeu du jour t’offre des jetons',
    );
  });

  testWidgets('sans écran de jeu branché : « Bientôt »', (t) async {
    await _ouvrir(t, chargerEtat: () async => _etat());
    for (final j in ['roue', 'gratter', 'coffre', 'pendule']) {
      expect(_dans('salle-jeu-$j', find.text('Bientôt')), findsOneWidget);
    }
    // La machine a toujours son écran.
    expect(_dans('salle-jeu-machine', find.text('Bientôt')), findsNothing);
    await t.ensureVisible(find.byKey(const Key('salle-jeu-gratter')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('salle-jeu-gratter')));
    await t.pumpAndSettle();
    expect(find.byType(SalleTarotScreen), findsOneWidget);
  });

  testWidgets('un jeu branché s’ouvre ; au retour, l’état est relu', (t) async {
    var lectures = 0;
    await _ouvrir(
      t,
      chargerEtat: () async {
        lectures++;
        return _etat();
      },
      ecransJeux: _tousLesEcrans,
    );
    expect(lectures, 1);
    await t.ensureVisible(find.byKey(const Key('salle-jeu-coffre')));
    await t.tap(find.byKey(const Key('salle-jeu-coffre')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ecran-coffre')), findsOneWidget);
    expect(find.text('contexte coffre false'), findsOneWidget);
    // Le cadre commun a un bouton retour.
    await t.tap(find.byTooltip('Retour'));
    await t.pumpAndSettle();
    expect(find.byType(SalleTarotScreen), findsOneWidget);
    expect(lectures, 2);
  });

  testWidgets('un jeu déjà joué reste ouvrable', (t) async {
    await _ouvrir(
      t,
      chargerEtat: () async => _etat(),
      ecransJeux: _tousLesEcrans,
    );
    await t.ensureVisible(find.byKey(const Key('salle-jeu-roue')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('salle-jeu-roue')));
    await t.pumpAndSettle();
    expect(find.text('contexte roue true'), findsOneWidget);
  });

  testWidgets('la carte machine ouvre la Machine des Arcanes', (t) async {
    var lectures = 0;
    await _ouvrir(
      t,
      chargerEtat: () async {
        lectures++;
        return _etat();
      },
    );
    await t.tap(find.byKey(const Key('salle-jeu-machine')));
    // La machine anime ses ampoules en continu : pas de pumpAndSettle.
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(MachineArcanesScreen), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    expect(find.byType(SalleTarotScreen), findsOneWidget);
    expect(lectures, 2);
  });

  testWidgets('Échanger ouvre la feuille d’échange', (t) async {
    await _ouvrir(t, chargerEtat: () async => _etat());
    await t.tap(find.byKey(const Key('salle-echanger')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('echange-feuille')), findsOneWidget);
    expect(find.byKey(const Key('echange-reponse')), findsOneWidget);
  });

  testWidgets('sans offre : pas de bouton Échanger', (t) async {
    await _ouvrir(t, chargerEtat: () async => _etat(echanges: const []));
    expect(find.byKey(const Key('salle-echanger')), findsNothing);
  });

  testWidgets('indisponible : l’écran se ferme', (t) async {
    await _ouvrir(t, chargerEtat: () async => _etat(disponible: false));
    expect(find.byType(SalleTarotScreen), findsNothing);
    expect(find.byKey(const Key('ouvrir')), findsOneWidget);
  });

  testWidgets('403 au chargement : l’écran se ferme', (t) async {
    await _ouvrir(
      t,
      chargerEtat: () async =>
          throw ApiForbiddenException(const {}, code: 'distress'),
    );
    expect(find.byType(SalleTarotScreen), findsNothing);
  });

  testWidgets('erreur : message et « Réessayer » relance', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      chargerEtat: () async {
        appels++;
        if (appels == 1) throw const SocketException('coupé');
        return _etat();
      },
    );
    expect(find.byKey(const Key('salle-erreur')), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.byKey(const Key('salle-jeu-machine')), findsNothing);
    await t.tap(find.text('Réessayer'));
    await t.pumpAndSettle();
    expect(appels, 2);
    expect(find.byKey(const Key('salle-erreur')), findsNothing);
    expect(find.byKey(const Key('salle-jeu-machine')), findsOneWidget);
  });

  testWidgets('série vide : texte d’encouragement', (t) async {
    await _ouvrir(t, chargerEtat: () async => _etat(jours: 0, joues: {}));
    final s = t.widget<Text>(find.byKey(const Key('salle-serie'))).data!;
    expect(s, contains('5 jetons au 7e jour'));
    expect(s, isNot(contains('Jour 0')));
  });

  testWidgets('aucun mot interdit, à l’écran et dans les sources', (t) async {
    await _ouvrir(
      t,
      chargerEtat: () async => _etat(),
      ecransJeux: _tousLesEcrans,
    );
    _aucunMotInterdit(t);
    for (final f in [
      'lib/screens/salle_tarot_screen.dart',
      'lib/widgets/salle_commun.dart',
    ]) {
      final source = File(f).readAsStringSync();
      expect(_interdits.hasMatch(source), isFalse, reason: f);
    }
  });

  testWidgets('aucun débordement en 360 × 780, tout défilé', (t) async {
    await _ouvrir(
      t,
      chargerEtat: () async => _etat(jours: 6, pris: false, joues: {}),
      ecransJeux: _tousLesEcrans,
    );
    await t.ensureVisible(find.byKey(const Key('salle-jeu-pendule')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('animations réduites : tout est posé d’emblée', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _ouvrir(t, chargerEtat: () async => _etat());
    expect(find.byKey(const Key('salle-jeu-machine')), findsOneWidget);
    expect(t.hasRunningAnimations, isFalse);
  });

  group('SalleResultat', () {
    Widget hote(Widget w) => MaterialApp(home: Scaffold(body: w));

    testWidgets('gain et série affichés', (t) async {
      await t.pumpWidget(
        hote(
          const SalleResultat(
            titre: 'Le Lion',
            message: 'Le Lion veille sur toi.',
            gain: 2,
            bonusSerie: 5,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Le Lion'), findsOneWidget);
      expect(
        _dans('salle-resultat-message', find.text('Le Lion veille sur toi.')),
        findsOneWidget,
      );
      expect(
        t.widget<Text>(find.byKey(const Key('salle-resultat-gain'))).data,
        '+2 jetons',
      );
      expect(
        t.widget<Text>(find.byKey(const Key('salle-resultat-serie'))).data,
        'Série de 7 jours : +5 jetons',
      );
    });

    testWidgets('gain 0 : aucun « +0 », pas de ligne de série', (t) async {
      await t.pumpWidget(
        hote(const SalleResultat(message: 'Avance.', gain: 0, bonusSerie: 0)),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const Key('salle-resultat-gain')), findsNothing);
      expect(find.byKey(const Key('salle-resultat-serie')), findsNothing);
      expect(find.textContaining('+0'), findsNothing);
    });

    testWidgets('un seul jeton : singulier', (t) async {
      await t.pumpWidget(
        hote(const SalleResultat(message: 'Avance.', gain: 1, bonusSerie: 0)),
      );
      await t.pumpAndSettle();
      expect(
        t.widget<Text>(find.byKey(const Key('salle-resultat-gain'))).data,
        '+1 jeton',
      );
    });
  });

  group('suite d’un échange : la Salle se ferme avant l’onglet', () {
    testWidgets('depuis la feuille d’échange de la Salle', (t) async {
      final nav = GlobalKey<NavigatorState>();
      final suites = <String>[];
      final pilePleine = <bool>[];
      await _ouvrir(
        t,
        chargerEtat: () async => _etat(jetons: 12),
        navigatorKey: nav,
        onSuite: (c) {
          suites.add(c);
          pilePleine.add(nav.currentState!.canPop());
        },
      );
      await t.tap(find.byKey(const Key('salle-echanger')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('echange-reponse')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('echange-confirmer')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('echange-suite-reponse')));
      await t.pumpAndSettle();
      expect(suites, ['reponse']);
      // Au moment de changer d'onglet, il ne reste que l'écran d'origine.
      expect(pilePleine, [false]);
      expect(find.byType(SalleTarotScreen), findsNothing);
      expect(find.byKey(const Key('echange-feuille')), findsNothing);
      expect(find.byKey(const Key('ouvrir')), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('depuis la machine ouverte dans la Salle', (t) async {
      final nav = GlobalKey<NavigatorState>();
      final suites = <String>[];
      final pilePleine = <bool>[];
      await _ouvrir(
        t,
        chargerEtat: () async => _etat(jetons: 12),
        machine: const MachineEtat(
          disponible: true,
          jetons: 12,
          echanges: [MachineEchangeOffre(choix: 'reponse', cout: 10)],
        ),
        navigatorKey: nav,
        onSuite: (c) {
          suites.add(c);
          pilePleine.add(nav.currentState!.canPop());
        },
      );
      await t.tap(find.byKey(const Key('salle-jeu-machine')));
      await t.pumpAndSettle();
      expect(find.byType(MachineArcanesScreen), findsOneWidget);
      await t.tap(find.byKey(const Key('machine-echanger')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('echange-reponse')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('echange-confirmer')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('echange-suite-reponse')));
      await t.pumpAndSettle();
      expect(suites, ['reponse']);
      expect(pilePleine, [false]);
      expect(find.byType(MachineArcanesScreen), findsNothing);
      expect(find.byType(SalleTarotScreen), findsNothing);
      expect(find.byKey(const Key('ouvrir')), findsOneWidget);
      // L'écran d'origine reste : rien n'a été fermé en trop.
      expect(nav.currentState!.canPop(), isFalse);
      expect(t.takeException(), isNull);
    });
  });
}
