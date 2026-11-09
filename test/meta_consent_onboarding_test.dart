import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/analytics/meta_events.dart';
import 'package:auryel/screens/onboarding/meta_consent_onboarding_screen.dart';
import 'package:auryel/state/meta_consent_controller.dart';

class _RecordingEvents implements MetaEvents {
  bool consent = false;
  final List<String> logged = [];

  @override
  bool get isActive => consent;

  @override
  Future<void> setConsent(bool granted) async => consent = granted;

  @override
  Future<void> logOnboardingCompleted() async {
    if (consent) logged.add('onboarding_completed');
  }

  @override
  Future<void> logPaywallViewed() async {}

  @override
  Future<void> logSubscriptionStarted() async {}

  @override
  Future<void> logConsultationStarted() async {}
}

Widget _app(MetaEvents events, MetaConsentController controller) =>
    AnalyticsScope(
      events: events,
      controller: controller,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => MetaConsentOnboardingScreen.maybeShowOnce(
                context,
                afterSignup: true,
              ),
              child: const Text('fin'),
            ),
          ),
        ),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Accepter : accord enregistré + onboarding_completed transmis', (
    tester,
  ) async {
    final events = _RecordingEvents();
    final controller = MetaConsentController(events: events);
    await tester.pumpWidget(_app(events, controller));

    await tester.tap(find.text('fin'));
    await tester.pumpAndSettle();
    expect(find.text('Aider Auryel à se faire connaître ?'), findsOneWidget);
    expect(controller.granted, isFalse);

    await tester.tap(find.text('Accepter'));
    await tester.pumpAndSettle();
    expect(controller.granted, isTrue);
    expect(events.logged, ['onboarding_completed']);
    expect(find.text('Aider Auryel à se faire connaître ?'), findsNothing);
  });

  testWidgets('Refuser : rien ne part, et la question n’est plus reposée', (
    tester,
  ) async {
    final events = _RecordingEvents();
    final controller = MetaConsentController(events: events);
    await tester.pumpWidget(_app(events, controller));

    await tester.tap(find.text('fin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Refuser'));
    await tester.pumpAndSettle();
    expect(controller.granted, isFalse);
    expect(events.logged, isEmpty);

    await tester.tap(find.text('fin'));
    await tester.pumpAndSettle();
    expect(find.text('Aider Auryel à se faire connaître ?'), findsNothing);
  });

  testWidgets('onglet fermé sans répondre : reposée, inscription transmise', (
    tester,
  ) async {
    // Écran quitté sans réponse : seule l'inscription en attente est notée.
    SharedPreferences.setMockInitialValues({
      MetaConsentOnboardingScreen.registrationPendingKey: true,
    });
    final events = _RecordingEvents();
    final controller = MetaConsentController(events: events);
    await tester.pumpWidget(
      AnalyticsScope(
        events: events,
        controller: controller,
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  MetaConsentOnboardingScreen.maybeShowOnce(context),
              child: const Text('retour'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('retour'));
    await tester.pumpAndSettle();
    expect(find.text('Aider Auryel à se faire connaître ?'), findsOneWidget);
    await tester.tap(find.text('Accepter'));
    await tester.pumpAndSettle();
    expect(events.logged, ['onboarding_completed']);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(MetaConsentOnboardingScreen.askedPrefsKey), isTrue);
    expect(
      prefs.getBool(MetaConsentOnboardingScreen.registrationPendingKey),
      isNull,
    );
  });

  testWidgets('écran affiché sans réponse : la question n’est pas enterrée', (
    tester,
  ) async {
    final events = _RecordingEvents();
    final controller = MetaConsentController(events: events);
    await tester.pumpWidget(_app(events, controller));

    await tester.tap(find.text('fin'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(MetaConsentOnboardingScreen.askedPrefsKey), isNull);
    expect(
      prefs.getBool(MetaConsentOnboardingScreen.registrationPendingKey),
      isTrue,
    );
  });

  testWidgets('sans configuration Meta : la question n’est jamais posée', (
    tester,
  ) async {
    const events = NoopMetaEvents();
    final controller = MetaConsentController(events: events);
    await tester.pumpWidget(_app(events, controller));

    await tester.tap(find.text('fin'));
    await tester.pumpAndSettle();
    expect(find.text('Aider Auryel à se faire connaître ?'), findsNothing);
  });
}
