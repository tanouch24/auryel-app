import 'consultation.dart' show QuotaDto;

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

/// Identifiant du produit d'abonnement Premium — tel qu'il est enregistré côté
/// stores (Google Play Console / App Store Connect) ET tel que l'attend le
/// backend (`_MOBILE_SUB_PRODUCT_IDS`).
///
/// AUCUN prix ici : le prix affiché vient toujours de `ProductDetails.price`
/// (résolu par le store selon la région de l'utilisateur).
///
/// L'achat consommable « 1 heure supplémentaire » a son propre identifiant
/// [kExtraHourProductId] et son propre endpoint (`POST /api/billing/purchase`).
const String kPremiumMonthlyProductId = 'auryel_premium_monthly';

/// Abonnement annuel (11/10/2026) : 4 h rechargées chaque mois pendant un an.
const String kPremiumYearlyProductId = 'auryel_premium_yearly';

/// Audit C44 (02/12/2026) : quand le magasin ne répond pas, AUCUN montant
/// écrit en dur (il pourrait être faux : devise, pays, prix changé). L'achat
/// est de toute façon impossible tant que le magasin ne répond pas.
const String kPremiumFallbackPriceLabel = 'Prix indiqué au paiement';

/// Libellé « prix sans montant » des formules dont le magasin n'a pas donné
/// le prix.
const String kPrixMagasinIndisponible = 'Prix indiqué au paiement';

// 10/11/2026 (plan 90 jours, étape 3, corrections légales) : plus de prix
// barré « 29,99 € » ni de badge « OFFRE EXCEPTIONNELLE » (règle Omnibus : un
// prix barré doit être le plus bas des 30 jours précédant la baisse). Seul le
// prix réel du Store est affiché.

/// Prix Store avec un libellé de secours explicite si Google Play est
/// momentanément indisponible.
String premiumPriceLabel(ProductDetails? product) {
  final price = product?.price.trim();
  if (price == null || price.isEmpty || price == 'NaN' || price == '0') {
    return kPremiumFallbackPriceLabel;
  }
  return '$price/mois';
}

/// Prix MENSUEL réel de l'abonnement (audit C21) : jamais le prix du premier
/// mois, que Google Play peut annoncer comme prix du produit.
String prixMensuelLabel(OffreMensuelle? offre, ProductDetails? product) {
  final mensuel = offre?.prixMensuel.trim();
  if (mensuel != null && mensuel.isNotEmpty && mensuel != 'NaN') {
    return '$mensuel/mois';
  }
  return premiumPriceLabel(product);
}

/// Identifiant du produit CONSOMMABLE « 1 heure supplémentaire » — tel qu'il
/// est enregistré dans Google Play Console ET tel que l'attend le backend
/// (`_MOBILE_CONSUMABLE_PRODUCT_IDS`).
///
/// Achat unique RÉPÉTABLE : chaque achat validé par le serveur crédite
/// exactement 3600 s dans le bucket `purchased` (temps acheté, débité en
/// dernier, jamais remis à zéro). Le prix affiché vient toujours de
/// `ProductDetails.price` (résolu par le store selon la région) ; « 1,99 € »
/// n'est qu'un repli. AUCUN lien avec l'abonnement Premium.
const String kExtraHourProductId = 'auryel_extra_hour';

/// Packs de minutes (11/10/2026), consommables comme l'heure supplémentaire.
const String kPack3hProductId = 'auryel_pack_3h';
const String kPack10hProductId = 'auryel_pack_10h';

/// 11/11/2026 (étape 5) : on vend des CONSULTATIONS (20 réponses du guide
/// depuis le 18/11/2026, 15 avant).
/// Une consultation (1,99 €) et un pack de 3 consultations (4,99 €). Le
/// nombre de réponses crédité est décidé par le serveur.
const String kConsultationProductId = 'auryel_consultation';
const String kPack3ConsultationsProductId = 'auryel_pack_3_consultations';

/// 18/11/2026 : un tirage écrit par le guide (tarot 3 cartes, boule de
/// cristal, rêves, marc de café, main, compatibilité détaillée), hors
/// abonnement. 0,99 € (prix du Store) ; le crédit est décidé par le serveur.
const String kTirageProductId = 'auryel_tirage';

