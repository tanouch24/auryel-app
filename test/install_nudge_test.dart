import 'package:auryel/config/app_mode.dart';
import 'package:auryel/screens/onboarding/email_auth_screen.dart';
import 'package:auryel/web/install_nudge.dart';
import 'package:auryel/web/web_push_logic.dart';
import 'package:auryel/widgets/install_nudge_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Web, iPhone pas installé : le guide propose l'ajout à l'écran d'accueil
// après 10 min de discussion (19/10/2026).
const _safari26 =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 '
    'Safari/604.1';
const _safari18 =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 '
    'Safari/604.1';

void main() {
  final now = DateTime(2026, 10, 19, 21);

  bool decide({
    WebPushStep step = WebPushStep.installIos,
    bool distress = false,
    int consumedMin = 10,
    int sinceMin = 0,
    int count = 0,
    String? day,
  }) => shouldShowInstallNudge(
    step: step,
    distress: distress,
    consumed: Duration(minutes: consumedMin),
    sinceFirstMessage: Duration(minutes: sinceMin),
    shownCount: count,
    lastShownDay: day,
    now: now,
  );

  test('après 10 min de discussion, iPhone pas installé', () {
    expect(decide(), isTrue);
    expect(decide(consumedMin: 9), isFalse);
    expect(decide(consumedMin: 0, sinceMin: 10), isTrue, reason: 'à défaut');
    expect(decide(step: WebPushStep.enabled), isFalse);
    expect(decide(step: WebPushStep.enable), isFalse, reason: 'installé');
  });

  test('jamais en détresse, 1 fois par jour, 3 fois en tout', () {
    expect(decide(distress: true), isFalse);
    expect(decide(day: nudgeDay(now)), isFalse);
    expect(decide(day: '2026-10-18', count: 2), isTrue);
    expect(decide(count: 3), isFalse);
  });

  test('texte du guide, avec ou sans prénom, sans écriture inclusive', () {
    final t = installNudgeText('Léa');
    expect(t, startsWith('Au fait, Léa : pour que je puisse t’écrire'));
    expect(t, endsWith('C’est rapide :'));
    expect(installNudgeText(null), startsWith('Au fait :'));
    expect(t.contains('·'), isFalse);
  });

  test('pas-à-pas adapté au navigateur (3 lignes)', () {
    expect(
      installNudgeSteps(WebDeviceKind.iosChrome, '').first,
      'Touche le carré avec la flèche, à droite de l’adresse.',
    );
    expect(
      installNudgeSteps(WebDeviceKind.iosSafari, _safari26).first,
      contains('•••'),
    );
    expect(
      installNudgeSteps(WebDeviceKind.iosSafari, _safari18).first,
      'Touche le carré avec la flèche, en bas.',
    );
    for (final d in WebDeviceKind.values) {
      expect(installNudgeSteps(d, _safari26).length, lessThanOrEqualTo(3));
    }
    expect(installNudgeOffersSafari(WebDeviceKind.iosChrome), isFalse);
    expect(installNudgeOffersSafari(WebDeviceKind.iosSafari), isTrue);
  });

  test('compteur : jour et nombre gardés', () async {
    SharedPreferences.setMockInitialValues({});
    const p = InstallNudgePrefs();
    expect(await p.read(), (0, null));
    await p.markShown(now);
    expect(await p.read(), (1, '2026-10-19'));
  });

  testWidgets('bulle du guide : Safari, Comment faire, Plus tard', (t) async {
    var safari = 0, howTo = 0, later = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: InstallNudgeBubble(
              text: installNudgeText('Léa'),
              steps: installNudgeSteps(WebDeviceKind.iosSafari, _safari26),
              onOpenSafari: () => safari++,
              onHowTo: () => howTo++,
              onLater: () => later++,
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('Au fait, Léa'), findsOneWidget);
    await t.tap(find.byKey(const Key('chat-install-nudge-safari')));
    await t.tap(find.byKey(const Key('chat-install-nudge-howto')));
    await t.tap(find.byKey(const Key('chat-install-nudge-later')));
    expect((safari, howTo, later), (1, 1, 1));
  });

  testWidgets('connexion après « Ouvrir dans Safari » : consigne claire', (
    t,
  ) async {
    // Écran seul, sans l'état de l'appli : on teste la consigne, pas le lien
    // « Continuer sans compte » (désormais aussi sur Android, 21/12/2026).
    debugSetWebSansCompte(false);
    addTearDown(() => debugSetWebSansCompte(null));
    await t.pumpWidget(
      const MaterialApp(home: EmailAuthScreen(notice: kSafariLoginNotice)),
    );
    expect(find.byKey(const Key('email-auth-notice')), findsOneWidget);
    expect(find.textContaining('Connecte-toi avec ton e-mail'), findsOneWidget);
  });
}
