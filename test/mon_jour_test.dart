import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/data/daily_thought.dart';
import 'package:auryel/screens/mon_jour_screen.dart';
import 'package:auryel/screens/yes_no_screen.dart';
import 'package:auryel/widgets/main_nav_scope.dart';
import 'package:auryel/widgets/ton_compte.dart';

// Onglet central « Mon jour » (18/11/2026, Nathanyel).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final pensee = DailyThought(
    id: 1,
    publishDate: DateTime(2026, 11, 18),
    phrase: 'Ce qui doit venir à toi trouvera son chemin.',
    interpretation: 'Laisse un peu de place à l’inattendu aujourd’hui.',
    imageAsset: 'assets/pensees/1.webp',
  );

  Future<void> monter(WidgetTester t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MonJourScreen(
            skyLoader: () async => const SkyToday(
              sign: 'Lion',
              horoscope: 'Une journée pour oser dire ce que tu ressens.',
              moonFraction: 0.3,
            ),
            thoughtLoader: () async => pensee,
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('horoscope, mot du jour, discussions, sans solde', (t) async {
    await monter(t);
    expect(find.text('Mon jour'), findsOneWidget);
    expect(find.text('TON HOROSCOPE'), findsOneWidget);
    expect(find.byKey(const Key('mon-jour-horoscope')), findsOneWidget);
    expect(find.text('TON MOT DU JOUR'), findsOneWidget);
    expect(find.textContaining(pensee.phrase), findsOneWidget);
    expect(find.text(pensee.interpretation), findsOneWidget);
    expect(find.byKey(const Key('mon-jour-partager-mot')), findsOneWidget);
    // 02/12/2026 : le solde n'apparaît plus que sur l'Accueil.
    expect(find.text('CE QUE TU AS'), findsNothing);
    expect(find.byKey(const Key('mon-jour-reponses')), findsNothing);
    expect(find.text('TES DISCUSSIONS'), findsOneWidget);
    expect(find.byKey(const Key('mon-jour-compte')), findsOneWidget);
  });

  testWidgets('carte du jour tirée et la question Oui / Non posée', (t) async {
    final n = DateTime.now();
    final jour =
        '${n.year}-${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
    SharedPreferences.setMockInitialValues({
      'tirage_fait_carte_du_jour': jour,
      'yesno_jour': jour,
      'yesno_nombre': 1,
    });
    // 02/12/2026 : le solde est sur l'Accueil ; on teste le bloc seul.
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TonCompteCarte(prefixe: 'mon-jour', onglet: kTabMonJour),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Tirée'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('mon-jour-oui-non')),
        matching: find.text('0 sur 1'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('signe connu mais horoscope pas prêt : pas de demande de date '
      'de naissance', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MonJourScreen(
            skyLoader: () async => const SkyToday(sign: 'Lion'),
            thoughtLoader: () async => pensee,
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('pas encore prêt'), findsOneWidget);
    expect(find.textContaining('date de naissance'), findsNothing);
  });

  testWidgets('retour sur l’onglet : les Oui / Non sont relus', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    var onglet = kTabHome;
    late StateSetter changer;
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            changer = setState;
            return MainNavScope(
              goToTab: (_) {},
              currentIndex: onglet,
              child: const Scaffold(
                body: TonCompteCarte(prefixe: 'mon-jour', onglet: kTabMonJour),
              ),
            );
          },
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    Finder ouiNon(String n) => find.descendant(
      of: find.byKey(const Key('mon-jour-oui-non')),
      matching: find.text(n),
    );
    expect(ouiNon('1 sur 1'), findsOneWidget);
    // Une question posée ailleurs, puis retour sur Mon jour.
    await t.runAsync(() => YesNoQuota.ajouter());
    changer(() => onglet = kTabMonJour);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(ouiNon('0 sur 1'), findsOneWidget);
  });
}
