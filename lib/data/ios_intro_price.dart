// Prix du premier mois sur iPhone (18/11/2026).
//
// Sur Android, l'offre « premier mois » arrive avec le produit (phases de
// prix Google Play). Sur iPhone, le module d'achat (StoreKit 2) ne donne pas
// l'offre de lancement : on la lit avec la requête produit StoreKit 1, qui
// la fournit (`introductoryPrice`). Le prix vient TOUJOURS d'Apple.

import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart'
    show SK2Product;
import 'package:in_app_purchase_storekit/store_kit_wrappers.dart';

/// Lit le prix du premier mois d'un abonnement iPhone (« 2,99 € »), ou
/// `null` (pas d'offre, offre gratuite, panne).
/// 03/12/2026 : l'offre « premier mois » est retirée, 6,99 € partout.
const bool kAfficherPremierMois = false;

typedef IntroPriceReader = Future<String?> Function(String productId);

/// Dit si la personne a encore droit à l'offre de lancement (02/12/2026,
/// audit H2) : un ancien abonné ne l'a plus et paierait le prix normal.
typedef IntroEligibilityReader = Future<bool> Function(String productId);

/// « 2,99 € » à partir du prix Apple (« 2.99 ») et du symbole de la devise.
String formaterPrixApple(String prix, String symbole) {
  final v = double.tryParse(prix.trim());
  if (v == null) return '$prix $symbole'.trim();
  return '${v.toStringAsFixed(2).replaceAll('.', ',')} $symbole'.trim();
}

/// Retient l'offre seulement si elle ressemble à « 1 mois moins cher, payé
/// au mois » (pas d'essai gratuit, pas de paiement d'avance).
String? prixPremierMoisDepuis(SKProductWrapper produit) {
  final intro = produit.introductoryPrice;
  if (intro == null) return null;
  if (intro.paymentMode != SKProductDiscountPaymentMode.payAsYouGo) {
    return null;
  }
  final mois =
      intro.subscriptionPeriod.unit == SKSubscriptionPeriodUnit.month &&
      intro.subscriptionPeriod.numberOfUnits == 1 &&
      intro.numberOfPeriods == 1;
  if (!mois) return null;
  final offre = double.tryParse(intro.price);
  final normal = double.tryParse(produit.price);
  if (offre == null || offre <= 0) return null;
  if (normal != null && offre >= normal) return null;
  final symbole = intro.priceLocale.currencySymbol.isNotEmpty
      ? intro.priceLocale.currencySymbol
      : intro.priceLocale.currencyCode;
  return formaterPrixApple(intro.price, symbole);
}

/// Lecture réelle (iPhone) : requête produit StoreKit 1, jamais bloquante.
Future<String?> lirePrixPremierMoisApple(String productId) async {
  try {
    final rep = await SKRequestMaker()
        .startProductRequest(<String>[productId])
        .timeout(const Duration(seconds: 8));
    for (final p in rep.products) {
      if (p.productIdentifier == productId) return prixPremierMoisDepuis(p);
    }
  } catch (_) {}
  return null;
}

/// Éligibilité réelle (iPhone) : StoreKit 2 (`isEligibleForIntroOffer`).
/// Toute panne ou réponse inconnue vaut « non » : on n'affiche jamais un prix
/// de premier mois que la personne ne paierait pas.
Future<bool> lireEligibiliteOffreApple(String productId) async {
  try {
    return await SK2Product.isIntroductoryOfferEligible(
      productId,
    ).timeout(const Duration(seconds: 8));
  } catch (_) {
    return false;
  }
}
