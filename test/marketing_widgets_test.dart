import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/config/ads_config.dart';
import 'package:auryel/widgets/locked_reply_bubble.dart';
import 'package:auryel/widgets/open_offer_sheet.dart';

// Marketing in-app (09/10/2026) : réponse en suspens et offre à l'ouverture.
void main() {
  // Tests historiques : publicités actives (comportement avant 11/10).
  setUp(() => debugSetAdsEnabled(true));
  tearDown(() => debugSetAdsEnabled(null));

  testWidgets('offre à l’ouverture : pubs coupées -> pas « Sans publicité »', (
    t,
  ) async {
    debugSetAdsEnabled(false);
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: OpenOfferSheet(guideName: 'Orion')),
      ),
    );
    expect(
      find.text('4 h avec Orion chaque mois · Résiliable à tout moment'),
      findsOneWidget,
    );
    expect(find.textContaining('publicité'), findsNothing);
  });

  testWidgets('offre à l’ouverture : pubs actives -> « Sans publicité »', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: OpenOfferSheet(guideName: 'Orion')),
      ),
    );
    expect(find.textContaining('Sans publicité'), findsOneWidget);
  });

  testWidgets('réponse en suspens : 1re phrase lisible + bouton', (t) async {
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LockedReplyBubble(
            guideName: 'Séléna',
            firstSentence: 'Je ne le vois pas revenir pour l’instant.',
            onUnlock: () => taps++,
          ),
        ),
      ),
    );
    expect(
      find.text('Je ne le vois pas revenir pour l’instant.'),
      findsOneWidget,
    );
    expect(find.text('Séléna a une réponse pour toi'), findsOneWidget);
    await t.tap(find.byKey(const Key('locked-reply-unlock')));
    expect(taps, 1);
  });

  test('aperçu serveur : rien sans id ni phrase', () {
    expect(ConsultationTeaser.fromJson({'eligible': true}).eligible, isFalse);
    final ok = ConsultationTeaser.fromJson({
      'eligible': true,
      'teaser_id': 'abc',
      'first_sentence': 'Un.',
    });
    expect(ok.eligible, isTrue);
    expect(ok.firstSentence, 'Un.');
  });

  testWidgets('offre à l’ouverture : guide et prix réel, sans barré', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: OpenOfferSheet(guideName: 'Orion')),
      ),
    );
    expect(find.text('Orion t’attend'), findsOneWidget);
    expect(find.text('OFFRE EXCEPTIONNELLE'), findsNothing);
    expect(find.textContaining('29,99 €', findRichText: true), findsNothing);
    expect(find.textContaining('6,99 €', findRichText: true), findsOneWidget);
    expect(find.byKey(const Key('open-offer-cta')), findsOneWidget);
  });
}
