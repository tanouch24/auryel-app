import 'package:auryel/notifications/morning_permission_prompt.dart';
import 'package:auryel/notifications/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeService extends DisabledNotificationService {
  _FakeService(this.status);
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

  Future<void> reply(WidgetTester t, _FakeService s) async {
    final ctx = t.element(find.byType(Scaffold));
    // Volontairement non attendu : la fenêtre reste ouverte jusqu'au tap.
    MorningPermissionPrompt.afterGuideReply(
      ctx,
      guideName: 'Luna',
      serviceOverride: s,
    );
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
  }

  Widget app() => const MaterialApp(home: Scaffold(body: SizedBox()));

  testWidgets('pas avant la 2e réponse, puis proposé une seule fois', (
    t,
  ) async {
    final s = _FakeService(NotificationPermissionStatus.notDetermined);
    await t.pumpWidget(app());
    await reply(t, s);
    expect(find.byKey(const Key('morning-permission-sheet')), findsNothing);
    await reply(t, s);
    expect(
      find.text('Tu veux que Luna t’écrive chaque matin ?'),
      findsOneWidget,
    );
    await t.tap(find.text('Oui, avec plaisir'));
    await t.pumpAndSettle();
    expect(s.requests, 1);
    await reply(t, s);
    expect(find.byKey(const Key('morning-permission-sheet')), findsNothing);
    expect(s.requests, 1);
  });

  testWidgets('« Plus tard » : aucune demande système, pas reproposé', (
    t,
  ) async {
    final s = _FakeService(NotificationPermissionStatus.notDetermined);
    await t.pumpWidget(app());
    await reply(t, s);
    await reply(t, s);
    await t.tap(find.byKey(const Key('morning-permission-later')));
    await t.pumpAndSettle();
    await reply(t, s);
    expect(s.requests, 0);
    expect(find.byKey(const Key('morning-permission-sheet')), findsNothing);
  });

  testWidgets('autorisation déjà tranchée : rien n’est proposé', (t) async {
    final s = _FakeService(NotificationPermissionStatus.authorized);
    await t.pumpWidget(app());
    await reply(t, s);
    await reply(t, s);
    expect(find.byKey(const Key('morning-permission-sheet')), findsNothing);
    expect(s.requests, 0);
  });
}
