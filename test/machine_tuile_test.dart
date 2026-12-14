import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/screens/salle_tarot_screen.dart';
import 'package:auryel/widgets/home_daily_tiles.dart';
import 'package:auryel/widgets/home_machine_tile.dart';
import 'package:auryel/widgets/icones_gravees.dart';
import 'package:auryel/widgets/main_nav_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

SalleEtat _salle({
  bool disponible = true,
  int jetons = 10,
  Set<String> joues = const {},
}) => SalleEtat(
  disponible: disponible,
  jetons: jetons,
  jetonsDuJourPris: joues.isNotEmpty,
  serie: const SalleSerie(jours: 2),
  jeux: disponible
      ? [for (final j in kSalleJeux) SalleJeu(jeu: j, joue: joues.contains(j))]
      : const [],
);

final _libre = _salle();
// Une partie jouée, pas toutes : la Salle attend encore.
final _entame = _salle(jetons: 4, joues: {'machine'});
final _joue = _salle(jetons: 3, joues: kSalleJeux.toSet());
final _joue1 = _salle(jetons: 1, joues: kSalleJeux.toSet());
final _exclu = _salle(disponible: false, jetons: 0);

Widget _app(Future<SalleEtat> Function() charger) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(width: 110, child: HomeMachineTile(chargerEtat: charger)),
    ),
  ),
);

const _voisine = Key('voisine');

HomeDailyTile _vraieVoisine(Key k) => HomeDailyTile(
  key: k,
  icone: IconeAuryel.etoile,
  title: 'Ta carte du jour',
  snippet: 'x',
  onTap: () {},
);

/// Rangée d'accueil réelle : deux vraies tuiles voisines + la Machine, sur
/// une largeur d'iPhone.
Widget _rangeeReelle(Future<SalleEtat> Function() charger) => MaterialApp(
  home: Scaffold(
    body: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: HomeDailyTilesRow(
        tiles: [
          _vraieVoisine(const Key('voisine0')),
          _vraieVoisine(_voisine),
          HomeMachineTile(chargerEtat: charger),
        ],
      ),
    ),
  ),
);

/// La vraie rangée d'accueil : deux tuiles voisines + la Machine.
Widget _rangee(Future<SalleEtat> Function() charger) => MaterialApp(
  home: Scaffold(
    body: HomeDailyTilesRow(
      tiles: [
        const SizedBox(key: Key('voisine0'), height: 40),
        const SizedBox(key: _voisine, height: 40),
        HomeMachineTile(chargerEtat: charger),
      ],
    ),
  ),
);

/// Même rangée sans tuile Machine : la référence de disposition.
Widget _rangeeSans() => const MaterialApp(
  home: Scaffold(
    body: HomeDailyTilesRow(
      tiles: [
        SizedBox(key: Key('voisine0'), height: 40),
        SizedBox(key: _voisine, height: 40),
      ],
    ),
  ),
);

