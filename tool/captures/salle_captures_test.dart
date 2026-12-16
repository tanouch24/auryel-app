// Captures du salon « La Salle du Tarot » : salon, table, résultats.
// Lancer :
//   flutter test --update-goldens tool/captures/salle_captures_test.dart
// Images écrites dans docs/design/salle/ (Android 360 × 800, iPhone 390 × 844).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/screens/salle_roue_screen.dart';
import 'package:auryel/screens/salle_tarot_screen.dart';
import 'package:auryel/widgets/salle_commun.dart';
import 'package:auryel/theme/auryel_theme.dart';

Future<void> _loadFonts() async {
  Future<void> fam(String name, List<String> files) async {
    final l = FontLoader(name);
    for (final f in files) {
      l.addFont(rootBundle.load(f));
    }
    await l.load();
  }

  await fam('Inter', [
    'fonts/Inter/Inter-Regular.ttf',
    'fonts/Inter/Inter-Medium.ttf',
    'fonts/Inter/Inter-SemiBold.ttf',
    'fonts/Inter/Inter-Bold.ttf',
  ]);
  await fam('CormorantGaramond', [
    'fonts/CormorantGaramond/CormorantGaramond-Variable.ttf',
    'fonts/CormorantGaramond/CormorantGaramond-Italic-Variable.ttf',
  ]);
  await fam('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await t.pump(const Duration(milliseconds: 250));
  }
  final ctx = t.element(find.byType(MaterialApp));
  final providers = <ImageProvider>{
    for (final w in t.widgetList<Image>(find.byType(Image))) w.image,
  };
  await t.runAsync(() async {
    for (final p in providers) {
      await precacheImage(p, ctx);
    }
  });
  await t.pump(const Duration(milliseconds: 500));
}

const _serie = SalleSerie(jours: 3, objectif: 7, bonus: 5);

SalleEtat _etat() => const SalleEtat(
  disponible: true,
  jetons: 4,
  jetonsDuJourPris: true,
  serie: _serie,
  jeux: [
    SalleJeu(jeu: 'machine', joue: true, gain: 1),
    SalleJeu(
      jeu: 'roue',
      joue: true,
      resultat: {
        'signe': 'lion',
        'message': 'Le Lion veille sur toi : ose demander ce que tu attends.',
      },
    ),
    SalleJeu(jeu: 'gratter', joue: false),
    SalleJeu(jeu: 'coffre', joue: false),
    SalleJeu(jeu: 'pendule', joue: false),
  ],
  echanges: [MachineEchangeOffre(choix: 'reponse', cout: 10)],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (nom, largeur, hauteur, haut, bas) in const [
    ('android', 360.0, 800.0, 24.0, 24.0),
    ('iphone', 390.0, 844.0, 47.0, 34.0),
  ]) {
    testWidgets('captures du salon $nom', (t) async {
      // Le son des jeux n’existe pas pendant les captures.
      final signaler = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.exception is! MissingPluginException) signaler?.call(d);
      };
      await t.runAsync(_loadFonts);
      t.view.physicalSize = Size(largeur * 3, hauteur * 3);
      t.view.devicePixelRatio = 3;
      t.view.padding = FakeViewPadding(top: haut * 3, bottom: bas * 3);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        RepaintBoundary(
          key: const Key('capture-root'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              scaffoldBackgroundColor: AuryelColors.backgroundDeep,
            ),
            home: SalleTarotScreen(
              chargerEtat: () async => _etat(),
              onJouer: (jeu, choix) async => throw StateError('non utilisé'),
              chargerMachine: () async => const MachineEtat(
                disponible: true,
                jetons: 4,
                tirageDuJour: MachineTirage(
                  cartes: ['le_monde', 'la_force', 'l_ermite'],
                  figure: 'rien',
                  gain: 0,
                  message: 'Avance sans crainte, la route s’éclaire.',
                ),
              ),
              onTirerMachine: () async => throw StateError('non utilisé'),
              onEchanger: (choix, ref) async => throw StateError('non utilisé'),
              onParler: (_) {},
              ecransJeux: {
                'roue': (ctx) {
                  final c = SalleContexte.maybeOf(ctx)!;
                  return SalleRoueScreen(
                    onJouer: c.onJouer,
                    partieDuJour: c.jeu,
                  );
                },
                for (final j in ['gratter', 'coffre', 'pendule'])
                  j: (_) => const SizedBox(),
              },
            ),
          ),
        ),
      );

      Future<void> photo(String vue) => expectLater(
        find.byKey(const Key('capture-root')),
        matchesGoldenFile('../../docs/design/salle/${nom}_$vue.png'),
      );

      Future<void> toucher(String cle) async {
        await t.ensureVisible(find.byKey(Key(cle)));
        await t.pump();
        await t.tap(find.byKey(Key(cle)));
        await _settle(t);
      }

      await _settle(t);
      await photo('1_salon');

      await toucher('salle-jeu-roue');
      await photo('2_assis');

      await toucher('salle-jouer');
      await photo('3_roue_resultat');

      await toucher('salle-retour-salon');
      await toucher('salle-jeu-machine');
      await toucher('salle-jouer');
      await photo('4_machine_resultat');

      await toucher('salle-retour-salon');
      await toucher('salle-jeu-carte');
      await toucher('salle-jouer');
      await toucher('carte-du-jour-reveler');
      await photo('5_carte');
      FlutterError.onError = signaler;
    });
  }
}
