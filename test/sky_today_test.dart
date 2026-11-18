import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/notifications/notification_payload.dart';
import 'package:auryel/notifications/notification_router.dart';
import 'package:auryel/widgets/main_nav_scope.dart';

// « Ton ciel du jour » et lune (11/10/2026).
void main() {
  test('lecture serveur et nom de la phase', () {
    final s = SkyToday.fromJson({
      'sign': 'Lion',
      'horoscope': 'Belle énergie.',
      'moon': {'fraction': 0.25, 'event': null},
    });
    expect(s.sign, 'Lion');
    expect(s.moonLabel, 'Premier quartier');
    expect(
      SkyToday.fromJson({
        'moon': {'fraction': 0.5, 'event': 'full'},
      }).moonLabel,
      'Pleine lune ce soir',
    );
    expect(SkyToday.fromJson({}).moonLabel, isNull);
  });

  test('la lune ouvre l\'accueil, le matin ouvre Mon jour', () {
    final p = NotificationPayload.fromData({'type': 'moon_phase'});
    expect(p.type, NotificationType.moonPhase);
    expect(const NotificationRouter().routeForPayload(p)!.tabIndex, kTabHome);
    final m = NotificationPayload.fromData({'type': 'daily_thought'});
    expect(
      const NotificationRouter().routeForPayload(m)!.tabIndex,
      kTabMonJour,
    );
  });
}
