import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/daily_thought.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/screens/home_screen.dart';
import 'package:auryel/screens/tirage_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/widgets/main_nav_scope.dart';

Widget _home(void Function(int)? onTab) {
  final state = AuryelState(
    repository: LocalOnboardingRepository(),
    initial: OnboardingRecord(
      userId: 'u',
      selectedAdvisor: 'Maïa',
      firstName: 'Nina',
      birthDate: DateTime(1994, 1, 1),
      portraitData: 'portrait',
      portraitFeedback: 'feedback',
      onboardingCompleted: true,
    ),
  );
  return AuryelStateScope(
    state: state,
    child: MainNavScope(
      currentIndex: kTabHome,
      goToTab: onTab ?? (_) {},
      child: MaterialApp(
        home: HomeScreen(
          thoughtRepository: DailyThoughtRepository(
            seed: [
              DailyThought(
                id: 1,
                publishDate: DateTime(2026, 9, 16),
                phrase: 'Phrase',
                interpretation: 'Interprétation',
                imageAsset: 'assets/images/daily_thought_default.png',
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('Accueil ne présente plus le Tirage du jour', (t) async {
    await t.pumpWidget(_home(null));
    await t.pumpAndSettle();

    expect(find.byKey(const Key('home-daily-tirage-card')), findsNothing);
    expect(find.text('Tirage du jour'), findsNothing);
    expect(find.text('Tirer ma carte'), findsNothing);
    expect(find.byKey(const Key('home-guide-hero')), findsOneWidget);
    expect(find.byKey(const Key('home-daily-tiles')), findsOneWidget);
    expect(find.text('Mon programme Bien-être'), findsNothing);
    expect(find.text('Mes Étoiles'), findsNothing);
    expect(find.text('6 Étoiles'), findsNothing);
  });

  testWidgets('La vignette « Ciel du jour » ouvre son détail, ni le Tarot '
      'ni un autre onglet', (t) async {
    var selectedTab = -1;
    await t.pumpWidget(_home((tab) => selectedTab = tab));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('home-sky-card')));
    await t.tap(find.byKey(const Key('home-sky-card')));
    await t.pumpAndSettle();

    expect(find.byKey(const Key('home-sky-detail')), findsOneWidget);
    expect(selectedTab, -1);
    expect(find.byType(TirageScreen), findsNothing);
  });
}
