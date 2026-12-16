import 'dart:io';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/data/tirages_du_jour.dart';
import 'package:auryel/screens/carte_du_jour_screen.dart';
import 'package:auryel/screens/machine_arcanes_screen.dart';
import 'package:auryel/screens/salle_assise_screen.dart';
import 'package:auryel/screens/salle_coffre_screen.dart';
import 'package:auryel/screens/salle_gratter_screen.dart';
import 'package:auryel/screens/salle_pendule_screen.dart';
import 'package:auryel/screens/salle_roue_screen.dart';
import 'package:auryel/screens/salle_tarot_screen.dart';
import 'package:auryel/widgets/salle_commun.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Les jeux connus du serveur.
const _ordre = ['machine', 'roue', 'gratter', 'coffre', 'pendule'];

/// Les six tables du salon : la carte du jour s'ajoute, dans l'appli.
const _tables = ['carte', 'roue', 'coffre', 'gratter', 'pendule', 'machine'];

const _phrases = {
  'carte': ('Tu es à la table de la carte', 'Une carte pour ta journée.'),
  'roue': (
    'Tu es à la table de la roue',
    'Le signe qui veille sur toi aujourd’hui.',
  ),
  'coffre': (
    'Tu es à la table du coffre',
    'Trois coffres, un seul choix, une carte pour toi.',
  ),
  'gratter': (
    'Tu es à la table des cartes à gratter',
    'Trois mots t’attendent sous l’or.',
  ),
  'pendule': (
    'Tu es à la table du pendule',
    'Choisis ce qui t’occupe, le pendule te guide.',
  ),
  'machine': (
    'Tu es à la table de la machine',
    'Trois arcanes s’alignent et t’apportent un message.',
  ),
};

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
  void Function(String)? onParler,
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
                onParler: onParler,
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
  void Function(String)? onParler,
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
      onParler: onParler,
    ),
  );
  await t.tap(find.byKey(const Key('ouvrir')));
  await t.pumpAndSettle();
}

Finder _dans(String cle, Finder f) =>
    find.descendant(of: find.byKey(Key(cle)), matching: f);

/// Toucher une table : on s'assoit.
Future<void> _asseoir(WidgetTester t, String id) async {
  final table = find.byKey(Key('salle-jeu-$id'));
  await t.ensureVisible(table);
  await t.pumpAndSettle();
  await t.tap(table);
  await t.pumpAndSettle();
}

