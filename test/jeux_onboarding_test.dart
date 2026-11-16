import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/tarot_deck.dart';
import 'package:auryel/screens/onboarding/entree_screens.dart';
import 'package:auryel/screens/onboarding/jeux/jeux_onboarding_screen.dart';

/// Onboarding interactif (cahier du 16/11/2026) : nombre et carte.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('chaque grille a 16 nombres et retrouve n\'importe quel nombre', () {
    for (var b = 0; b < 5; b++) {
      expect(grilleNombre(b).length, 16);
    }
    for (var n = 1; n <= 31; n++) {
      var s = 0;
      for (var b = 0; b < 5; b++) {
        if (grilleNombre(b).contains(n)) s += 1 << b;
      }
      expect(s, n);
    }
  });

  test('carte au hasard : les 22 arcanes peuvent sortir', () {
    final rnd = Random(3);
    final vues = {for (var i = 0; i < 2000; i++) tirerCarte(rnd).key};
    expect(vues.length, kTarotMajorArcana.length);
  });

  test('La Mort : texte doux dans l\'onboarding', () {
    final t = texteCarteOnboarding(_carte('la_mort'));
    expect(t, contains('renouveau'));
    expect(t, isNot(contains('terminer')));
    for (final k in ['le_pendu', 'le_diable', 'la_maison_dieu']) {
      expect(texteCarteOnboarding(_carte(k)), isNot(_carte(k).interpretation));
    }
    expect(
      texteCarteOnboarding(_carte('le_monde')),
      _carte('le_monde').interpretation,
    );
  });

  testWidgets('parcours nombre puis carte, et mémoire « déjà joué »', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: JeuxOnboardingScreen(suite: (_) => const Text('SUITE')),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Je suis prêt(e)'), findsOneWidget);

    // Passer le prénom -> transition.
    await tester.tap(find.byKey(const Key('jeux-passer')));
    await tester.pumpAndSettle();
    expect(find.text('Prêt(e) pour une deuxième expérience ?'), findsOneWidget);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("C'est fait"));
    await tester.pumpAndSettle();

    // 13 = 1 + 4 + 8 : oui, non, oui, oui, non.
    for (final oui in [true, false, true, true, false]) {
      await tester.tap(find.text(oui ? 'Oui' : 'Non'));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('jeux-nombre')), findsOneWidget);
    expect(find.text('13'), findsWidgets);

    await tester.tap(find.text('Exactement !'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Révéler ma carte'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.byKey(const Key('jeux-carte-nom')), findsOneWidget);

    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(
      find.text('Et si tu explorais ce qui te préoccupe vraiment ?'),
      findsOneWidget,
    );
    expect(find.text('Amour et relations'), findsOneWidget);
    expect(find.text('Mon avenir'), findsOneWidget);
    expect(find.text('Une personne en particulier'), findsOneWidget);
    await tester.tap(find.byKey(const Key('jeux-theme-theme_avenir')));
    await tester.pumpAndSettle();
    expect(find.text('SUITE'), findsOneWidget);
    expect(await JeuxOnboardingMemo.faits(), isTrue);
  });

  testWidgets('tout « non » : on recommence le nombre', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: JeuxOnboardingScreen()));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const Key('jeux-passer')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("C'est fait"));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('Non'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Choisis un nombre entre 1 et 31.'), findsOneWidget);
  });

  testWidgets('thème choisi : question sans pastilles, puis guide prêt', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(home: EntreeQuestionScreen(theme: kEntreeThemes[2])),
    );
    await tester.pumpAndSettle();
    expect(find.text('Qu’aimerais-tu demander à ton guide ?'), findsOneWidget);
    expect(find.byKey(const Key('entree-sujet-amour')), findsNothing);
    await tester.enterText(
      find.byKey(const Key('entree-question')),
      'Va-t-il revenir vers moi ?',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('entree-continuer')));
    await tester.pumpAndSettle();
    expect(find.text('TON GUIDE EST PRÊT À T’ACCOMPAGNER'), findsOneWidget);
    expect(find.text('Cassandre'), findsOneWidget);
    expect(find.text('Commencer ma guidance offerte'), findsOneWidget);
  });

  testWidgets('prénom trouvé au jeu : question préremplie', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: EntreeQuestionScreen(
          theme: kEntreeThemes[0],
          questionInitiale: 'Que se passe-t-il avec Lucie ?',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Que se passe-t-il avec Lucie ?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('entree-continuer')));
    await tester.pumpAndSettle();
    expect(find.text('Séléna'), findsOneWidget);
  });

  test('thèmes : amour = Séléna, avenir = Myriam, personne = Cassandre', () {
    expect(
      [for (final t in kEntreeThemes) t.guideKey],
      ['selena', 'myriam', 'cassandre'],
    );
  });
}

TarotArcana _carte(String key) =>
    kTarotMajorArcana.firstWhere((c) => c.key == key);
