import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/screens/home_screen.dart';
import 'package:auryel/screens/yes_no_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/widgets/main_nav_scope.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  AuryelState state({String? variant, String advisor = 'Séléna'}) =>
      AuryelState(
        repository: LocalOnboardingRepository(),
        initial: OnboardingRecord(
          userId: 'home-lot6',
          selectedAdvisor: advisor,
          firstName: 'N',
          birthDate: DateTime(1994, 1, 1),
          portraitData: 'x',
          portraitFeedback: 'y',
          portraitVariantId: variant,
          onboardingCompleted: true,
        ),
      );

  testWidgets(
    'Accueil guide-first affiche identité, portrait et CTA principal',
    (t) async {
      var selectedTab = -1;
      await t.pumpWidget(
        AuryelStateScope(
          state: state(variant: 'variant-unknown'),
          child: MainNavScope(
            currentIndex: kTabHome,
            goToTab: (index) => selectedTab = index,
            child: const MaterialApp(home: HomeScreen()),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));

      expect(find.byKey(const Key('home-guide-hero')), findsOneWidget);
      // 11/11/2026 : accueil refait (maquette écran 6) : « BONJOUR <PRÉNOM> »
      // remplace l'en-tête AURYEL ; plus de pastille ni de temps affiché.
      expect(find.text('BONJOUR N'), findsOneWidget);
      expect(find.text('AURYEL'), findsNothing);
      expect(find.byKey(const Key('home-time-pill')), findsNothing);
      expect(find.text('Parle à Séléna'), findsOneWidget);
      expect(find.text('Commencer ma consultation'), findsOneWidget);
      // 11/11/2026 : le portrait est un fond rond (DecorationImage) de la
      // carte « home-guide-hero » ; variante inconnue -> portrait par défaut.
      final portraits = t
          .widgetList<Container>(
            find.descendant(
              of: find.byKey(const Key('home-guide-hero')),
              matching: find.byType(Container),
            ),
          )
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.image?.image)
          .whereType<AssetImage>()
          .map((i) => i.assetName)
          .toList();
      expect(portraits, hasLength(1));
      expect(portraits.single, contains('selena'));
      expect(find.text('Mon compte'), findsNothing);
      expect(find.text('Partager maintenant'), findsNothing);
      expect(
        find.byKey(const Key('home-consultation-time-value')),
        findsNothing,
      );
      expect(find.text('Temps confirmé par ton compte'), findsNothing);
      expect(find.text('Voir mes consultations'), findsNothing);
      expect(find.text('Tirage du jour'), findsNothing);
      // Accueil 23/10 : une rangée de vignettes puis la grande carte
      // « Pensée du jour » ; plus de grille Explorer.
      // 11/11/2026 : accueil refait (maquette écran 6) : 3 vignettes et un
      // lien « Explorer toutes les expériences ».
      expect(find.byKey(const Key('home-daily-tiles')), findsOneWidget);
      expect(find.byKey(const Key('home-explorer-link')), findsOneWidget);
      expect(find.byKey(const Key('home-explorer-preview')), findsNothing);
      expect(find.byKey(const Key('home-guide-consultation-cta')), findsOne);
      expect(selectedTab, -1);
    },
  );

  testWidgets(
    'Accueil : ciel du jour et oui / non en rangée, pensée du jour en grand dessous',
    (t) async {
      await t.pumpWidget(
        AuryelStateScope(
          state: state(),
          child: MainNavScope(
            currentIndex: kTabHome,
            goToTab: (_) {},
            child: const MaterialApp(home: HomeScreen()),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));

      expect(find.byKey(const Key('home-daily-tirage-card')), findsNothing);
      expect(find.text('Tirage du jour'), findsNothing);
      expect(find.text('Tirer ma carte'), findsNothing);
      expect(find.byKey(const Key('home-explorer-preview')), findsNothing);
      expect(find.text('EXPLORER'), findsNothing);
      final row = find.byKey(const Key('home-daily-tiles'));
      // 11/11/2026 : accueil refait (maquette écran 6) : 3 vignettes (ciel,
      // carte du jour, oui / non).
      const tiles = [
        'home-sky-card',
        'home-card-of-day-tile',
        'home-yes-no-tile',
      ];
      for (final key in tiles) {
        expect(
          find.descendant(of: row, matching: find.byKey(Key(key))),
          findsOneWidget,
        );
      }
      // Les vignettes sont alignées.
      final y = {
        for (final key in tiles) t.getTopLeft(find.byKey(Key(key))).dy,
      };
      expect(y, hasLength(1));
      // La pensée du jour n'est plus une vignette : grande carte pleine
      // largeur SOUS la rangée.
      final phrase = find.byKey(const Key('home-daily-phrase'));
      expect(phrase, findsOneWidget);
      expect(find.descendant(of: row, matching: phrase), findsNothing);
      expect(t.getTopLeft(phrase).dy, greaterThan(t.getBottomLeft(row).dy));
      expect(t.getSize(phrase).width, closeTo(t.getSize(row).width, 0.5));
      expect(find.text('Bien-être'), findsNothing);
      expect(find.text('Memory game'), findsNothing);
      expect(find.text('Partager maintenant'), findsNothing);
    },
  );

  testWidgets('guide dynamique ; la vignette oui / non ouvre son écran', (
    t,
  ) async {
    var selectedTab = -1;
    await t.pumpWidget(
      AuryelStateScope(
        state: state(advisor: 'Luna'),
        child: MainNavScope(
          currentIndex: kTabHome,
          goToTab: (index) => selectedTab = index,
          child: const MaterialApp(home: HomeScreen()),
        ),
      ),
    );
    await t.pumpAndSettle();

    // 11/11/2026 : accueil refait (maquette écran 6).
    expect(find.text('Parle à Luna'), findsOneWidget);
    expect(find.text('Pose ta question, Luna garde le fil.'), findsOneWidget);
    expect(find.textContaining('Séléna'), findsNothing);
    await t.ensureVisible(find.byKey(const Key('home-yes-no-tile')));
    await t.tap(find.byKey(const Key('home-yes-no-tile')));
    await t.pumpAndSettle();
    expect(find.byType(YesNoScreen), findsOneWidget);
    expect(selectedTab, -1);
  });

  testWidgets('Home reste sans overflow sur petit et grand écran', (t) async {
    addTearDown(t.view.reset);
    for (final size in [const Size(320, 640), const Size(430, 932)]) {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      await t.pumpWidget(
        AuryelStateScope(
          state: state(advisor: 'Luna'),
          child: MainNavScope(
            currentIndex: kTabHome,
            goToTab: (_) {},
            child: const MaterialApp(home: HomeScreen()),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      final layoutException = t.takeException();
      expect(layoutException, isNull, reason: 'viewport $size');
      // 11/11/2026 : accueil refait (maquette écran 6).
      expect(find.text('Parle à Luna'), findsOneWidget);
      expect(
        find.byKey(const Key('home-guide-consultation-cta')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('home-daily-tiles')), findsOneWidget);
    }
  });
}
