import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/notifications/notification_payload.dart';
import 'package:auryel/notifications/notification_service.dart';
import 'package:auryel/screens/onboarding/notification_onboarding_screen.dart';

class _FakeService implements AuryelNotificationService {
  _FakeService(this.status);

  NotificationPermissionStatus status;
  int permissionRequests = 0;

  @override
  Future<void> initialize() async {}

  @override
  bool get isAvailable => true;

  @override
  Future<NotificationPermissionStatus> permissionStatus() async => status;

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    permissionRequests++;
    status = NotificationPermissionStatus.authorized;
    return status;
  }

  @override
  Future<String?> currentToken() async => null;

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Stream<NotificationPayload> get onMessageOpened => const Stream.empty();

  @override
  Stream<NotificationPayload> get onForegroundMessage => const Stream.empty();

  @override
  NotificationPayload? takeInitialPayload() => null;

  @override
  void dispose() {}
}

void main() {
  testWidgets('permission déjà accordée : aucun second appel système', (
    tester,
  ) async {
    final service = _FakeService(NotificationPermissionStatus.authorized);
    await tester.pumpWidget(
      MaterialApp(home: NotificationOnboardingScreen(serviceOverride: service)),
    );

    await tester.tap(find.text('Activer les notifications'));
    await tester.pumpAndSettle();

    expect(service.permissionRequests, 0);
  });

  testWidgets('permission non déterminée : le CTA déclenche la demande', (
    tester,
  ) async {
    final service = _FakeService(NotificationPermissionStatus.notDetermined);
    await tester.pumpWidget(
      MaterialApp(home: NotificationOnboardingScreen(serviceOverride: service)),
    );

    await tester.tap(find.text('Activer les notifications'));
    await tester.pumpAndSettle();

    expect(service.permissionRequests, 1);
  });

  testWidgets('après la réponse : widget proposé une fois, puis onDone', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      (_) async => false,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('home_widget'),
        null,
      ),
    );
    final service = _FakeService(NotificationPermissionStatus.notDetermined);
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationOnboardingScreen(
          serviceOverride: service,
          onDone: () => done++,
        ),
      ),
    );

    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    expect(find.text('Ta pensée du jour, sans ouvrir l’app'), findsOneWidget);
    expect(done, 0);

    await tester.tap(find.byKey(const Key('widget-later')));
    await tester.pumpAndSettle();
    expect(done, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(NotificationOnboardingScreen.shownPrefsKey), isTrue);
    expect(prefs.getBool('widget_prompt_shown'), isTrue);
  });

  testWidgets('widget déjà proposé : onDone directement', (tester) async {
    SharedPreferences.setMockInitialValues({'widget_prompt_shown': true});
    final service = _FakeService(NotificationPermissionStatus.authorized);
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationOnboardingScreen(
          serviceOverride: service,
          onDone: () => done++,
        ),
      ),
    );

    await tester.tap(find.text('Activer les notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Ta pensée du jour, sans ouvrir l’app'), findsNothing);
    expect(done, 1);
  });
}
