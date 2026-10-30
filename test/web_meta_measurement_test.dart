import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/analytics/ad_attribution.dart';
import 'package:auryel/analytics/meta_events.dart';
import 'package:auryel/config/legal_texts.dart';
import 'package:auryel/screens/onboarding/meta_consent_onboarding_screen.dart';

final _t0 = DateTime(2026, 11, 2, 10);

Uri _pub() => Uri.parse(
  'https://app.auryelvoyance.com/?utm_source=meta&utm_medium=paid'
  '&utm_campaign=iphone_fr&utm_content=video_luna&fbclid=IwAR0abc',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('AdAttribution', () {
    test('lien de pub : campagne pour nos stats, jamais fbclid', () {
      final a = AdAttribution.fromUri(_pub(), _t0)!;
      expect(a.analyticsProperties, {
        'utm_source': 'meta',
        'utm_medium': 'paid',
        'utm_campaign': 'iphone_fr',
        'ad': 'video_luna',
        'meta_click': true,
      });
      expect(
        a.analyticsProperties.keys.any((k) => k.contains('content')),
        isFalse,
      );
      expect(a.fbclid, 'IwAR0abc');
    });

    test('fbclid piégé : ignoré (il finirait dans un cookie)', () {
      final a = AdAttribution.fromUri(
        Uri.parse('https://x.fr/?utm_source=meta&fbclid=abc%3B%20domain%3Dx'),
        _t0,
      )!;
      expect(a.fbclid, isNull);
      expect(a.analyticsProperties.containsKey('meta_click'), isFalse);
      final long = 'A' * 300;
      expect(
        AdAttribution.fromUri(
          Uri.parse('https://x.fr/?fbclid=$long'),
          _t0,
        )!.fbclid,
        long,
      );
    });

    test('lien sans pub : rien', () {
      expect(
        AdAttribution.fromUri(Uri.parse('https://x.fr/?wa=abc'), _t0),
        isNull,
      );
    });

    test('gardée 28 jours, un lien sans pub ne l’efface pas', () async {
      await AdAttribution.capture(_pub(), now: _t0);
      await AdAttribution.capture(Uri.parse('https://x.fr/'), now: _t0);
      final kept = await AdAttribution.load(
        now: _t0.add(const Duration(days: 27)),
      );
      expect(kept?.campaign, 'iphone_fr');
      expect(
        await AdAttribution.load(now: _t0.add(const Duration(days: 29))),
        isNull,
      );
    });
  });

  group('WebPixelMetaEvents', () {
    late List<String> calls;
    WebPixelMetaEvents make({AdAttribution? ad}) => WebPixelMetaEvents(
      pixelId: '1757617121901396',
      attribution: () async => ad,
      load: (id, {fbclid, clickedAtMs}) => calls.add('load:$id:$fbclid'),
      track: (name, {custom = false}) => calls.add('track:$name:$custom'),
      revoke: () => calls.add('revoke'),
    );

    setUp(() => calls = []);

    test('sans accord : pixel jamais chargé, aucun événement', () async {
      final m = make();
      await m.setConsent(false);
      await m.logOnboardingCompleted();
      await m.logPaywallViewed();
      await m.logSubscriptionStarted();
      await m.logConsultationStarted();
      expect(calls, ['revoke']);
      expect(m.isActive, isFalse);
    });

    test('accord : chargé avec le clic de la pub, 4 événements', () async {
      final m = make(ad: AdAttribution.fromUri(_pub(), _t0));
      await m.setConsent(true);
      await m.logOnboardingCompleted();
      await m.logPaywallViewed();
      await m.logSubscriptionStarted();
      await m.logConsultationStarted();
      expect(calls, [
        'load:1757617121901396:IwAR0abc',
        'track:CompleteRegistration:false',
        'track:ViewContent:false',
        'track:Subscribe:false',
        'track:ConsultationStarted:true',
      ]);
    });

    test('retrait : plus rien n’est envoyé', () async {
      final m = make();
      await m.setConsent(true);
      await m.setConsent(false);
      await m.logOnboardingCompleted();
      expect(calls.last, 'revoke');
      expect(calls.where((c) => c.startsWith('track')), isEmpty);
    });
  });

  test('textes : cookie Meta annoncé sur le web, confidentialité à jour', () {
    expect(kMetaConsentWebDetail, contains('cookie Meta'));
    expect(kMetaConsentWebText, contains('inscription'));
    expect(
      kPrivacyPolicyInAppText,
      contains('Version web (app.auryelvoyance.com)'),
    );
    expect(kPrivacyPolicyInAppText, contains('Provenance publicitaire'));
  });
}
