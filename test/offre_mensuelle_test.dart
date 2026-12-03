// Étape 5 (11/11/2026) : l'écran Tarifs propose l'offre « premier mois »
// quand Google Play la renvoie, sinon le prix normal. Jamais une offre
// gratuite prise pour une offre de lancement.

import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'package:auryel/data/purchase.dart';

PricingPhaseWrapper _phase(String prix, int micros, {int cycles = 0}) =>
    PricingPhaseWrapper(
      billingCycleCount: cycles,
      billingPeriod: 'P1M',
      formattedPrice: prix,
      priceAmountMicros: micros,
      priceCurrencyCode: 'EUR',
      recurrenceMode: cycles > 0
          ? RecurrenceMode.finiteRecurring
          : RecurrenceMode.infiniteRecurring,
    );

/// Mensuel tel que Google le renvoie : forfait de base + offres éventuelles.
List<ProductDetails> mensuelGoogle({
  bool lancement = true,
  bool essaiGratuit = false,
}) => GooglePlayProductDetails.fromProductDetails(
  ProductDetailsWrapper(
    description: 'Premium',
    name: 'Auryel Premium',
    productId: kPremiumMonthlyProductId,
    productType: ProductType.subs,
    title: 'Auryel Premium',
    subscriptionOfferDetails: [
      if (lancement)
        SubscriptionOfferDetailsWrapper(
          basePlanId: 'monthly',
          offerId: 'premier-mois',
          offerTags: const [],
          offerIdToken: 'tok-lancement',
          pricingPhases: [
            _phase('2,99 €', 2990000, cycles: 1),
            _phase('6,99 €', 6990000),
          ],
        ),
      if (essaiGratuit)
        SubscriptionOfferDetailsWrapper(
          basePlanId: 'monthly',
          offerId: 'essai',
          offerTags: const [],
          offerIdToken: 'tok-essai',
          pricingPhases: [
            _phase('Gratuit', 0, cycles: 1),
            _phase('6,99 €', 6990000),
          ],
        ),
      SubscriptionOfferDetailsWrapper(
        basePlanId: 'monthly',
        offerTags: const [],
        offerIdToken: 'tok-base',
        pricingPhases: [_phase('6,99 €', 6990000)],
      ),
    ],
  ),
);

void main() {
  // 03/12/2026 : offre « premier mois » retirée, 6,99 € partout.
  test('offre de lancement proposée par Google -> ignorée, 6,99 €', () {
    final o = choisirOffreMensuelle(mensuelGoogle())!;
    expect(o.prixPremierMois, isNull);
    expect(o.prixMensuel, '6,99 €');
    expect((o.produit as GooglePlayProductDetails).offerToken, 'tok-base');
  });

  test('pas d’offre (non éligible ou inactive) -> prix normal', () {
    final o = choisirOffreMensuelle(mensuelGoogle(lancement: false))!;
    expect(o.prixPremierMois, isNull);
    expect(o.prixMensuel, '6,99 €');
    expect((o.produit as GooglePlayProductDetails).offerToken, 'tok-base');
  });

  test('un essai gratuit n’est jamais affiché comme offre de lancement', () {
    final o = choisirOffreMensuelle(
      mensuelGoogle(lancement: false, essaiGratuit: true),
    )!;
    expect(o.prixPremierMois, isNull);
    expect((o.produit as GooglePlayProductDetails).offerToken, 'tok-base');
  });

  test('produit simple (web, iPhone) -> son prix', () {
    final p = ProductDetails(
      id: kPremiumMonthlyProductId,
      title: 'Premium',
      description: '',
      price: '6,99 €',
      rawPrice: 6.99,
      currencyCode: 'EUR',
    );
    final o = choisirOffreMensuelle([p])!;
    expect(o.prixPremierMois, isNull);
    expect(o.prixMensuel, '6,99 €');
  });

  test('aucun produit -> null', () {
    expect(choisirOffreMensuelle(const []), isNull);
  });
}
