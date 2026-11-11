import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/moon_phase.dart';
import 'package:auryel/widgets/home_widget_banner.dart';
import 'package:auryel/widgets/widget_install_prompt.dart';

// Widget « Pensée du jour » : contenu et proposition d'installation (11/10/2026).
void main() {
  test('lune locale cohérente avec le serveur (pleine lune 26/10/2026)', () {
    final f = moonFraction(DateTime.utc(2026, 10, 26, 12));
    expect(moonPhaseLabel(f), 'Pleine lune');
    expect(
      moonPhaseLabel(moonFraction(DateTime.utc(2026, 10, 11, 12))),
      'Nouvelle lune',
    );
  });

  testWidgets('pose en un appui quand le lanceur le permet', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WidgetInstallPrompt(canPin: true, guideName: 'Séléna'),
        ),
      ),
    );
    expect(find.byKey(const Key('widget-preview')), findsOneWidget);
    expect(find.byKey(const Key('widget-pin')), findsOneWidget);
    expect(find.textContaining('Séléna'), findsWidgets);
  });

  testWidgets('sinon, explique la marche à suivre', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: WidgetInstallPrompt(canPin: false)),
      ),
    );
    expect(find.byKey(const Key('widget-pin')), findsNothing);
    expect(find.byKey(const Key('widget-howto')), findsOneWidget);
  });

  testWidgets('bandeau d’accueil : bouton « Ajouter » clair, fermable', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: HomeWidgetBanner(forceVisible: true)),
      ),
    );
    expect(find.text('Ajouter'), findsOneWidget);
    await t.tap(find.byKey(const Key('home-widget-dismiss')));
    await t.pump();
    expect(find.byKey(const Key('home-widget-banner')), findsNothing);
  });
}
