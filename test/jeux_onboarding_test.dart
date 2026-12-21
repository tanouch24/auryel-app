import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/tarot_deck.dart';
import 'package:auryel/screens/onboarding/entree_screens.dart';
import 'package:auryel/screens/onboarding/jeux/jeux_onboarding_screen.dart';

/// Onboarding interactif après l'arbitrage ChatGPT + DeepSeek (16/11/2026) :
/// prénom -> carte + thème -> guide + question.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> taille(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  test('le jeu du nombre est sorti du parcours', () {
    expect(kJeuNombreDansParcours, isFalse);
    for (var b = 0; b < 5; b++) {
      expect(grilleNombre(b).length, 16);
    }
  });

  test('carte au hasard : les 22 arcanes peuvent sortir', () {
    final rnd = Random(3);
    final vues = {for (var i = 0; i < 2000; i++) tirerCarte(rnd).key};
    expect(vues.length, kTarotMajorArcana.length);
  });

  test('textes doux et noms de cartes lisibles', () {
    expect(texteCarteOnboarding(_carte('la_mort')), contains('renouveau'));
    for (final k in ['le_pendu', 'le_diable', 'la_maison_dieu']) {
      expect(texteCarteOnboarding(_carte(k)), isNot(_carte(k).interpretation));
    }
    expect(nomCarteLisible(_carte('la_lune')), 'La Lune');
    expect(nomCarteLisible(_carte('l_etoile')), startsWith('L'));
    expect(nomCarteLisible(_carte('la_roue_de_fortune')), 'La Roue de Fortune');
  });

  testWidgets('sexe puis âge sur le même écran', (tester) async {
    await taille(tester);
    await tester.pumpWidget(const MaterialApp(home: JeuxOnboardingScreen()));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('C’est parti'));
    await tester.pumpAndSettle();
    expect(find.text('Je me rapproche de cette personne…'), findsOneWidget);
    expect(find.text('Cette personne est…'), findsOneWidget);
    await tester.tap(find.byKey(const Key('jeux-femme')));
    await tester.pumpAndSettle();
    expect(
      find.text('Quel âge a-t-elle, ou avait-elle, à peu près\u00a0?'),
      findsOneWidget,
    );
    expect(find.text('25 à 34 ans'), findsOneWidget);
    expect(find.text('Je me rapproche de cette personne…'), findsOneWidget);
  });

  testWidgets('passer le prénom : carte puis les 3 thèmes sur le même écran', (
    tester,
  ) async {
    await taille(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: JeuxOnboardingScreen(suite: (_) => const Text('SUITE')),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const Key('jeux-passer')));
    await tester.pumpAndSettle();
    expect(find.text('Il reste quelque chose à découvrir…'), findsOneWidget);
    await tester.tap(find.text('Révéler ma carte'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('jeux-carte-nom')), findsOneWidget);
    expect(
      find.textContaining('Cette carte n’est pas un hasard'),
      findsOneWidget,
    );
    expect(
      find.text('Qu’aimerais-tu éclaircir aujourd’hui\u00a0?'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('jeux-theme-theme_avenir')));
    await tester.pumpAndSettle();
    expect(find.text('SUITE'), findsOneWidget);
    expect(await JeuxOnboardingMemo.faits(), isTrue);
  });

  testWidgets('guide + question sur un écran, puis directement la suite', (
    tester,
  ) async {
    await taille(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: EntreeQuestionScreen(
          theme: kEntreeThemes[2],
          phraseGuide: 'La Lune s’est révélée à toi. Regardons ensemble ce qui se prépare pour toi.',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('TON GUIDE T’ATTEND'), findsOneWidget);
    expect(find.text('Cassandre'), findsOneWidget);
    expect(find.byKey(const Key('entree-phrase-guide')), findsOneWidget);
    expect(find.text('Quelle question veux-tu poser ?'), findsOneWidget);
    expect(find.byKey(const Key('entree-sujet-amour')), findsNothing);
    expect(
      find.text(
        'Tes 3 premières réponses sont offertes, sans obligation d’achat.',
      ),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('entree-question')),
      'Va-t-il revenir vers moi ?',
    );
    await tester.pump();
    await tester.tap(find.text('Commencer ma guidance offerte'));
    await tester.pumpAndSettle();
    expect(find.text('Ce qu’il faut savoir'), findsOneWidget);
  });

  testWidgets('prénom confirmé : question préremplie', (tester) async {
    await taille(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: EntreeQuestionScreen(
          theme: kEntreeThemes[0],
          questionInitiale: 'Que se passe-t-il avec Lucie ?',
          phraseGuide: 'Lucie… et La Lune. Ce n’est pas un hasard.',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Que se passe-t-il avec Lucie ?'), findsOneWidget);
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
