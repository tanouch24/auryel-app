import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'package:auryel/data/purchase.dart';

// Abonnement annuel et packs (11/10/2026).
ProductDetails _p(String id, double raw, String price) => ProductDetails(
  id: id,
  title: id,
  description: '',
  price: price,
  rawPrice: raw,
  currencyCode: 'EUR',
  currencySymbol: '€',
);

void main() {
  test('équivalent mensuel de l’annuel', () {
    expect(
      yearlyMonthlyEquivalent(_p(kPremiumYearlyProductId, 39.99, '39,99 €')),
      '3,33 €/mois',
    );
    expect(yearlyMonthlyEquivalent(null), isNull);
  });

  test('les packs passent par le pipeline des consommables', () {
    // 11/11/2026 (étape 5) : consultations + anciens produits en heures.
    expect(kConsumableProductIds, {
      'auryel_consultation',
      'auryel_pack_3_consultations',
      'auryel_tirage',
      'auryel_extra_hour',
      'auryel_pack_3h',
      'auryel_pack_10h',
    });
    expect(kPremiumYearlyProductId, 'auryel_premium_yearly');
  });
}