void main() {
  testWidgets('disponible sans tirage : tuile et point', (tester) async {
    await tester.pumpWidget(_app(() async => _libre));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine')), findsOneWidget);
    expect(find.byKey(const Key('accueil-machine-point')), findsOneWidget);
    expect(find.text('La Salle du Tarot'), findsOneWidget);
    expect(find.text('Machine des Arcanes'), findsNothing);
    expect(
      find.bySemanticsLabel('La Salle du Tarot. Tes jeux du jour t’attendent'),
      findsOneWidget,
    );
  });

  testWidgets('un jeu joué sur cinq : point toujours là, pas de « Reviens '
      'demain »', (tester) async {
    await tester.pumpWidget(_app(() async => _entame));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine-point')), findsOneWidget);
    expect(find.text('À demain'), findsNothing);
  });

  testWidgets('cinq jeux joués : pas de point, « À demain »', (tester) async {
    await tester.pumpWidget(_app(() async => _joue));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine')), findsOneWidget);
    expect(find.byKey(const Key('accueil-machine-point')), findsNothing);
    expect(find.text('À demain'), findsOneWidget);
  });

  testWidgets('tuile étroite : l’étiquette n’est pas coupée', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 76,
            child: HomeMachineTile(chargerEtat: () async => _joue),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final texte = tester.renderObject<RenderParagraph>(find.text('À demain'));
    expect(texte.didExceedMaxLines, isFalse);
  });

  testWidgets('un seul jeton : singulier', (tester) async {
    await tester.pumpWidget(_app(() async => _joue1));
    await tester.pumpAndSettle();
    expect(find.text('À demain'), findsOneWidget);
  });

  testWidgets('indisponible : aucune tuile', (tester) async {
    await tester.pumpWidget(_app(() async => _exclu));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine')), findsNothing);
  });

  testWidgets('chargement : aucune place prise', (tester) async {
    await tester.pumpWidget(
      _app(() => Future.delayed(const Duration(seconds: 5), () => _libre)),
    );
    await tester.pump();
    expect(find.byKey(const Key('accueil-machine')), findsNothing);
    expect(tester.getSize(find.byType(HomeMachineTile)).height, 0);
    await tester.pump(const Duration(seconds: 6));
    expect(find.byKey(const Key('accueil-machine')), findsOneWidget);
  });

  testWidgets('erreur : absente, aucune erreur affichée', (tester) async {
    await tester.pumpWidget(_app(() async => throw Exception('réseau')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine')), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('xception'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (nom, charger) in <(String, Future<SalleEtat> Function())>[
    ('indisponible', () async => _exclu),
    ('erreur', () async => throw Exception('réseau')),
    (
      'chargement',
      () => Future.delayed(const Duration(seconds: 5), () => _libre),
    ),
  ]) {
    testWidgets('rangée d’accueil, tuile absente ($nom) : même disposition', (
      tester,
    ) async {
      await tester.pumpWidget(_rangeeSans());
      final ref0 = tester.getRect(find.byKey(const Key('voisine0')));
      final ref1 = tester.getRect(find.byKey(_voisine));

      await tester.pumpWidget(_rangee(charger));
      await tester.pump(const Duration(milliseconds: 10));
      expect(find.byKey(const Key('accueil-machine')), findsNothing);
      expect(tester.getRect(find.byKey(const Key('voisine0'))), ref0);
      expect(tester.getRect(find.byKey(_voisine)), ref1);
      await tester.pump(const Duration(seconds: 6));
    });
  }

  testWidgets('rangée d’accueil : la tuile apparaît, les voisines cèdent', (
    tester,
  ) async {
    await tester.pumpWidget(_rangeeSans());
    final avant = tester.getSize(find.byKey(_voisine)).width;
    await tester.pumpWidget(_rangee(() async => _libre));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine')), findsOneWidget);
    expect(tester.getSize(find.byKey(_voisine)).width, lessThan(avant));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sans chargerEtat ni session : absente, sans erreur', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SizedBox(width: 110, child: HomeMachineTile())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('retour au premier plan : état relu', (tester) async {
    var appels = 0;
    await tester.pumpWidget(
      _app(() async {
        appels++;
        return _libre;
      }),
    );
    await tester.pumpAndSettle();
    expect(appels, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(appels, 2);
  });

  testWidgets('relecture en échec : dernier état conservé', (tester) async {
    var appels = 0;
    await tester.pumpWidget(
      _app(() async {
        appels++;
        if (appels > 1) throw Exception('coupure');
        return _libre;
      }),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine')), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(appels, 2);
    expect(find.byKey(const Key('accueil-machine')), findsOneWidget);
    expect(find.byKey(const Key('accueil-machine-point')), findsOneWidget);
  });

  testWidgets('la tuile ouvre la Salle du Tarot ; au retour, point disparu', (
    tester,
  ) async {
    var etat = _libre;
    await tester.pumpWidget(_app(() async => etat));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine-point')), findsOneWidget);

    await tester.tap(find.byKey(const Key('accueil-machine')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // La Salle est ouverte (la tuile n'est plus à l'écran visible).
    expect(find.byType(SalleTarotScreen), findsOneWidget);
    expect(find.text('Reviens demain'), findsNothing);
    // Les cinq jeux sont joués pendant que la Salle est ouverte, puis retour.
    etat = _joue;
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine')), findsOneWidget);
    expect(find.byKey(const Key('accueil-machine-point')), findsNothing);
    expect(find.text('À demain'), findsOneWidget);
  });

  testWidgets(
    'rangée d’accueil : même largeur et même hauteur que les voisines',
    (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_rangeeReelle(() async => _libre));
      await tester.pumpAndSettle();
      final v0 = tester.getRect(find.byKey(const Key('voisine0')));
      final v1 = tester.getRect(find.byKey(_voisine));
      final m = tester.getRect(find.byKey(const Key('accueil-machine')));
      expect(m.width, closeTo(v1.width, 0.01));
      expect(v0.width, closeTo(v1.width, 0.01));
      expect(m.height, v1.height);
      expect(m.top, v1.top);
      // Même gouttière entre chaque tuile.
      expect(m.left - v1.right, closeTo(v1.left - v0.right, 0.01));
    },
  );

  testWidgets('tuile : visuel de tarot, titre sans coupure, nom complet lu', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_rangeeReelle(() async => _libre));
    await tester.pumpAndSettle();
    final machine = find.byKey(const Key('accueil-machine'));
    expect(
      find.descendant(of: machine, matching: find.byType(Image)),
      findsWidgets,
    );
    final titre = find.descendant(
      of: machine,
      matching: find.text('La Salle du Tarot'),
    );
    expect(titre, findsOneWidget);
    // Deux lignes au plus, coupées entre les mots (La Salle du / Tarot).
    expect(tester.widget<Text>(titre).maxLines, 2);
    expect(tester.widget<Text>(titre).softWrap, isNot(false));
    expect(
      find.bySemanticsLabel('La Salle du Tarot. Tes jeux du jour t’attendent'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('retour sur l’onglet Accueil : état relu', (tester) async {
    var appels = 0;
    final onglet = ValueNotifier<int>(kTabHome);
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<int>(
          valueListenable: onglet,
          builder: (_, i, _) => MainNavScope(
            goToTab: (_) {},
            currentIndex: i,
            child: Scaffold(
              body: SizedBox(
                width: 110,
                child: HomeMachineTile(
                  chargerEtat: () async {
                    appels++;
                    return _libre;
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(appels, 1);
    onglet.value = kTabConsultation;
    await tester.pumpAndSettle();
    expect(appels, 1);
    onglet.value = kTabHome;
    await tester.pumpAndSettle();
    expect(appels, 2);
  });
}
