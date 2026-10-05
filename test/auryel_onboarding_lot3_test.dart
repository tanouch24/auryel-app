import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/auryel_profile_signals.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/screens/onboarding/auryel_profile_screen.dart';
import 'package:auryel/screens/onboarding/auryel_world_intro_screen.dart';
import 'package:auryel/screens/onboarding/birth_date_screen.dart';
import 'package:auryel/screens/onboarding/first_name_screen.dart';
import 'package:auryel/screens/onboarding/guide_assignment_entry_screen.dart';
import 'package:auryel/state/auryel_state.dart';

class _MemoryOnboardingRepository implements OnboardingRepository {
  OnboardingRecord? saved;

  @override
  Future<OnboardingRecord?> load() async => saved;

  @override
  Future<void> save(OnboardingRecord record) async => saved = record;

  @override
  Future<void> clear() async => saved = null;
}

Widget _app(AuryelState state) => AuryelStateScope(
  state: state,
  child: MaterialApp(home: const FirstNameScreen()),
);

void main() {
  test('profile signals are short, serializable and deterministic', () {
    const signals = AuryelProfileSignals(
      primaryNeed: 'comprendre',
      tonePreference: 'douceur',
    );
    expect(signals.toJson(), {
      'primaryNeed': 'comprendre',
      'tonePreference': 'douceur',
    });
    expect(signals.cautiousSummary, contains('sembl'));
    expect(signals.cautiousSummary, isNot(contains('personnalité')));
  });

  testWidgets('fresh user follows identité → profil → monde → attribution', (
    tester,
  ) async {
    final repository = _MemoryOnboardingRepository();
    final state = AuryelState(repository: repository);
    await tester.pumpWidget(_app(state));

    await tester.enterText(find.byType(TextField), 'Nina');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(BirthDateScreen), findsOneWidget);
    expect(find.text('Quelle est ta date de naissance ?'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '17/05/1990');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(AuryelProfileScreen), findsOneWidget);

    await tester.ensureVisible(find.text('Comprendre'));
    await tester.tap(find.text('Comprendre'));
    await tester.ensureVisible(find.text('Douceur'));
    await tester.tap(find.text('Douceur'));
    await tester.pump();
    await tester.tap(find.text('Continuer').last);
    await tester.pumpAndSettle();
    expect(find.byType(AuryelWorldIntroScreen), findsOneWidget);
    expect(find.text('Découvrir mon guide'), findsOneWidget);

    await tester.tap(find.text('Découvrir mon guide'));
    await tester.pumpAndSettle();
    expect(find.byType(GuideAssignmentEntryScreen), findsOneWidget);
    expect(find.text('Découvrir mon guide'), findsOneWidget);
    expect(find.text('Méditations'), findsNothing);
    expect(find.text('Bibliothèque'), findsNothing);
    expect(state.onboardingCompleted, isFalse);
    expect(state.selectedAdvisor, isNull);
  });

  test('identity and profile survive persistence without completion', () async {
    final repository = _MemoryOnboardingRepository();
    final state = AuryelState(repository: repository);
    state.setFirstName('Nina');
    state.setBirthDate(DateTime(1990, 5, 17));
    state.setProfileSignals(
      const AuryelProfileSignals(
        primaryNeed: 'comprendre',
        tonePreference: 'douceur',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    final restored = OnboardingRecord.fromJson(repository.saved!.toJson());
    expect(restored.firstName, 'Nina');
    expect(restored.birthDate, DateTime(1990, 5, 17));
    expect(restored.profileSignals.isComplete, isTrue);
    expect(restored.onboardingCompleted, isFalse);
  });
}
