import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/advisor_audio.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/notifications/notification_service.dart';
import 'package:auryel/screens/onboarding/guide_welcome_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/widgets/advisors_carousel.dart';

class _MemoryRepo implements OnboardingRepository {
  OnboardingRecord? saved;
  @override
  Future<OnboardingRecord?> load() async => saved;
  @override
  Future<void> save(OnboardingRecord record) async => saved = record;
  @override
  Future<void> clear() async => saved = null;
}

class _FakeAudio implements AdvisorAudio {
  final played = <String>[];
  int stops = 0;
  @override
  Future<void> play(
    String assetPath, {
    Duration fadeIn = Duration.zero,
  }) async => played.add(assetPath);
  @override
  Future<void> stop() async => stops++;
  @override
  void dispose() {}
}

class _FakeNotifications extends DisabledNotificationService {
  _FakeNotifications(this.status);
  NotificationPermissionStatus status;
  int requests = 0;
  @override
  Future<NotificationPermissionStatus> permissionStatus() async => status;
  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    requests++;
    return status = NotificationPermissionStatus.authorized;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<(AuryelState, _FakeAudio, _FakeNotifications)> pump(
    WidgetTester tester, {
    NotificationPermissionStatus status =
        NotificationPermissionStatus.notDetermined,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 860);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AuryelState(repository: _MemoryRepo());
    final audio = _FakeAudio();
    final notifications = _FakeNotifications(status);
    await tester.pumpWidget(
      AuryelStateScope(
        state: state,
        child: MaterialApp(
          home: GuideWelcomeScreen(
            advisor: kAdvisors.first,
            audioOverride: audio,
            notificationsOverride: notifications,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (state, audio, notifications);
  }

  testWidgets(
    'la fiche présente le guide, lance son vocal et clôt l’onboarding',
    (tester) async {
      final (state, audio, _) = await pump(tester);
      final advisor = kAdvisors.first;
      expect(find.text(advisor.name), findsOneWidget);
      expect(find.text(advisor.specialty), findsOneWidget);
      expect(find.text(advisor.tagline), findsOneWidget);
      expect(find.text('Démarrer mes 20 minutes gratuites'), findsOneWidget);
      expect(find.text('Découvrir Auryel'), findsOneWidget);
      expect(audio.played, [advisor.voicePath]);
      expect(state.onboardingCompleted, isTrue);
    },
  );

  testWidgets('le son se coupe puis se relance', (tester) async {
    final (_, audio, _) = await pump(tester);
    await tester.tap(find.byKey(const ValueKey('guide-welcome-sound')));
    await tester.pump();
    expect(audio.stops, greaterThanOrEqualTo(1));
    await tester.tap(find.byKey(const ValueKey('guide-welcome-sound')));
    await tester.pump();
    expect(audio.played.length, 2);
  });

  testWidgets('les notifications du matin se demandent depuis la fiche', (
    tester,
  ) async {
    final (_, _, notifications) = await pump(tester);
    final name = kAdvisors.first.name;
    await tester.tap(find.byKey(const ValueKey('guide-welcome-notifications')));
    await tester.pumpAndSettle();
    expect(notifications.requests, 1);
    expect(find.text('$name t’écrira chaque matin'), findsOneWidget);
  });

  testWidgets('notifications refusées : aucune relance sur la fiche', (
    tester,
  ) async {
    await pump(tester, status: NotificationPermissionStatus.denied);
    expect(
      find.byKey(const ValueKey('guide-welcome-notifications')),
      findsNothing,
    );
  });
}