/// Tous les consommables : même pipeline (`POST /api/billing/purchase`), le
/// crédit est décidé par le serveur. Les anciens produits en heures restent
/// chargés (achats en attente, restauration) mais ne sont plus proposés.
const Set<String> kConsumableProductIds = {
  kConsultationProductId,
  kPack3ConsultationsProductId,
  kTirageProductId,
  kExtraHourProductId,
  kPack3hProductId,
  kPack10hProductId,
};

/// Abonnement mensuel tel que Google Play le propose : avec l'offre de
/// lancement « premier mois » quand elle existe et que la personne y a droit,
/// sinon le prix normal. Les prix viennent toujours du Store.
class OffreMensuelle {
  const OffreMensuelle({
    required this.produit,
    required this.prixMensuel,
    this.prixPremierMois,
  });

  /// Produit à acheter (porte l'offre choisie).
  final ProductDetails produit;

  /// Prix normal par mois (« 6,99 € »).
  final String prixMensuel;

  /// Prix du premier mois si l'offre de lancement s'applique (« 2,99 € »).
  final String? prixPremierMois;
}

/// Choisit, parmi les variantes du mensuel renvoyées par le Store, l'offre
/// « premier mois » (1re période moins chère que la suivante, jamais
/// gratuite) si elle existe, sinon le forfait de base.
OffreMensuelle? choisirOffreMensuelle(List<ProductDetails> mensuels) {
  if (mensuels.isEmpty) return null;
  ProductDetails? base;
  OffreMensuelle? lancement;
  for (final p in mensuels) {
    final index = p is GooglePlayProductDetails ? p.subscriptionIndex : null;
    final offres = p is GooglePlayProductDetails
        ? p.productDetails.subscriptionOfferDetails
        : null;
    if (index == null || offres == null || index >= offres.length) {
      base ??= p;
      continue;
    }
    final offre = offres[index];
    final phases = offre.pricingPhases;
    if (phases.length >= 2 &&
        phases.first.priceAmountMicros > 0 &&
        phases.first.priceAmountMicros < phases.last.priceAmountMicros) {
      lancement ??= OffreMensuelle(
        produit: p,
        prixMensuel: phases.last.formattedPrice,
        prixPremierMois: phases.first.formattedPrice,
      );
    } else if (offre.offerId == null) {
      base ??= p;
    }
  }
  // 03/12/2026 : plus d'offre « premier mois », 6,99 € partout. Le forfait
  // de base seulement ; l'offre de lancement n'est jamais achetée.
  if (base == null && lancement != null) {
    final l = lancement;
    return OffreMensuelle(produit: l.produit, prixMensuel: l.prixMensuel);
  }
  final b = base ?? mensuels.first;
  return OffreMensuelle(produit: b, prixMensuel: b.price);
}

/// Libellé d'un abonnement annuel ramené au mois (« soit 3,33 €/mois »).
String? yearlyMonthlyEquivalent(ProductDetails? yearly) {
  if (yearly == null || yearly.rawPrice <= 0) return null;
  final perMonth = yearly.rawPrice / 12;
  final txt = perMonth.toStringAsFixed(2).replaceAll('.', ',');
  final symbol = yearly.currencySymbol.isEmpty ? '€' : yearly.currencySymbol;
  return '$txt $symbol/mois';
}

/// Secondes créditées par un achat `auryel_extra_hour` validé (écho du
/// mapping SERVEUR figé — jamais utilisé pour créditer localement).
const int kExtraHourSeconds = 3600;

/// Stores acceptés par `POST /api/billing/verify` et `POST /api/billing/purchase`.
const String kStoreGooglePlay = 'google_play';
const String kStoreAppStore = 'app_store';

/// Bloc `subscription` renvoyé par `POST /api/billing/verify` (HTTP 200).
///
/// C'est un écho NON sensible de la décision serveur — il ne sert qu'à
/// l'observabilité / au debug. La source de vérité du droit Premium reste
/// `quota` (relu ensuite via `GET /api/consultation/state`), jamais ce bloc.
class BillingSubscriptionDto {
  const BillingSubscriptionDto({
    required this.store,
    required this.productId,
    required this.status,
    required this.entitled,
    required this.expiresAt,
  });

