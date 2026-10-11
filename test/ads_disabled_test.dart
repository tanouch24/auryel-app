import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/ads/ad_service.dart';
import 'package:auryel/config/ads_config.dart';
import 'package:auryel/widgets/ump_privacy_options_tile.dart';

// 11/10/2026 — publicités coupées par un interrupteur unique : AdMob n'est
// ni initialisé ni chargé, aucun consentement publicitaire n'est demandé.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => debugSetAdsEnabled(null));

  test('valeur de production : publicités coupées', () {
    expect(kAdsEnabled, isFalse);
    expect(adsEnabled, isFalse);
  });

  test(
    'pubs coupées -> initialize ne touche à rien (ni SDK ni stockage)',
    () async {
      debugSetAdsEnabled(false);
      await AuryelAds.instance.initialize();
      await AuryelAds.instance.showDeferredConsentForm();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('admob_first_launch_seen'), isNull);
      expect(AuryelAds.instance.canRequestAds, isFalse);
      expect(AuryelAds.instance.rewardedReady, isFalse);
      expect(await AuryelAds.instance.privacyOptionsRequired(), isFalse);
      expect(await AuryelAds.instance.showPrivacyOptions(), isFalse);
      expect(
        await AuryelAds.instance.showRewarded(onReward: () async {}),
        isFalse,
      );
    },
  );

  testWidgets('pubs coupées -> pas de « Confidentialité publicitaire »', (
    t,
  ) async {
    debugSetAdsEnabled(false);
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: UmpPrivacyOptionsTile())),
    );
    await t.pump();
    expect(find.byKey(const Key('ump-privacy-options')), findsNothing);
    expect(find.text('Confidentialité publicitaire'), findsNothing);
  });
}
