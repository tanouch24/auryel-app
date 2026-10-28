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
    expect(find.text('Aide-nous à faire connaître Auryel'), findsOneWidget);
    expect(controller.granted, isFalse);

    await tester.tap(find.text('Accepter'));
    await tester.pumpAndSettle();
    expect(controller.granted, isTrue);
    expect(events.logged, ['onboarding_completed']);
    expect(find.text('Aide-nous à faire connaître Auryel'), findsNothing);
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
    expect(find.text('Aide-nous à faire connaître Auryel'), findsNothing);
  });

  testWidgets('sans configuration Meta : la question n’est jamais posée', (
    tester,
  ) async {
    const events = NoopMetaEvents();
    final controller = MetaConsentController(events: events);
    await tester.pumpWidget(_app(events, controller));

    await tester.tap(find.text('fin'));
    await tester.pumpAndSettle();
    expect(find.text('Aide-nous à faire connaître Auryel'), findsNothing);
  });
}
