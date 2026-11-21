import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/config/legal_texts.dart';
import 'package:auryel/notifications/notification_payload.dart';
import 'package:auryel/notifications/notification_router.dart';

// Relance « offre exceptionnelle » (09/10/2026) : data.type = premium_offer,
// ouverte en page Premium par MainNavShell (jamais un onglet).
void main() {
  test('premium_offer est reconnu et ne change pas d’onglet', () {
    final p = NotificationPayload.fromData({'type': 'premium_offer'});
    expect(p.type, NotificationType.premiumOffer);
    expect(p.isActionable, isTrue);
    expect(const NotificationRouter().routeForPayload(p), isNull);
  });

  test('gift_question est reconnu et géré hors onglet', () {
    final p = NotificationPayload.fromData({'type': 'gift_question'});
    expect(p.type, NotificationType.giftQuestion);
    expect(const NotificationRouter().routeForPayload(p), isNull);
  });

  test('gift_wheel : roue en réponses, porte son droit (21/11/2026)', () {
    final p = NotificationPayload.fromData({
      'type': 'gift_wheel',
      'grant_id': ' 7f3c ',
    });
    expect(p.type, NotificationType.giftWheel);
    expect(p.grantId, '7f3c');
    expect(
      NotificationPayload.fromData({'type': 'gift_wheel'}).grantId,
      isNull,
    );
  });

  test('la confidentialité annonce les offres par notification', () {
    expect(
      kPrivacyPolicyInAppText.replaceAll('\n', ' '),
      contains('des offres sur Auryel Premium'),
    );
  });

  test('conditions Premium : rubrique Cadeaux et offres (audit 10/10)', () {
    final t = kPremiumTermsInAppText.replaceAll('\n', ' ');
    expect(t, contains('CADEAUX ET OFFRES'));
    expect(t, contains('Roue en réponses'));
    expect(t, isNot(contains('trois minutes')));
    expect(
      t,
      contains(
        'les notifications d’offres se désactivent'.replaceAll('’', "'"),
      ),
    );
    expect(kTermsInAppText, isNot(contains("l'heure offerte")));
  });
}
