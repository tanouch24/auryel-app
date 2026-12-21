import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/screens/ai_consent_screen.dart';
import 'package:auryel/screens/onboarding/first_name_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/widgets/onboarding_scaffold.dart';

AuryelState _state({
  String? firstName,
  DateTime? birthDate,
  String? selectedAdvisor,
  String? portraitData,
  String? portraitFeedback,
}) => AuryelState(
  repository: LocalOnboardingRepository(),
  initial: OnboardingRecord(
    userId: null,
    selectedAdvisor: selectedAdvisor,
    firstName: firstName,
    birthDate: birthDate,
    portraitData: portraitData,
    portraitFeedback: portraitFeedback,
    onboardingCompleted: false,
  ),
);

Future<void> _pump(WidgetTester tester, AuryelState state) => tester.pumpWidget(
  AuryelStateScope(
    state: state,
    child: const MaterialApp(home: FirstNameScreen()),
  ),
);

int _step(WidgetTester tester) =>
    tester.widget<OnboardingScaffold>(find.byType(OnboardingScaffold)).step;

final _name = find.byKey(const Key('identity-first-name'));
final _date = find.byKey(const Key('identity-birth-date'));

String _text(WidgetTester tester, Finder f) =>
    tester.widget<TextField>(f).controller!.text;

Future<void> _fill(WidgetTester tester, String name, String date) async {
  await tester.enterText(_name, name);
  await tester.enterText(_date, date);
  await tester.pump();
}

Future<void> _tapContinue(WidgetTester tester) async {
  await tester.tap(find.text('Continuer'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('parcours court : prénom + date sur UN écran -> guide', (
    tester,
  ) async {
    final state = _state();
    await _pump(tester, state);

    expect(find.byType(FirstNameScreen), findsOneWidget);
    expect(find.text('Comment veux-tu qu’on t’appelle ?'), findsOneWidget);
    expect(_step(tester), 1);
    expect(_name, findsOneWidget);
    expect(_date, findsOneWidget);

    await _fill(tester, 'Alice', '17 mai 2000');
    expect(
      find.text('Date retenue : 17 mai 2000'),
      findsOneWidget,
    ); // confirmation lisible
    await _tapContinue(tester);

    // 11/11/2026 : plus d'écran d'accord IA, on passe à l'attribution.
    expect(find.byType(AiConsentScreen), findsNothing);
    expect(find.byType(FirstNameScreen), findsNothing);
    expect(state.firstName, 'Alice');
    expect(state.birthDate, DateTime(2000, 5, 17));
    // L'attribution du guide enchaîne aussitôt (étape « assignment » puis
    // « account ») : on vérifie seulement qu'on a quitté l'écran prénom.
    expect(state.onboardingStep, isIn(['assignment', 'account']));
  });

  testWidgets('prénom seul ou date seule -> Continuer reste bloqué', (
    tester,
  ) async {
    await _pump(tester, _state());
    await tester.enterText(_name, 'Alice');
    await tester.pump();
    await _tapContinue(tester);
    expect(find.byType(FirstNameScreen), findsOneWidget);

    await tester.enterText(_name, '');
    await tester.enterText(_date, '17 mai 2000');
    await tester.pump();
    await _tapContinue(tester);
    expect(find.byType(FirstNameScreen), findsOneWidget);
    expect(find.byType(AiConsentScreen), findsNothing);
  });

  testWidgets('données existantes préremplies (prénom, date, guide)', (
    tester,
  ) async {
    final state = _state(
      firstName: 'Bob',
      birthDate: DateTime(2000, 5, 17),
      selectedAdvisor: 'Luna',
      portraitData: 'portrait déjà généré',
      portraitFeedback: 'déjà répondu',
    );
    await _pump(tester, state);

    expect(_text(tester, _name), 'Bob');
    expect(_text(tester, _date), '17 mai 2000');
    expect(find.text('Date retenue : 17 mai 2000'), findsOneWidget);
    await _tapContinue(tester);

    expect(find.byType(AiConsentScreen), findsNothing);
    expect(find.byType(FirstNameScreen), findsNothing);
    expect(state.firstName, 'Bob');
    expect(state.birthDate, DateTime(2000, 5, 17));
    expect(state.portraitFeedback, 'déjà répondu'); // pas écrasé par du vide
  });

  testWidgets('date invalide -> message + Continuer désactivé', (tester) async {
    await _pump(tester, _state());
    await _fill(tester, 'Alice', '31 février 2000');
    expect(find.text('Vérifie ta date de naissance'), findsOneWidget);

    await _tapContinue(tester);
    expect(find.byType(FirstNameScreen), findsOneWidget);
    expect(find.byType(AiConsentScreen), findsNothing);
  });

  testWidgets('règle 18+ : date valide mais < 18 ans -> message neutre + '
      'Continuer désactivé ; corrigée -> on peut avancer', (tester) async {
    final state = _state();
    await _pump(tester, state);

    final minorYear = DateTime.now().year - 10;
    await _fill(tester, 'Alice', '1 janvier $minorYear');

    expect(
      find.text('Auryel est réservé aux personnes âgées de 18 ans ou plus.'),
      findsOneWidget,
    );
    expect(find.textContaining('Date retenue'), findsNothing);

    await _tapContinue(tester);
    // Bloqué : rien n'est écrit, l'onboarding ne peut pas continuer.
    expect(find.byType(FirstNameScreen), findsOneWidget);
    expect(find.byType(AiConsentScreen), findsNothing);
    expect(state.birthDate, isNull);

    await tester.enterText(_date, '17 mai 1995');
    await tester.pump();
    expect(
      find.text('Auryel est réservé aux personnes âgées de 18 ans ou plus.'),
      findsNothing,
    );
    expect(find.text('Date retenue : 17 mai 1995'), findsOneWidget);
    await _tapContinue(tester);
    expect(find.byType(AiConsentScreen), findsNothing);
    expect(find.byType(FirstNameScreen), findsNothing);
  });
}
