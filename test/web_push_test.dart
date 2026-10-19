import 'dart:convert';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/screens/web_push_screen.dart';
import 'package:auryel/web/wa_code.dart';
import 'package:auryel/web/web_push_logic.dart';
import 'package:auryel/web/web_push_prefs.dart';
import 'package:auryel/widgets/web_push_home_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _iphoneSafari =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 '
    'Safari/604.1';
const _iphoneChrome =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/126.0 Mobile/15E148 '
    'Safari/604.1';
const _ipad =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 '
    '(KHTML, like Gecko) Version/17.5 Safari/605.1.15';
const _iphoneSafari26 =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 '
    'Safari/604.1';
const _iphoneSafari18 =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 '
    'Safari/604.1';
const _iphoneFirefox =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) FxiOS/139.0 Mobile/15E148 '
    'Safari/605.1.15';
const _iphoneEdge =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 EdgiOS/137.0 '
    'Mobile/15E148 Safari/605.1.15';
const _iphoneInstagram =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Instagram '
    '385.0.0.24.84 (iPhone15,3; iOS 18_5; fr_FR; fr; scale=3.00; '
    '1290x2796; 754268271)';
const _iphoneFacebook =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 '
    '[FBAN/FBIOS;FBAV/512.0.0.45.103;FBBV/723587181;FBDV/iPhone15,3;'
    'FBMD/iPhone;FBSN/iOS;FBSV/18.5;FBSS/3;FBCR/;FBID/phone;FBLC/fr_FR;'
    'FBOP/80]';
const _mac =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 '
    '(KHTML, like Gecko) Version/18.5 Safari/605.1.15';
const _android =
    'Mozilla/5.0 (Linux; Android 14; SM-A075F) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36';
const _desktop =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0 Safari/537.36';

