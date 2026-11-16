import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/auryel_profile_signals.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/screens/onboarding/entree_screens.dart';
import 'package:auryel/screens/onboarding/first_name_screen.dart';
import 'package:auryel/screens/onboarding/jeux/jeux_onboarding_screen.dart';
import 'package:auryel/screens/onboarding/guide_assignment_entry_screen.dart';
import 'package:auryel/screens/onboarding/account_creation_screen.dart';
import 'package:auryel/data/guide_assignment.dart';
import 'package:auryel/data/app_profile.dart';
import 'package:auryel/state/profile_restore.dart';
import 'package:auryel/screens/splash_screen.dart';
import 'package:auryel/data/intro_video_store.dart';
import 'package:auryel/widgets/advisors_carousel.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/web/wa_arrival.dart';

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
  // Accord IA déjà donné : ces tests vérifient le parcours, pas l'accord.
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'ai_consent.accepted_version': 1,
    }),
  );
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

  testWidgets('fresh user follows identity (one screen) → account → reveal', (
    tester,
  ) async {
    final repository = _MemoryOnboardingRepository();
    final state = AuryelState(repository: repository);
    await tester.pumpWidget(_app(state));

    await tester.enterText(
      find.byKey(const Key('identity-first-name')),
      'Nina',
    );
    await tester.enterText(
      find.byKey(const Key('identity-birth-date')),
      '17/05/1990',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    // Nouvel ordre (09/10/2026) : le compte se crée AVANT la révélation,
    // et le nom du guide n'apparaît pas encore.
    expect(find.byType(AccountCreationScreen), findsOneWidget);
    expect(
      find.text('Crée ton espace pour rencontrer ton guide.'),
      findsOneWidget,
    );
    expect(find.text('Créer mon espace'), findsOneWidget);
    expect(find.text('Voici ton guide.'), findsNothing);
    expect(state.guideRevealed, isFalse);
    expect(state.onboardingCompleted, isFalse);
    expect(state.onboardingStep, 'account');
    final expected = const GuideAssignmentEngine().assign(
      birthDate: state.birthDate!,
      firstName: state.firstName,
    );
    // Attribution déjà calculée et stable, mais tenue secrète.
    expect(state.selectedAdvisor, advisorByGuideKey(expected.guideKey)!.name);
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
    expect(restored.onboardingStep, 'first_name');
    expect(restored.toJson().containsKey('password'), isFalse);
  });

  test('every onboarding stage and revealed guide survive serialization', () {
    const stages = [
      'first_name',
      'birth_date',
      'profile',
      'world_intro',
      'assignment',
      'revealed',
      'account',
    ];
    for (final stage in stages) {
      final record = OnboardingRecord.fromJson({
        ...OnboardingRecord.empty.toJson(),
        'onboardingStep': stage,
        'guideRevealed': stage == 'revealed' || stage == 'account',
        'selectedAdvisor': 'Théa',
        'portraitVariantId': 'thea_01',
      });
      expect(record.onboardingStep, stage);
      expect(record.guideRevealed, stage == 'revealed' || stage == 'account');
      if (stage == 'revealed' || stage == 'account') {
        expect(record.selectedAdvisor, 'Théa');
        expect(record.portraitVariantId, 'thea_01');
      }
      expect(record.toJson().containsKey('password'), isFalse);
    }
  });

  test(
    'editing onboarding inputs invalidates a stale local assignment',
    () async {
      final state = AuryelState(
        repository: _MemoryOnboardingRepository(),
        initial: const OnboardingRecord(
          userId: null,
          selectedAdvisor: 'Théa',
          firstName: 'Nina',
          birthDate: null,
          portraitData: null,
          portraitFeedback: null,
          portraitVariantId: 'thea_01',
          onboardingCompleted: false,
          onboardingStep: 'profile',
          guideRevealed: true,
        ),
      );
      await state.setProfileSignals(
        const AuryelProfileSignals(
          primaryNeed: 'avancer',
          tonePreference: 'franchise',
        ),
      );
      expect(state.selectedAdvisor, isNull);
      expect(state.portraitVariantId, isNull);
      expect(state.guideRevealed, isFalse);
    },
  );

  test(
    'existing account server guide and portrait override local reveal',
    () async {
      final state = AuryelState(
        repository: _MemoryOnboardingRepository(),
        initial: const OnboardingRecord(
          userId: null,
          selectedAdvisor: 'Théa',
          firstName: 'Nina',
          birthDate: null,
          portraitData: null,
          portraitFeedback: null,
          portraitVariantId: 'thea_01',
          onboardingCompleted: false,
          onboardingStep: 'revealed',
          guideRevealed: true,
        ),
      );
      const server = AppProfile(
        userId: 'account-1',
        guide: 'luna',
        prenom: 'Nina',
        dateNaissance: '1990-05-17',
        cheminDeVie: '',
        signeZodiaque: '',
        portraitVariantId: 'luna_01',
      );

      expect(await applyExistingAccountForOnboarding(state, server), isTrue);
      expect(state.selectedAdvisor, 'Luna');
      expect(state.portraitVariantId, 'luna_01');
      expect(state.birthDate, DateTime(1990, 5, 17));
      expect(state.onboardingCompleted, isTrue);
    },
  );

  test('restart routing resumes the exact persisted onboarding stage', () {
    // 10/11/2026 (étape 4) : arrivée normale -> entrée en 4 écrans (question
    // d'abord) ; anciennes étapes supprimées : reprise au début de l'entrée.
    for (final step in ['first_name', 'birth_date', 'profile', 'world_intro']) {
      expect(
        onboardingResumeScreen(step, whatsappArrival: false),
        isA<JeuxOuEntreeScreen>(),
      );
      // Arrivée WhatsApp : inscription raccourcie, écran d'identité unique.
      expect(
        onboardingResumeScreen(step, whatsappArrival: true),
        isA<FirstNameScreen>(),
      );
    }
    expect(
      onboardingResumeScreen('first_name', whatsappArrival: false),
      isA<JeuxOuEntreeScreen>(),
    );
    expect(
      onboardingResumeScreen('assignment'),
      isA<GuideAssignmentEntryScreen>(),
    );
    expect(
      onboardingResumeScreen('revealed'),
      isA<GuideAssignmentEntryScreen>(),
    );
    expect(
      onboardingResumeScreen('account'),
      isA<GuideAssignmentEntryScreen>(),
    );
    expect(
      IntroGate.decide(onboardingCompleted: true, introVideoSeen: false),
      IntroStep.authRouting,
    );
  });

  testWidgets('guide assignment stays within a small mobile viewport', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AuryelState(
      repository: _MemoryOnboardingRepository(),
      initial: OnboardingRecord(
        userId: null,
        selectedAdvisor: null,
        firstName: 'Nina',
        birthDate: DateTime(1990, 5, 17),
        portraitData: null,
        portraitFeedback: null,
        profileSignals: const AuryelProfileSignals(
          primaryNeed: 'comprendre',
          tonePreference: 'douceur',
        ),
        onboardingCompleted: false,
        onboardingStep: 'assignment',
      ),
    );
    await tester.pumpWidget(
      AuryelStateScope(
        state: state,
        child: const MaterialApp(home: GuideAssignmentEntryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    // Sans compte : création du compte d'abord ; au retour, l'écran
    // d'attente tient dans un petit écran, sans dévoiler le guide.
    expect(find.byType(AccountCreationScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(AccountCreationScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Créer mon espace'), findsOneWidget);
    expect(find.text('Voici ton guide.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('arrivée WhatsApp : le guide de la conversation est imposé', (
    tester,
  ) async {
    WaArrival.invite.value = const WaInvite(
      firstName: 'Nina',
      guideKey: 'orion',
    );
    addTearDown(() => WaArrival.invite.value = null);
    final state = AuryelState(
      repository: _MemoryOnboardingRepository(),
      initial: OnboardingRecord(
        userId: null,
        selectedAdvisor: null,
        firstName: 'Nina',
        birthDate: DateTime(1990, 5, 17),
        portraitData: null,
        portraitFeedback: null,
        onboardingCompleted: false,
        onboardingStep: 'assignment',
      ),
    );
    final computed = const GuideAssignmentEngine().assign(
      birthDate: DateTime(1990, 5, 17),
      firstName: 'Nina',
    );
    expect(computed.guideKey, isNot('orion'), reason: 'test significatif');
    await tester.pumpWidget(
      AuryelStateScope(
        state: state,
        child: const MaterialApp(home: GuideAssignmentEntryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(state.selectedAdvisor, 'Orion');
  });

  testWidgets('arrivée WhatsApp : prénom prérempli et bandeau', (tester) async {
    WaArrival.invite.value = const WaInvite(
      firstName: 'Léa',
      guideKey: 'selena',
    );
    addTearDown(() => WaArrival.invite.value = null);
    final state = AuryelState(repository: _MemoryOnboardingRepository());
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();
    expect(find.text('Séléna t’attend, Léa'), findsOneWidget);
    final field = tester.widget<TextField>(
      find.byKey(const Key('identity-first-name')),
    );
    expect(field.controller!.text, 'Léa');
  });
}