/// S'asseoir puis « Jouer ». La machine et la carte animent en continu ou
/// lisent le téléphone : quelques images suffisent.
Future<void> _jouer(WidgetTester t, String id) async {
  await _asseoir(t, id);
  await t.tap(find.byKey(const Key('salle-jouer')));
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  await t.pump(const Duration(milliseconds: 500));
}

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
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('le salon : titre, solde, série, info et six tables', (t) async {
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
    for (final (j, nom, etat) in const [
      ('carte', 'Une carte', 'À jouer'),
      ('roue', 'La roue', 'Jouée'),
      ('coffre', 'Le coffre', 'À jouer'),
      ('gratter', 'À gratter', 'À jouer'),
      ('pendule', 'Le pendule', 'À jouer'),
      ('machine', 'La machine', 'Jouée'),
    ]) {
      expect(_dans('salle-jeu-$j', find.text(nom)), findsOneWidget, reason: j);
      expect(_dans('salle-jeu-$j', find.text(etat)), findsOneWidget, reason: j);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('le solde n’est jamais coupé, même à trois chiffres', (t) async {
    for (final jetons in [4, 120]) {
      await _ouvrir(t, chargerEtat: () async => _etat(jetons: jetons));
      final solde = t.renderObject<RenderParagraph>(
        find.byKey(const Key('salle-solde')),
      );
      expect(solde.didExceedMaxLines, isFalse, reason: '$jetons jetons');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('la carte du jour déjà tirée : table « Jouée »', (t) async {
    await TiragesDuJour.marquer(TiragesDuJour.carteDuJour);
    await _ouvrir(t, chargerEtat: () async => _etat(joues: {}));
    expect(_dans('salle-jeu-carte', find.text('Jouée')), findsOneWidget);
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
    // La carte et la machine ont toujours leur écran.
    for (final j in ['carte', 'machine']) {
      expect(_dans('salle-jeu-$j', find.text('Bientôt')), findsNothing);
    }
    await _asseoir(t, 'gratter');
    expect(find.byType(SalleAssiseScreen), findsNothing);
    expect(find.byType(SalleTarotScreen), findsOneWidget);
  });

  testWidgets('chaque table : on s’assoit, avec deux retours', (t) async {
    var lectures = 0;
    await _ouvrir(
      t,
      chargerEtat: () async {
        lectures++;
        return _etat();
      },
      ecransJeux: _tousLesEcrans,
    );
    for (final j in _tables) {
      for (final retour in [
        find.byKey(const Key('salle-assise-retour')),
        find.byTooltip('Retour'),
      ]) {
        await _asseoir(t, j);
        expect(find.byKey(const Key('salle-assise')), findsOneWidget);
        final (titre, phrase) = _phrases[j]!;
        expect(find.text(titre), findsOneWidget, reason: j);
        expect(find.text(phrase), findsOneWidget, reason: j);
        expect(find.byKey(const Key('salle-jouer')), findsOneWidget);
        _aucunMotInterdit(t);
        expect(t.takeException(), isNull, reason: j);
        await t.tap(retour.last);
        await t.pumpAndSettle();
        expect(find.byType(SalleAssiseScreen), findsNothing);
        expect(find.byType(SalleTarotScreen), findsOneWidget);
      }
    }
    expect(lectures, 1 + _tables.length * 2);
  });

  testWidgets('« Jouer » ouvre le jeu ; le retour ramène au salon', (t) async {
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
    await _jouer(t, 'coffre');
    expect(find.byKey(const Key('ecran-coffre')), findsOneWidget);
    expect(find.text('contexte coffre false'), findsOneWidget);
    // La table n'est plus dessous : on relit seulement à la fin.
    expect(find.byType(SalleAssiseScreen), findsNothing);
    expect(lectures, 1);
    await t.tap(find.byTooltip('Retour'));
    await t.pumpAndSettle();
    expect(find.byType(SalleTarotScreen), findsOneWidget);
    expect(find.byType(SalleAssiseScreen), findsNothing);
    expect(lectures, 2);
  });

  testWidgets('un jeu déjà joué reste ouvrable', (t) async {
    await _ouvrir(
      t,
      chargerEtat: () async => _etat(),
      ecransJeux: _tousLesEcrans,
    );
    await _jouer(t, 'roue');
    expect(find.text('contexte roue true'), findsOneWidget);
  });

  testWidgets('la table machine ouvre la Machine des Arcanes', (t) async {
    var lectures = 0;
    await _ouvrir(
      t,
      chargerEtat: () async {
        lectures++;
        return _etat();
      },
    );
    await _jouer(t, 'machine');
    expect(find.byType(MachineArcanesScreen), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    expect(find.byType(SalleTarotScreen), findsOneWidget);
    expect(lectures, 2);
  });

  testWidgets('la table « Une carte » : la carte du jour puis les deux '
      'boutons', (t) async {
    final dits = <String>[];
    await _ouvrir(t, chargerEtat: () async => _etat(), onParler: dits.add);
    await _jouer(t, 'carte');
    await t.pumpAndSettle();
    expect(find.byType(CarteDuJourScreen), findsOneWidget);
    await t.tap(find.byKey(const Key('carte-du-jour-reveler')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('carte-du-jour-fermer')), findsNothing);
    await t.tap(find.byKey(const Key('salle-parler')));
    await t.pumpAndSettle();
    expect(dits.single, contains('Ma carte du jour'));
    expect(dits.single, contains('Tu en penses quoi ?'));
    await t.tap(find.byKey(const Key('salle-retour-salon')));
    await t.pumpAndSettle();
    expect(find.byType(SalleTarotScreen), findsOneWidget);
    expect(_dans('salle-jeu-carte', find.text('Jouée')), findsOneWidget);
  });

  testWidgets('la machine du jour tirée : les deux boutons', (t) async {
    final dits = <String>[];
    await _ouvrir(
      t,
      chargerEtat: () async => _etat(),
      machine: const MachineEtat(
        disponible: true,
        jetons: 4,
        tirageDuJour: MachineTirage(
          cartes: ['le_monde', 'la_force', 'l_ermite'],
          figure: 'rien',
          gain: 0,
          message: 'Avance sans crainte.',
        ),
      ),
      onParler: dits.add,
    );
    await _jouer(t, 'machine');
    await t.ensureVisible(find.byKey(const Key('salle-parler')));
    await t.pump();
    await t.tap(find.byKey(const Key('salle-parler')));
    await t.pump();
    expect(dits.single, contains('Avance sans crainte.'));
    expect(dits.single, contains('Tu en penses quoi ?'));
    expect(find.text('À demain'), findsNothing);
    await t.ensureVisible(find.byKey(const Key('salle-retour-salon')));
    await t.pump();
    await t.tap(find.byKey(const Key('salle-retour-salon')));
    await t.pumpAndSettle();
    expect(find.byType(SalleTarotScreen), findsOneWidget);
  });

  group('après un jeu : retour au salon et guide', () {
    Future<SallePartie> jamais(String jeu, Object? choix) async =>
        throw StateError('non utilisé');

    final cas = <(String, Widget, String)>[
      (
        'roue',
        SalleRoueScreen(
          onJouer: jamais,
          partieDuJour: const SalleJeu(
            jeu: 'roue',
            joue: true,
            resultat: {
              'signe': 'poissons',
              'message': 'Les Poissons te portent.',
            },
          ),
        ),
        'Les Poissons te portent.',
      ),
      (
        'gratter',
        SalleGratterScreen(
          onJouer: jamais,
          partieDuJour: const SalleJeu(
            jeu: 'gratter',
            joue: true,
            resultat: {
              'cartes': ['le_monde', 'la_force', 'l_ermite'],
              'mots': ['Accomplissement', 'Courage', 'Sagesse'],
              'message': 'Tu as tout ce qu’il faut en toi.',
            },
          ),
        ),
        'Tu as tout ce qu’il faut en toi.',
      ),
      (
        'coffre',
        SalleCoffreScreen(
          onJouer: jamais,
          partieDuJour: const SalleJeu(
            jeu: 'coffre',
            joue: true,
            resultat: {
              'cartes': ['le_monde', 'la_force', 'l_ermite'],
              'choix': 1,
              'message': 'Ta force tranquille te porte.',
            },
          ),
        ),
        'Ta force tranquille te porte.',
      ),
      (
        'pendule',
        SallePenduleScreen(
          onJouer: jamais,
          partieDuJour: const SalleJeu(
            jeu: 'pendule',
            joue: true,
            resultat: {
              'domaine': 'travail',
              'energie': 'patience',
              'titre': 'La patience',
              'message': 'Ce que tu construis prend racine.',
            },
          ),
        ),
        'Ce que tu construis prend racine.',
      ),
    ];

    for (final (id, ecran, message) in cas) {
      testWidgets(id, (t) async {
        t.view.physicalSize = const Size(1080, 2340);
        t.view.devicePixelRatio = 3;
        addTearDown(t.view.reset);
        final dits = <String>[];
        await t.pumpWidget(
          MaterialApp(
            home: SalleContexte(
              jeu: SalleJeu(jeu: id, joue: true),
              jetons: 4,
              onJouer: jamais,
              onParler: dits.add,
              child: ecran,
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.byKey(const Key('salle-retour-salon')), findsOneWidget);
        await t.tap(find.byKey(const Key('salle-parler')));
        await t.pump();
        expect(dits.single, contains(message));
        expect(dits.single, contains('Tu en penses quoi ?'));
        _aucunMotInterdit(t);
        expect(t.takeException(), isNull);
      });
    }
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
      'lib/screens/salle_assise_screen.dart',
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
      await _asseoir(t, 'machine');
      await t.tap(find.byKey(const Key('salle-jouer')));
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