void main() {
  group('détection de l’appareil', () {
    test('iPhone Safari / autre navigateur / iPad / Android / ordinateur', () {
      expect(detectWebDevice(_iphoneSafari), WebDeviceKind.iosSafari);
      expect(detectWebDevice(_iphoneChrome), WebDeviceKind.iosChrome);
      expect(
        detectWebDevice(_ipad, maxTouchPoints: 5),
        WebDeviceKind.iosSafari,
      );
      expect(detectWebDevice(_ipad), WebDeviceKind.desktop);
      expect(detectWebDevice(_android), WebDeviceKind.android);
      expect(detectWebDevice(_desktop), WebDeviceKind.desktop);
      expect(detectWebDevice(''), WebDeviceKind.desktop);
    });
  });

  group('détection (vrais UA, 19/10/2026)', () {
    test('Safari 18 / 26, Chrome, Firefox, Edge, Instagram, Facebook', () {
      expect(detectWebDevice(_iphoneSafari18), WebDeviceKind.iosSafari);
      expect(detectWebDevice(_iphoneSafari26), WebDeviceKind.iosSafari);
      expect(detectWebDevice(_iphoneChrome), WebDeviceKind.iosChrome);
      expect(detectWebDevice(_iphoneFirefox), WebDeviceKind.iosOtherBrowser);
      expect(detectWebDevice(_iphoneEdge), WebDeviceKind.iosOtherBrowser);
      expect(detectWebDevice(_iphoneInstagram), WebDeviceKind.iosInAppBrowser);
      expect(detectWebDevice(_iphoneFacebook), WebDeviceKind.iosInAppBrowser);
      expect(detectWebDevice(_android), WebDeviceKind.android);
      expect(detectWebDevice(_mac), WebDeviceKind.desktop);
      // Tous les iPhone non installés passent par la page d'ajout.
      for (final ua in [
        _iphoneSafari18,
        _iphoneChrome,
        _iphoneFirefox,
        _iphoneInstagram,
        _iphoneFacebook,
      ]) {
        expect(webPushStep(WebPushEnv(userAgent: ua)), WebPushStep.installIos);
      }
    });
  });

  group('lien Safari / lien à copier', () {
    test('adresse fixe, chemin simple, seuls ?wa= et from=wa-safari', () {
      expect(
        webShareLink(waCode: 'Ab_9-x').toString(),
        'https://app.auryelvoyance.com/?wa=Ab_9-x&from=wa-safari',
      );
      expect(
        webShareLink().toString(),
        'https://app.auryelvoyance.com/?from=wa-safari',
      );
      expect(
        safariOpenUrl(waCode: 'abc123'),
        'x-safari-https://app.auryelvoyance.com/?wa=abc123&from=wa-safari',
      );
      expect(
        safariOpenUrl(),
        'x-safari-https://app.auryelvoyance.com/?from=wa-safari',
      );
    });

    test('rien d’injecté : code douteux ou chemin bizarre ignorés', () {
      for (final bad in [
        'a&b=1',
        'abc#x',
        '<script>',
        'a b',
        '',
        'x' * 65,
        'abc?paiement=ok',
      ]) {
        expect(
          safariOpenUrl(waCode: bad),
          'x-safari-https://app.auryelvoyance.com/?from=wa-safari',
          reason: bad,
        );
      }
      expect(
        webShareLink(path: '//evil.example/x', waCode: 'ok1').toString(),
        'https://app.auryelvoyance.com/?wa=ok1&from=wa-safari',
      );
      expect(
        webShareLink(path: '/a?b=1').toString(),
        'https://app.auryelvoyance.com/?from=wa-safari',
      );
      final u = Uri.parse(
        safariOpenUrl(waCode: 'k1').substring('x-safari-'.length),
      );
      expect(u.host, 'app.auryelvoyance.com');
      expect(u.queryParameters, {'wa': 'k1', 'from': 'wa-safari'});
      expect(arrivedFromWaSafari(u), isTrue);
      expect(stripQueryParams(u, kWebLaunchParams).query, isEmpty);
    });
  });

  group('Safari iOS 26', () {
    test('version lue dans Version/, pas dans iPhone OS', () {
      expect(safariMajorVersion(_iphoneSafari26), 26);
      expect(safariMajorVersion(_iphoneSafari), 17);
      expect(safariMajorVersion(_android), isNull);
      expect(usesIos26SafariBar(_iphoneSafari26), isTrue);
      expect(usesIos26SafariBar(_iphoneSafari), isFalse);
      expect(usesIos26SafariBar(_iphoneChrome), isFalse);
    });
  });

  group('étape proposée', () {
    test('iPhone non installé : gestes d’installation, même si push', () {
      expect(
        webPushStep(
          const WebPushEnv(
            userAgent: _iphoneSafari,
            pushSupported: true,
            permission: 'default',
          ),
        ),
        WebPushStep.installIos,
      );
    });

    test('iPhone installé : activer, puis activé', () {
      const base = WebPushEnv(
        userAgent: _iphoneSafari,
        standalone: true,
        pushSupported: true,
        permission: 'default',
      );
      expect(webPushStep(base), WebPushStep.enable);
      expect(
        webPushStep(
          const WebPushEnv(
            userAgent: _iphoneSafari,
            standalone: true,
            pushSupported: true,
            permission: 'granted',
          ),
        ),
        WebPushStep.enabled,
      );
    });

    test('iPhone installé sans push (iOS < 16.4) : non pris en charge', () {
      expect(
        webPushStep(
          const WebPushEnv(userAgent: _iphoneSafari, standalone: true),
        ),
        WebPushStep.unsupported,
      );
    });

    test('Android : installer tant que pas installé, sauf déjà activé', () {
      expect(
        webPushStep(
          const WebPushEnv(
            userAgent: _android,
            pushSupported: true,
            permission: 'default',
          ),
        ),
        WebPushStep.installAndroid,
      );
      expect(
        webPushStep(
          const WebPushEnv(
            userAgent: _android,
            pushSupported: true,
            permission: 'granted',
          ),
        ),
        WebPushStep.enabled,
      );
      expect(
        webPushStep(
          const WebPushEnv(
            userAgent: _android,
            standalone: true,
            pushSupported: true,
            permission: 'default',
          ),
        ),
        WebPushStep.enable,
      );
    });

    test('ordinateur : activer / refusé / non pris en charge', () {
      expect(
        webPushStep(
          const WebPushEnv(
            userAgent: _desktop,
            pushSupported: true,
            permission: 'default',
          ),
        ),
        WebPushStep.enable,
      );
      expect(
        webPushStep(
          const WebPushEnv(
            userAgent: _desktop,
            pushSupported: true,
            permission: 'denied',
          ),
        ),
        WebPushStep.denied,
      );
      expect(
        webPushStep(const WebPushEnv(userAgent: _desktop)),
        WebPushStep.unsupported,
      );
    });
  });

  group('carte d’accueil', () {
    final now = DateTime(2026, 10, 19, 12);

    test('visible tant que rien n’est fait', () {
      expect(
        shouldShowWebPushCard(step: WebPushStep.installIos, now: now),
        isTrue,
      );
      expect(shouldShowWebPushCard(step: WebPushStep.enable, now: now), isTrue);
    });

    test('jamais en détresse, ni activé / refusé / non pris en charge', () {
      expect(
        shouldShowWebPushCard(
          step: WebPushStep.installIos,
          now: now,
          distress: true,
        ),
        isFalse,
      );
      for (final s in [
        WebPushStep.enabled,
        WebPushStep.denied,
        WebPushStep.unsupported,
      ]) {
        expect(shouldShowWebPushCard(step: s, now: now), isFalse);
      }
    });

    test('fermée : revient après 3 jours, pas avant', () {
      expect(
        shouldShowWebPushCard(
          step: WebPushStep.enable,
          now: now,
          dismissedAt: now.subtract(const Duration(days: 2, hours: 23)),
        ),
        isFalse,
      );
      expect(
        shouldShowWebPushCard(
          step: WebPushStep.enable,
          now: now,
          dismissedAt: now.subtract(const Duration(days: 3)),
        ),
        isTrue,
      );
    });

    test(
      'mémoire locale : fermeture et page d’accueil une seule fois',
      () async {
        SharedPreferences.setMockInitialValues({});
        const prefs = WebPushPrefs();
        expect(await prefs.dismissedAt(), isNull);
        await prefs.dismiss(now);
        expect(await prefs.dismissedAt(), now);
        expect(await prefs.takeIntro(), isTrue);
        expect(await prefs.takeIntro(), isFalse);
      },
    );
  });

  group('adresse d’arrivée', () {
    test('notification : ?notif=<type>&notif_advisor=…', () {
      expect(
        notificationDataFromUri(
          Uri.parse(
            'https://app.auryelvoyance.com/?notif=personal_guidance'
            '&notif_advisor=selena',
          ),
        ),
        {'type': 'personal_guidance', 'advisor': 'selena'},
      );
      expect(
        notificationDataFromUri(Uri.parse('https://app.auryelvoyance.com/')),
        isNull,
      );
    });

    test('nettoyage : paiement, notif, wa retirés, le reste gardé', () {
      expect(
        stripQueryParams(
          Uri.parse(
            'https://app.auryelvoyance.com/?notif=moon_phase'
            '&notif_advisor=x&wa=AB12&keep=1#/',
          ),
          kWebLaunchParams,
        ).toString(),
        'https://app.auryelvoyance.com/?keep=1#/',
      );
      final plain = Uri.parse('https://app.auryelvoyance.com/');
      expect(
        identical(stripQueryParams(plain, kWebLaunchParams), plain),
        isTrue,
      );
    });
  });

  group('code WhatsApp ?wa=', () {
    final now = DateTime(2026, 10, 19);

    test('lecture et validation', () {
      expect(parseWaCode(Uri.parse('https://a.com/?wa=Ab-12_x')), 'Ab-12_x');
      expect(parseWaCode(Uri.parse('https://a.com/?wa=%3Cscript%3E')), isNull);
      expect(parseWaCode(Uri.parse('https://a.com/?wa=')), isNull);
      expect(parseWaCode(Uri.parse('https://a.com/')), isNull);
    });

    test('valable 7 jours', () {
      expect(
        validWaCode('A1', now.subtract(const Duration(days: 6)), now),
        'A1',
      );
      expect(
        validWaCode(
          'A1',
          now.subtract(const Duration(days: 7, minutes: 1)),
          now,
        ),
        isNull,
      );
      expect(validWaCode(null, now, now), isNull);
    });

    test('stockage : gardé, relu, expiré puis effacé', () async {
      SharedPreferences.setMockInitialValues({});
      await WaCodeStore.load(fromUrl: 'C0DE', now: now);
      expect(WaCodeStore.current, 'C0DE');
      WaCodeStore.current = null;
      await WaCodeStore.load(now: now.add(const Duration(days: 6)));
      expect(WaCodeStore.current, 'C0DE');
      await WaCodeStore.load(now: now.add(const Duration(days: 8)));
      expect(WaCodeStore.current, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(WaCodeStore.codeKey), isNull);
    });

    test('iPhone Safari non installé + code : page d’installation', () {
      const iphone = WebPushEnv(userAgent: _iphoneSafari);
      expect(shouldOpenPushGuideForWa('C0DE', iphone), isTrue);
      expect(shouldOpenPushGuideForWa(null, iphone), isFalse);
      expect(
        shouldOpenPushGuideForWa(
          'C0DE',
          const WebPushEnv(userAgent: _iphoneSafari, standalone: true),
        ),
        isFalse,
      );
      expect(
        shouldOpenPushGuideForWa('C0DE', const WebPushEnv(userAgent: _android)),
        isFalse,
      );
    });

    // 19/10/2026 : Android peut désormais porter un code (referrer Play) ;
    // sans code chargé (iOS natif, arrivée normale), rien n'est envoyé.
    test('sans code d’arrivée : l’inscription n’envoie pas wa_code', () async {
      WaCodeStore.current = null;
      Map<String, dynamic>? body;
      final api = AuthApi(
        ApiClient(
          baseUrl: 'http://test.local',
          httpClient: MockClient((req) async {
            body = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({'token': 't'}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      );
      await api.registerWithPassword('a@b.fr', 'motdepasse1');
      expect(body, {'email': 'a@b.fr', 'password': 'motdepasse1'});
    });
  });

  group('écrans', () {
    Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

    testWidgets('iPhone non installé : les 2 gestes', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WebPushScreen(
            envReader: () => const WebPushEnv(userAgent: _iphoneSafari),
          ),
        ),
      );
      expect(find.byKey(const Key('web-push-ios-steps')), findsOneWidget);
      expect(find.text('Touche le bouton Partager'), findsOneWidget);
      expect(find.text('Choisis « Sur l’écran d’accueil »'), findsOneWidget);
      expect(find.text('Activer mes notifications'), findsNothing);
    });

    testWidgets('iPhone iOS 26 : menu de la barre d’adresse, 3 gestes', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WebPushScreen(
            envReader: () => const WebPushEnv(userAgent: _iphoneSafari26),
          ),
        ),
      );
      expect(find.byKey(const Key('web-push-ios26-step1')), findsOneWidget);
      expect(find.text('Choisis « Partager »'), findsOneWidget);
      expect(find.text('Puis « Sur l’écran d’accueil »'), findsOneWidget);
      expect(find.text('Touche le bouton Partager'), findsNothing);
    });

    testWidgets('la page ne se ferme jamais toute seule', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: const Scaffold(body: Text('accueil')),
          routes: const {},
          builder: (context, child) => child!,
        ),
      );
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => WebPushScreen(
            envReader: () => const WebPushEnv(userAgent: _iphoneSafari26),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 30));
      expect(find.byType(WebPushScreen), findsOneWidget);
    });

    testWidgets('« Plus tard » ferme la page et met la carte en pause', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('accueil'))),
      );
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => WebPushScreen(
            envReader: () => const WebPushEnv(userAgent: _iphoneSafari26),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('web-push-later')));
      await tester.tap(find.byKey(const Key('web-push-later')));
      await tester.pumpAndSettle();
      expect(find.byType(WebPushScreen), findsNothing);
      expect(await const WebPushPrefs().dismissedAt(), isNotNull);
    });

    testWidgets('iPhone Safari : bénéfices, étape 0, gestes', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WebPushScreen(
            envReader: () => const WebPushEnv(userAgent: _iphoneSafari26),
            guideNameReader: () => 'Séléna',
          ),
        ),
      );
      expect(find.byKey(const Key('web-push-benefits')), findsOneWidget);
      expect(find.text('20 minutes offertes avec Séléna'), findsOneWidget);
      expect(find.text('Une lecture offerte chaque jour'), findsOneWidget);
      expect(find.byKey(const Key('web-push-step0')), findsOneWidget);
      expect(find.byKey(const Key('web-push-open-safari')), findsOneWidget);
      expect(find.byKey(const Key('web-push-ios-steps')), findsOneWidget);
      expect(find.text('Touche ••• en bas à droite'), findsOneWidget);
      expect(find.text('Touche « Ajouter »'), findsOneWidget);
    });

    testWidgets('Ouvrir dans Safari : x-safari, puis gestes si rien', (
      tester,
    ) async {
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: WebPushScreen(
            envReader: () => const WebPushEnv(userAgent: _iphoneSafari26),
            urlOpener: opened.add,
            visibilityReader: () => true,
            waCodeReader: () => 'abc123',
          ),
        ),
      );
      expect(find.byKey(const Key('web-push-safari-fallback')), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('web-push-open-safari')));
      await tester.tap(find.byKey(const Key('web-push-open-safari')));
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();
      expect(opened, [
        'x-safari-https://app.auryelvoyance.com/?wa=abc123&from=wa-safari',
      ]);
      expect(find.byKey(const Key('web-push-safari-fallback')), findsOneWidget);
      expect(find.byKey(const Key('web-push-copy-link')), findsOneWidget);
    });

    testWidgets('Safari ouvert (page cachée) : pas de gestes manuels', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WebPushScreen(
            envReader: () => const WebPushEnv(userAgent: _iphoneSafari26),
            urlOpener: (_) {},
            visibilityReader: () => false,
          ),
        ),
      );
      await tester.ensureVisible(find.byKey(const Key('web-push-open-safari')));
      await tester.tap(find.byKey(const Key('web-push-open-safari')));
      await tester.pump(const Duration(milliseconds: 1600));
      expect(find.byKey(const Key('web-push-safari-fallback')), findsNothing);
    });

    testWidgets('Chrome iPhone : Partager en haut, sans étape 0', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WebPushScreen(
            envReader: () => const WebPushEnv(userAgent: _iphoneChrome),
          ),
        ),
      );
      expect(find.byKey(const Key('web-push-chrome-steps')), findsOneWidget);
      expect(find.text('Touche le carré avec la flèche'), findsOneWidget);
      expect(find.byKey(const Key('web-push-step0')), findsNothing);
    });

    testWidgets('Instagram / Firefox : d’abord Safari', (tester) async {
      for (final ua in [_iphoneInstagram, _iphoneFirefox]) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(ua),
            home: WebPushScreen(envReader: () => WebPushEnv(userAgent: ua)),
          ),
        );
        expect(find.byKey(const Key('web-push-leave-browser')), findsOneWidget);
        expect(find.byKey(const Key('web-push-ios-steps')), findsNothing);
      }
    });

    testWidgets('installé : jamais de bouton Safari', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WebPushScreen(
            envReader: () => const WebPushEnv(
              userAgent: _iphoneSafari26,
              standalone: true,
              pushSupported: true,
              permission: 'default',
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('web-push-open-safari')), findsNothing);
    });

    test('accueil : délai avant ouverture', () {
      expect(kWebPushIntroDelay, greaterThan(Duration.zero));
    });

    test('page d’arrivée : vue seulement une fois affichée', () async {
      SharedPreferences.setMockInitialValues({});
      const prefs = WebPushPrefs();
      expect(await prefs.hasShownIntro(), isFalse);
      expect(await prefs.hasShownIntro(), isFalse);
      await prefs.markIntroShown();
      expect(await prefs.hasShownIntro(), isTrue);
    });

    testWidgets('installé : bouton Activer', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WebPushScreen(
            envReader: () => const WebPushEnv(
              userAgent: _iphoneSafari,
              standalone: true,
              pushSupported: true,
              permission: 'default',
            ),
          ),
        ),
      );
      expect(find.text('Activer mes notifications'), findsOneWidget);
    });

    testWidgets('Android : Installer via l’invite du navigateur', (
      tester,
    ) async {
      var prompted = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: WebPushScreen(
            envReader: () => const WebPushEnv(
              userAgent: _android,
              pushSupported: true,
              permission: 'default',
              canPromptInstall: true,
            ),
            installPrompter: () async {
              prompted++;
              return 'accepted';
            },
          ),
        ),
      );
      await tester.tap(find.text('Installer'));
      await tester.pumpAndSettle();
      expect(prompted, 1);
      expect(find.byKey(const Key('web-push-message')), findsOneWidget);
    });

    testWidgets('carte d’accueil : fermée puis cachée', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        host(
          WebPushHomeCard(
            envReader: () => const WebPushEnv(userAgent: _iphoneSafari),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('web-push-home-card')), findsOneWidget);
      await tester.tap(find.byKey(const Key('web-push-home-card-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('web-push-home-card')), findsNothing);
      expect(await const WebPushPrefs().dismissedAt(), isNotNull);
    });
  });
}
