// Avant / après des icônes de l'accueil et de la barre d'onglets (18/11/2026).
// Lancer : flutter test --update-goldens --dart-define=NOM=apres \
//   tool/captures/accueil_icones_captures_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/theme/auryel_theme.dart';
import 'package:auryel/widgets/home_daily_tiles.dart';
import 'package:auryel/widgets/main_nav_shell.dart';
import 'package:auryel/widgets/premium_decor.dart';

const _nom = String.fromEnvironment('NOM', defaultValue: 'apres');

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
  const ph = 'packages/phosphor_icons/lib/fonts/';
  await fam('packages/phosphor_icons/PhosphorRegular', ['${ph}Phosphor.ttf']);
  await fam('packages/phosphor_icons/PhosphorFill', ['${ph}Phosphor-Fill.ttf']);
  await fam('packages/phosphor_icons/PhosphorLight', ['${ph}Phosphor-Light.ttf']);
  await fam('packages/phosphor_icons/PhosphorBold', ['${ph}Phosphor-Bold.ttf']);
  await fam('CormorantGaramond', [
    'fonts/CormorantGaramond/CormorantGaramond-Variable.ttf',
  ]);
}

void main() {
  testWidgets('accueil et onglets', (t) async {
    SharedPreferences.setMockInitialValues({});
    await _loadFonts();
    t.view.physicalSize = const Size(1080, 1500);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(),
        home: Scaffold(
          backgroundColor: AuryelColors.backgroundDeep,
          body: RepaintBoundary(
            key: const Key('cap'),
            child: Container(
              color: AuryelColors.backgroundDeep,
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 18),
                    child: HomeDailyTilesRow(
                      tiles: [HomeYesNoTile(), HomeCardOfDayTile()],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 18),
                    child: StarOrnament(),
                  ),
                  for (final i in [0, 1, 2, 3, 4])
                    AuryelTabBar(currentIndex: i, onTap: (_) {}),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byKey(const Key('cap')),
      matchesGoldenFile('../../docs/design/icones/accueil_$_nom.png'),
    );
  });
}
