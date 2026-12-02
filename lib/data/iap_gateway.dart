import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

/// Abstraction TESTABLE du plugin `in_app_purchase`. Le [PurchaseController]
/// dépend UNIQUEMENT de cette interface — jamais de `InAppPurchase.instance`
/// directement — pour permettre un faux en mémoire dans les tests (aucun
/// canal de plateforme, aucun store réel).
///
/// Les types exposés (`ProductDetails`, `PurchaseDetails`,
/// `ProductDetailsResponse`, `PurchaseStatus`, `PurchaseVerificationData`)
/// sont ceux du plugin officiel — l'abstraction ne les remplace pas, elle ne
/// masque que le singleton.
abstract class IapGateway {
  /// `true` si la plateforme de paiement est prête (Play Services présents /
  /// StoreKit disponible). `false` sur un émulateur sans store, en CI, etc.
  Future<bool> isAvailable();

  /// Détails produits pour un ensemble d'identifiants. Les IDs introuvables
  /// (produit non encore activé dans la console, etc.) reviennent dans
  /// `notFoundIDs` — ce n'est PAS une erreur.
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids);

  /// Flux temps réel des mises à jour d'achat. Ne se ferme jamais tant que
  /// l'app est active. À écouter avec UNE seule souscription.
  Stream<List<PurchaseDetails>> get purchaseStream;

  /// Lance l'achat d'un produit NON CONSOMMABLE (abonnement Premium inclus —
  /// un abonnement auto-renouvelable est un non-consommable côté plugin).
  /// Le résultat arrive via [purchaseStream], pas via le retour (qui indique
  /// seulement si la demande a bien été envoyée).
  Future<bool> buyNonConsumable(ProductDetails product);

  /// Lance l'achat d'un produit CONSOMMABLE, RÉPÉTABLE (heure
  /// supplémentaire, packs, lectures). `autoConsume: false` : le plugin ne
  /// consomme RIEN tout seul (sinon l'achat serait consommé avant que le
  /// serveur l'ait vu, et perdu si le réseau coupe). La consommation se fait
  /// via [consumePurchase], UNIQUEMENT après réponse OK du serveur.
  /// Le résultat arrive via [purchaseStream].
  Future<bool> buyConsumable(ProductDetails product);

  /// Consomme un achat consommable LIVRÉ (serveur OK) : Android ->
  /// `consumePurchase` (le produit redevient achetable) ; iOS ->
  /// `completePurchase` (finishTransaction) si en attente.
  Future<void> consumePurchase(PurchaseDetails purchase);

  /// Achats encore non consommés côté store (Android : Play Billing les garde
  /// tant qu'ils ne sont pas consommés). Liste vide ailleurs : StoreKit
  /// redélivre lui-même les transactions non finies sur [purchaseStream].
  Future<List<PurchaseDetails>> queryUnconsumedPurchases();

  /// Finalise un achat livré (`purchased` / `restored`). À appeler UNIQUEMENT
  /// après livraison effective du contenu (ici : après un verify backend 200).
  Future<void> completePurchase(PurchaseDetails purchase);

  /// Redemande la livraison de tous les achats non consommables. Les
  /// événements reviennent via [purchaseStream] avec le statut `restored`.
  Future<void> restorePurchases();
}

/// Implémentation réelle : fine enveloppe autour de `InAppPurchase.instance`.
class InAppPurchaseGateway implements IapGateway {
  InAppPurchaseGateway({InAppPurchase? iap})
    : _iap = iap ?? InAppPurchase.instance;

  final InAppPurchase _iap;

  @override
  Future<bool> isAvailable() => _iap.isAvailable();

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) =>
      _iap.queryProductDetails(ids);

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _iap.purchaseStream;

  @override
  Future<bool> buyNonConsumable(ProductDetails product) async {
    // Passage mensuel <-> annuel sur Android (02/12/2026) : sans
    // ChangeSubscriptionParam, Google ouvre un 2e abonnement et facture les
    // deux. On remplace l'ancien, au prorata du temps restant.
    if (product is GooglePlayProductDetails) {
      final old = await _ancienPremiumAndroid(product.id);
      if (old != null) {
        return _iap.buyNonConsumable(
          purchaseParam: GooglePlayPurchaseParam(
            productDetails: product,
            changeSubscriptionParam: ChangeSubscriptionParam(
              oldPurchaseDetails: old,
              replacementMode: ReplacementMode.withTimeProration,
            ),
          ),
        );
      }
    }
    return _iap.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
    );
  }

  /// L'autre formule Premium déjà active sur ce compte Google, sinon `null`.
  Future<GooglePlayPurchaseDetails?> _ancienPremiumAndroid(String newId) async {
    const premium = {'auryel_premium_monthly', 'auryel_premium_yearly'};
    if (!premium.contains(newId)) return null;
    try {
      final resp = await _iap
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
          .queryPastPurchases();
      for (final p in resp.pastPurchases) {
        if (p.productID != newId &&
            premium.contains(p.productID) &&
            p.status != PurchaseStatus.error &&
            p.status != PurchaseStatus.canceled) {
          return p;
        }
      }
    } catch (_) {}
    return null;
  }

  @override
  Future<bool> buyConsumable(ProductDetails product) => _iap.buyConsumable(
    purchaseParam: PurchaseParam(productDetails: product),
    autoConsume: false,
  );

  @override
  Future<void> consumePurchase(PurchaseDetails purchase) async {
    if (purchase is GooglePlayPurchaseDetails) {
      final result = await _iap
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
          .consumePurchase(purchase);
      if (result.responseCode != BillingResponse.ok) {
        throw StateError('consume_failed:${result.responseCode}');
      }
      return;
    }
    if (purchase.pendingCompletePurchase) {
      await _iap.completePurchase(purchase);
    }
  }

  @override
  Future<List<PurchaseDetails>> queryUnconsumedPurchases() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const <PurchaseDetails>[];
    }
    final resp = await _iap
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
        .queryPastPurchases();
    return List<PurchaseDetails>.of(resp.pastPurchases);
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) =>
      _iap.completePurchase(purchase);

  @override
  Future<void> restorePurchases() => _iap.restorePurchases();
}

/// Version web (navigateur) : aucun achat intégré possible hors Google Play /
/// App Store. Le magasin est déclaré indisponible (`storeUnavailable`) ; un
/// futur paiement web (Stripe) remplacera cette passerelle. Aucun canal
/// plateforme n'est appelé.
class WebUnavailableIapGateway implements IapGateway {
  const WebUnavailableIapGateway();

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(
        productDetails: const <ProductDetails>[],
        notFoundIDs: ids.toList(),
      );

  @override
  Stream<List<PurchaseDetails>> get purchaseStream =>
      const Stream<List<PurchaseDetails>>.empty();

  @override
  Future<bool> buyNonConsumable(ProductDetails product) async => false;

  @override
  Future<bool> buyConsumable(ProductDetails product) async => false;

  @override
  Future<void> consumePurchase(PurchaseDetails purchase) async {}

  @override
  Future<List<PurchaseDetails>> queryUnconsumedPurchases() async =>
      const <PurchaseDetails>[];

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {}

  @override
  Future<void> restorePurchases() async {}
}
