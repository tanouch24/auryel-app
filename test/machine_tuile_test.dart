import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/widgets/home_machine_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _tirage = MachineTirage(
  cartes: ['le_fou', 'la_lune', 'le_fou'],
  figure: 'paire',
  gain: 3,
  message: 'Une porte s’ouvre.',
);

const _libre = MachineEtat(disponible: true, jetons: 10);
const _joue = MachineEtat(disponible: true, jetons: 3, tirageDuJour: _tirage);
const _joue1 = MachineEtat(disponible: true, jetons: 1, tirageDuJour: _tirage);
const _exclu = MachineEtat(disponible: false, jetons: 0);

Widget _app(Future<MachineEtat> Function() charger) => MaterialApp(
  home: Scaffold(body: Center(child: HomeMachineTile(chargerEtat: charger))),
);

void main() {
  testWidgets('disponible sans tirage : tuile et point', (tester) async {
    await tester.pumpWidget(_app(() async => _libre));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine')), findsOneWidget);
    expect(find.byKey(const Key('accueil-machine-point')), findsOneWidget);
    expect(find.text('La Machine des Arcanes'), findsOneWidget);
    expect(find.text('Ton tirage du jour t’attend'), findsOneWidget);
  });

  testWidgets('tirage fait : pas de point, solde avec accord', (tester) async {
    await tester.pumpWidget(_app(() async => _joue));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine')), findsOneWidget);
    expect(find.byKey(const Key('accueil-machine-point')), findsNothing);
    expect(find.text('Reviens demain — 3 jetons'), findsOneWidget);
  });

  testWidgets('un seul jeton : singulier', (tester) async {
    await tester.pumpWidget(_app(() async => _joue1));
    await tester.pumpAndSettle();
    expect(find.text('Reviens demain — 1 jeton'), findsOneWidget);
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
    expect(tester.getSize(find.byType(HomeMachineTile)), Size.zero);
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

  testWidgets('sans chargerEtat ni session : absente, sans erreur', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HomeMachineTile())),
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

  testWidgets('retour de l’écran après un tirage : point disparu', (
    tester,
  ) async {
    var etat = _libre;
    await tester.pumpWidget(_app(() async => etat));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine-point')), findsOneWidget);

    await tester.tap(find.byKey(const Key('accueil-machine')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // L'écran est ouvert (la tuile n'est plus à l'écran visible).
    expect(find.text('Reviens demain — 3 jetons'), findsNothing);
    // Le tirage a lieu pendant que l'écran est ouvert, puis retour.
    etat = _joue;
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accueil-machine')), findsOneWidget);
    expect(find.byKey(const Key('accueil-machine-point')), findsNothing);
    expect(find.text('Reviens demain — 3 jetons'), findsOneWidget);
  });
}
