import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/screens/home_screen.dart';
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
      expect(find.text('AURYEL'), findsOneWidget);
      expect(find.text('ESPACE PRIVÉ'), findsOneWidget);
      expect(find.text('Séléna'), findsOneWidget);
      expect(find.text('Parler avec Séléna'), findsOneWidget);
      expect(find.byType(Image), findsWidgets); // portrait fallback chargé
      expect(find.text('Mon compte'), findsNothing);
      expect(find.text('Partager maintenant'), findsNothing);
      expect(find.byKey(const Key('home-time-card')), findsOneWidget);
      expect(find.text('Temps confirmé par ton compte'), findsNothing);
      expect(find.text('Voir mes consultations'), findsNothing);
      expect(find.text('Tirage du jour'), findsNothing);
      expect(find.byKey(const Key('home-explorer-preview')), findsOneWidget);

      await t.tap(find.byKey(const Key('home-guide-consultation-cta')));
      expect(selectedTab, kTabConsultation);
    },
  );

  testWidgets(
    'Accueil retire le tirage quotidien et conserve une entrée Explorer unique',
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
      expect(find.byKey(const Key('home-explorer-preview')), findsOneWidget);
      // Accueil « tout en un écran » : en-tête Explorer + vignettes.
      expect(find.text('EXPLORER'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('home-explorer-card-palm')),
        findsOneWidget,
      );
      expect(find.text('Bien-être'), findsNothing);
      expect(find.text('Memory game'), findsNothing);
      expect(find.text('Partager maintenant'), findsNothing);
    },
  );

  testWidgets('guide dynamique et bloc Explorer ouvrent les bons onglets', (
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

    expect(find.text('Luna'), findsOneWidget);
    expect(find.text('Parler avec Luna'), findsOneWidget);
    expect(find.text('Parler avec Séléna'), findsNothing);
    await t.ensureVisible(find.byKey(const Key('home-explorer-preview')));
    await t.tap(find.byKey(const Key('home-explorer-preview')));
    expect(selectedTab, kTabExplorer);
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
      expect(find.text('Parler avec Luna'), findsOneWidget);
      expect(find.byKey(const Key('home-explorer-preview')), findsOneWidget);
    }
  });
}