  final String store;
  final String productId;
  final String status;
  final bool entitled;

  /// Fin effective du droit (peut être nulle si le backend l'omet).
  final DateTime? expiresAt;

  factory BillingSubscriptionDto.fromJson(Map<String, dynamic> json) {
    final store = (json['store'] ?? '').toString();
    final productId = (json['product_id'] ?? '').toString();
    final status = (json['status'] ?? '').toString();
    if (store.isEmpty || productId.isEmpty || status.isEmpty) {
      throw const FormatException(
        'billing/verify: `subscription` incomplet (store/product_id/status)',
      );
    }
    return BillingSubscriptionDto(
      store: store,
      productId: productId,
      status: status,
      entitled: json['entitled'] == true,
      expiresAt: _date(json['expires_at']),
    );
  }
}

/// Réponse 200 de `POST /api/billing/verify`.
///
///   { "subscription": { store, product_id, status, entitled, expires_at },
///     "quota": { ... } }
///
/// `quota` réutilise [QuotaDto] (même forme que `/api/consultation/state`).
class BillingVerifyResponse {
  const BillingVerifyResponse({
    required this.subscription,
    required this.quota,
  });

  final BillingSubscriptionDto subscription;
  final QuotaDto quota;

  factory BillingVerifyResponse.fromJson(Map<String, dynamic> json) {
    final s = json['subscription'];
    final q = json['quota'];
    if (s is! Map<String, dynamic>) {
      throw const FormatException('billing/verify: bloc `subscription` absent');
    }
    if (q is! Map<String, dynamic>) {
      throw const FormatException('billing/verify: bloc `quota` absent');
    }
    return BillingVerifyResponse(
      subscription: BillingSubscriptionDto.fromJson(s),
      quota: QuotaDto.fromJson(q),
    );
  }
}

DateTime? _date(Object? v) =>
    (v is String && v.isNotEmpty) ? DateTime.tryParse(v) : null;

/// Bloc `purchase` renvoyé par `POST /api/billing/purchase` (HTTP 200).
///
/// `creditedSeconds` = décision SERVEUR : 3600 si CET appel vient de créditer
/// l'heure, 0 si l'achat avait déjà été crédité (`alreadyCredited == true`).
/// La SOURCE DE VÉRITÉ du portefeuille reste le bloc `time` de
/// `GET /api/consultation/state`, relu juste après par le client.
class BillingPurchaseDto {
  const BillingPurchaseDto({
    required this.store,
    required this.productId,
    required this.creditedSeconds,
    required this.alreadyCredited,
  });

  final String store;
  final String productId;
  final int creditedSeconds;
  final bool alreadyCredited;

  factory BillingPurchaseDto.fromJson(Map<String, dynamic> json) {
    final store = (json['store'] ?? '').toString();
    final productId = (json['product_id'] ?? '').toString();
    if (store.isEmpty || productId.isEmpty) {
      throw const FormatException(
        'billing/purchase: `purchase` incomplet (store/product_id)',
      );
    }
    final credited = json['credited_seconds'];
    return BillingPurchaseDto(
      store: store,
      productId: productId,
      creditedSeconds: credited is int
          ? credited
          : int.tryParse('${credited ?? 0}') ?? 0,
      alreadyCredited: json['already_credited'] == true,
    );
  }
}

/// Réponse 200 de `POST /api/billing/purchase`.
///
///   { "purchase": { store, product_id, credited_seconds, already_credited },
///     "quota": { ... } }
class BillingPurchaseResponse {
  const BillingPurchaseResponse({required this.purchase, required this.quota});

  final BillingPurchaseDto purchase;
  final QuotaDto quota;

  factory BillingPurchaseResponse.fromJson(Map<String, dynamic> json) {
    final p = json['purchase'];
    final q = json['quota'];
    if (p is! Map<String, dynamic>) {
      throw const FormatException('billing/purchase: bloc `purchase` absent');
    }
    if (q is! Map<String, dynamic>) {
      throw const FormatException('billing/purchase: bloc `quota` absent');
    }
    return BillingPurchaseResponse(
      purchase: BillingPurchaseDto.fromJson(p),
      quota: QuotaDto.fromJson(q),
    );
  }
}
