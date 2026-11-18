// Planche des icônes « gravure dorée » (18/11/2026).
// Lancer : flutter test --update-goldens tool/captures/icones_gravees_captures_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/theme/auryel_theme.dart';
import 'package:auryel/widgets/icones_gravees.dart';

void main() {
  testWidgets('planche', (tester) async {
    final l = FontLoader('Inter')
      ..addFont(rootBundle.load('fonts/Inter/Inter-Regular.ttf'));
    await l.load();
    tester.view.physicalSize = const Size(1300, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget ligne(double t, bool active) => Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      runSpacing: 12,
      children: [
        for (final i in IconeAuryel.values)
          SizedBox(
            width: t < 40 ? 70 : 100,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconeGravee(
                  i,
                  taille: t,
                  couleur: AuryelColors.goldLight,
                  active: active,
                ),
                const SizedBox(height: 6),
                Text(
                  i.name,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: AuryelColors.backgroundDeep,
          body: RepaintBoundary(
            key: const Key('planche'),
            child: Container(
              color: AuryelColors.backgroundDeep,
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ligne(64, false),
                  ligne(64, true),
                  ligne(26, false),
                  ligne(26, true),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await expectLater(
      find.byKey(const Key('planche')),
      matchesGoldenFile('../../docs/design/icones/planche.png'),
    );
  });
}
