// Champs privés injectés par des paramètres nommés publics -> pas d'initializing
// formal possible sans exposer `_billing` / `_gateway` / … comme noms publics.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../api/api_client.dart';
import '../api/billing_api.dart';
import '../api/readings_api.dart';
import '../analytics/journey.dart';
import '../analytics/meta_events.dart';
import '../data/iap_gateway.dart';
import '../data/ios_abonnements.dart';
import '../data/ios_intro_price.dart';
import '../data/purchase.dart';
import '../data/reading.dart';
import 'auth_controller.dart';
import 'consultation_controller.dart';

/// Mesure du tunnel d'achat (10/11/2026, plan 90 jours étape 1) : chaque
/// étape part dans la mesure maison ([Journey.log]) : `purchase_tap`,
/// `purchase_store_opened`, `purchase_pending`, `purchase_canceled`,
/// `purchase_error`, `purchase_verify_failed`, `purchase_success`,
/// `products_unavailable`. Propriétés : identifiant du produit, code d'erreur
/// court, écran, restauration. Jamais de prix, de reçu ni de jeton d'achat.
typedef PurchaseEventLogger = void Function(
  String event,
  Map<String, dynamic> properties,
);

/// États du parcours d'achat Premium. AUCUNE UI dans ce lot — F5-C s'appuiera
/// dessus.
enum PurchaseState {
  /// Repos : rien en cours (produit peut être chargé ou non).
  idle,

  /// `queryProductDetails` en cours.
  loadingProducts,

  /// Le produit `auryel_premium_monthly` est revenu dans `notFoundIDs`
  /// (pas encore activé dans la console store, etc.). Pas une erreur fatale.
  productsUnavailable,

  /// `isAvailable()` a répondu `false` (plateforme de paiement indisponible).
  storeUnavailable,

  /// Achat lancé, en attente du 1er événement du store.
  purchasing,

  /// Le store a renvoyé `pending` (paiement différé, validation parentale…).
  pendingStore,

  /// `POST /api/billing/verify` en cours.
  verifying,

  /// Verify a échoué de façon RÉCUPÉRABLE (503, 5xx, réseau). L'achat est
  /// conservé pour [PurchaseController.retryVerification].
  verifyRetryable,

  /// Verify a échoué de façon DÉFINITIVE (409 account_mismatch, 422
  /// invalid_store_receipt / product_mismatch, preuve store absente…).
  /// Aucun entitlement, aucun `completePurchase`.
  verifyFatal,

  /// Pas de session Bearer au moment du verify. L'achat est conservé ;
  /// [PurchaseController.retryVerification] réessaiera une fois reconnecté.
  requiresAuthentication,

  /// Verify 200 + `ConsultationController.refresh()` OK. Le droit Premium réel
  /// est porté par `ConsultationController.quota.isPremium`, PAS par cet état.
  active,

  /// L'utilisateur a annulé l'achat.
  canceled,

  /// Le store a renvoyé `error`.
  storeError,
}

/// États du parcours d'achat CONSOMMABLE « 1 heure supplémentaire »
/// (`auryel_extra_hour`). Distinct de [PurchaseState] : achat répétable, pas
/// de restauration, pas d'entitlement — juste un crédit de temps confirmé par
/// le serveur.
enum ExtraHourPurchaseState {
  /// Repos.
  idle,

  /// Produit `auryel_extra_hour` absent (`notFoundIDs`) ou store indisponible.
  unavailable,

  /// Achat lancé, en attente du 1er événement du store.
  purchasing,

  /// Le store a renvoyé `pending` (paiement différé).
  pendingStore,

  /// `POST /api/billing/purchase` en cours.
  verifying,

  /// Vérification échouée de façon RÉCUPÉRABLE (503, 5xx, réseau). L'achat est
  /// conservé pour [PurchaseController.retryExtraHourVerification].
  verifyRetryable,

  /// Vérification échouée de façon DÉFINITIVE (409, 422, 4xx). Aucun crédit,
  /// aucun `completePurchase`.
  verifyFatal,

  /// Pas de session Bearer au moment du verify. L'achat est conservé.
  requiresAuthentication,

  /// Serveur 200 : CET achat vient de créditer +1 h. Wallet rafraîchi.
  credited,

  /// Serveur 200 : achat DÉJÀ crédité auparavant (rejeu / restauration
  /// implicite). Aucun double crédit.
  alreadyCredited,

  /// L'utilisateur a annulé l'achat.
  canceled,

  /// Le store a renvoyé `error`.
  storeError,
}

/// États de l'achat d'une LECTURE APPROFONDIE (consommable, 11/10/2026).
/// Le paiement est enregistré par le serveur ; la rédaction se fait ensuite
/// (écran de lecture), rejouable sans repayer.
enum ReadingPurchaseState {
  idle,
  purchasing,
  pendingStore,
  verifying,
  verifyRetryable,
  verifyFatal,
  requiresAuthentication,

  /// Achat enregistré par le serveur : [PurchaseController.deliveredReading].
  delivered,
  canceled,
  storeError,
}

/// Orchestration des achats Premium (F5-B — infrastructure seulement).
///
/// INVARIANT : ce contrôleur n'est JAMAIS la source de vérité du Premium.
/// Le droit Premium vient uniquement du backend, relu via
/// `ConsultationController` (`quota.isPremium`) après un verify 200. Aucun
/// booléen `isPremium` local persistant n'est stocké ici.
///
/// Pipeline unique (identique pour `purchased` ET `restored`) :
///   preuve store -> POST /api/billing/verify -> (200) refresh consultation
///   -> completePurchase si `pendingCompletePurchase`.
class PurchaseController extends ChangeNotifier {
  PurchaseController({
    required BillingApi billing,
    required IapGateway gateway,
    required AuthController auth,
    required ConsultationController consultation,
    ReadingsApi? readings,
    TargetPlatform? platformOverride,
    MetaEvents metaEvents = const NoopMetaEvents(),
    PurchaseEventLogger? onEvent,
    IntroPriceReader? introPriceReader,
    IntroEligibilityReader? introEligibilityReader,
    AppleSubscriptionReader? appleSubscriptionReader,
    Duration delaiRestauration = const Duration(seconds: 8),
  }) : _billing = billing,
       _appleSubscriptionReader =
           appleSubscriptionReader ?? lireAbonnementsApple,
       _delaiRestauration = delaiRestauration,
       _introPriceReader = introPriceReader ?? lirePrixPremierMoisApple,
       _introEligibilityReader =
           introEligibilityReader ?? lireEligibiliteOffreApple,
       _readings = readings,
       _gateway = gateway,
       _auth = auth,
       _consultation = consultation,
       _platformOverride = platformOverride,
       _meta = metaEvents,
       _onEvent = onEvent ?? Journey.log;

  final PurchaseEventLogger _onEvent;

  /// iPhone : prix du premier mois lu chez Apple (StoreKit 2 ne le donne pas).
  final IntroPriceReader _introPriceReader;

  /// iPhone : droit à l'offre de lancement (audit H2, 02/12/2026).
  final IntroEligibilityReader _introEligibilityReader;

  /// iPhone : dernières transactions d'abonnement (audit H5, 02/12/2026).
  final AppleSubscriptionReader _appleSubscriptionReader;

  /// Délai après lequel « Restaurer » sans aucun achat renvoyé par le
  /// magasin affiche « Aucun achat à restaurer ».
  final Duration _delaiRestauration;
  Timer? _minuterieRestauration;
  bool _restaurationEnCours = false;
  bool _rienARestaurer = false;

  /// Produits d'abonnement déjà validés par le serveur pendant la
  /// restauration en cours (audit H6) : les anciennes transactions du même
  /// abonnement ne sont plus renvoyées, et ne peuvent plus afficher
  /// « achat non validé » après un succès.
  final Set<String> _restauresOk = <String>{};

  // Produit concerné par l'étape en cours, par circuit (mesure seulement).
  String _produitPremium = kPremiumMonthlyProductId;
  String _produitHeure = kExtraHourProductId;
  String _produitLecture = '';
  bool _achatNeuf = true;

  /// Dernier produit choisi par la personne. Google Play annonce une
  /// annulation ou une erreur SANS identifiant de produit : la mesure
  /// retombe alors sur celui-ci.
  String _dernierAchat = '';

  String _produitDe(PurchaseDetails pd) =>
      pd.productID.isNotEmpty ? pd.productID : _dernierAchat;

  final BillingApi _billing;
  final ReadingsApi? _readings;
  final IapGateway _gateway;
  final AuthController _auth;
  final ConsultationController _consultation;
  final TargetPlatform? _platformOverride;
  final MetaEvents _meta;

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  bool _initialized = false;
  bool _disposed = false;

  PurchaseState _state = PurchaseState.idle;
  ProductDetails? _premiumProduct;
  OffreMensuelle? _offreMensuelle;
  ProductDetails? _yearlyProduct;

  /// Packs de minutes chargés (id -> produit).
  final Map<String, ProductDetails> _packs = <String, ProductDetails>{};
  String? _errorCode;

  ExtraHourPurchaseState _extraHourState = ExtraHourPurchaseState.idle;
  ProductDetails? _extraHourProduct;
  String? _extraHourError;
  PurchaseDetails? _extraHourPendingRetry;

  // Lectures approfondies (consommables).
  final Map<String, ProductDetails> _readingProducts =
      <String, ProductDetails>{};
  ReadingPurchaseState _readingState = ReadingPurchaseState.idle;
  String? _readingError;
  Reading? _deliveredReading;
  PurchaseDetails? _readingPendingRetry;

  /// Proche choisi pour la lecture en cours d'achat (couple).
  final Map<String, String?> _readingRelative = <String, String?>{};

  /// Dédoublonnage des vérifications EN COURS (jamais permanent : la clé est
  /// retirée en fin de verify, succès inclus, pour qu'un restore / relancement
  /// futur puisse re-vérifier — le backend est idempotent).
  final Set<String> _inFlight = <String>{};

  /// Dernier achat à re-vérifier ([retryVerification]). Effacé sur succès et
  /// sur échec définitif.
  PurchaseDetails? _pendingRetry;

  // --- lecture publique (données minimales pour F5-C) -----------------------

  PurchaseState get state => _state;
  ProductDetails? get premiumProduct => _premiumProduct;

  /// Mensuel tel que proposé (offre « premier mois » comprise), ou `null`.
  OffreMensuelle? get offreMensuelle => _offreMensuelle;

  /// Abonnement annuel, `null` tant qu'il n'est pas configuré dans le Store.
  ProductDetails? get yearlyProduct => _yearlyProduct;

  /// Pack de minutes chargé, ou `null`.
  ProductDetails? packProduct(String id) => _packs[id];
  String? get errorCode => _errorCode;

  /// `true` quand « Restaurer » n'a rien trouvé chez le magasin.
  bool get rienARestaurer => _rienARestaurer;

  /// `true` pendant une restauration (bouton à griser).
  bool get restaurationEnCours => _restaurationEnCours;

  // --- Lectures approfondies ----------------------------------------------

  /// Produit de lecture chargé depuis le Store (prix inclus), ou `null`.
  ProductDetails? readingProduct(String id) => _readingProducts[id];

  /// `true` dès qu'au moins un produit de lecture a un prix Store chargé.
  bool get hasReadingProducts => _readingProducts.isNotEmpty;
  ReadingPurchaseState get readingState => _readingState;
  String? get readingError => _readingError;

  /// Lecture enregistrée par le dernier achat (à ouvrir puis effacer).
  Reading? get deliveredReading => _deliveredReading;
  bool get hasReadingPendingRetry => _readingPendingRetry != null;

  bool get _readingBusy =>
      _readingState == ReadingPurchaseState.purchasing ||
      _readingState == ReadingPurchaseState.pendingStore ||
      _readingState == ReadingPurchaseState.verifying;

  bool canBuyReading(String id) =>
      _readings != null && _readingProducts[id] != null && !_readingBusy;

  /// Proche choisi pour la lecture [productId] en cours d'achat (paiement web :
  /// transmis à Stripe Checkout). `null` si aucun.
  String? readingRelativeFor(String productId) => _readingRelative[productId];

  /// Une fois la lecture ouverte, l'écran l'efface pour ne pas la rouvrir.
  void clearDeliveredReading() {
    _deliveredReading = null;
    if (_readingState == ReadingPurchaseState.delivered) {
      _setReading(ReadingPurchaseState.idle);
    }
  }

  // --- « 1 heure supplémentaire » (consommable, répétable) ------------------

  ExtraHourPurchaseState get extraHourState => _extraHourState;
  ProductDetails? get extraHourProduct => _extraHourProduct;
  String? get extraHourError => _extraHourError;

  /// `true` si un achat « +1 h » peut être lancé maintenant.
  bool get canBuyExtraHour =>
      _extraHourProduct != null &&
      _extraHourState != ExtraHourPurchaseState.purchasing &&
      _extraHourState != ExtraHourPurchaseState.pendingStore &&
      _extraHourState != ExtraHourPurchaseState.verifying;

  /// `true` s'il reste un achat « +1 h » en attente de nouvelle vérification.
  bool get hasExtraHourPendingRetry => _extraHourPendingRetry != null;

  /// `true` si un achat peut être lancé maintenant (produit chargé, aucun
  /// achat/vérif en cours).
  bool get canBuy =>
      _premiumProduct != null &&
      _state != PurchaseState.loadingProducts &&
      _state != PurchaseState.purchasing &&
      _state != PurchaseState.pendingStore &&
      _state != PurchaseState.verifying;

  /// `true` si une restauration peut être lancée maintenant.
  bool get canRestore =>
      _state != PurchaseState.loadingProducts &&
      _state != PurchaseState.purchasing &&
      _state != PurchaseState.pendingStore &&
      _state != PurchaseState.verifying;

  /// `true` s'il reste un achat en attente de nouvelle vérification.
  bool get hasPendingRetry => _pendingRetry != null;

  TargetPlatform get _platform => _platformOverride ?? defaultTargetPlatform;

  // --- lifecycle ----------------------------------------------------------

  /// Idempotent : souscrit UNE seule fois à `purchaseStream`, puis lance un
  /// premier `loadProducts()` (sans bloquer). Réappelée -> no-op.
  Future<void> initialize() async {
    if (_initialized || _disposed) return;
    _initialized = true;
    _subscription = _gateway.purchaseStream.listen(
      _onPurchaseUpdates,
      onError: _onStreamError,
    );
    await loadProducts();
    await recoverUnconsumedPurchases();
    await actualiserAbonnementsApple();
  }

  /// iPhone (audit H5) : comme sur Android, le dernier achat de chaque
  /// abonnement est renvoyé au serveur EN SILENCE à l'ouverture, pour qu'un
  /// renouvellement soit pris en compte tout de suite. Aucun message, aucun
  /// changement d'état ; tout échec est ignoré (le serveur reste maître).
  Future<void> actualiserAbonnementsApple() async {
    if (_disposed || _platform != TargetPlatform.iOS) return;
    try {
      final transactions = await _appleSubscriptionReader(const {
        kPremiumMonthlyProductId,
        kPremiumYearlyProductId,
      });
      if (_disposed || transactions.isEmpty) return;
      final token = await _auth.currentToken();
      if (_disposed || token == null || token.isEmpty) return;
      var envoye = false;
      for (final t in transactions) {
        try {
          await _billing.verifyAppStore(
            bearer: token,
            productId: t.productId,
            transactionId: t.transactionId,
          );
          envoye = true;
        } on Object {
          // Silencieux : abonnement expiré, autre compte, réseau…
        }
        if (_disposed) return;
      }
      if (envoye) await _consultation.refresh();
    } on Object {
      // Silencieux.
    }
  }

  /// Achats consommables payés mais jamais consommés (ex. réseau coupé puis
  /// appli fermée avant la réponse du serveur) : renvoyés au serveur
  /// (idempotent), puis consommés seulement si le serveur répond OK.
  ///
  /// Abonnements (10/11/2026) : un abonnement payé mais JAMAIS confirmé à
  /// Google (vérification ratée puis appli fermée) est revérifié ici, par le
  /// même circuit que « Réessayer ». Sans cela, Google le rembourse tout seul
  /// au bout de 3 jours. Un abonnement déjà confirmé n'est jamais renvoyé.
  Future<void> recoverUnconsumedPurchases() async {
    if (_disposed) return;
    List<PurchaseDetails> pending;
    try {
      pending = await _gateway.queryUnconsumedPurchases();
    } on Object {
      return;
    }
    for (final pd in pending) {
      if (_disposed) return;
      final isConsumable =
          kConsumableProductIds.contains(pd.productID) ||
          kReadingProductIds.contains(pd.productID);
      final delivered =
          pd.status == PurchaseStatus.purchased ||
          pd.status == PurchaseStatus.restored;
      if (!delivered) continue;
      final abonnementNonConfirme =
          (pd.productID == kPremiumMonthlyProductId ||
              pd.productID == kPremiumYearlyProductId) &&
          pd.pendingCompletePurchase;
      final abonnementEnCours =
          (pd.productID == kPremiumMonthlyProductId ||
              pd.productID == kPremiumYearlyProductId) &&
          !pd.pendingCompletePurchase;
      if (!isConsumable && !abonnementNonConfirme && !abonnementEnCours) {
        continue;
      }
      try {
        if (abonnementNonConfirme) {
          await _verifyAndComplete(pd, isNewPurchase: false);
        } else if (abonnementEnCours) {
          await _actualiserAbonnement(pd);
        } else {
          await _handleOne(pd);
        }
      } on Object {
        // Un achat fautif n'empêche pas les suivants.
      }
    }
  }

  /// Abonnement déjà confirmé et toujours actif chez Google (10/11/2026) :
  /// renvoyé au serveur EN SILENCE à chaque démarrage, pour qu'un
  /// renouvellement soit pris en compte tout de suite (sinon l'abonné pouvait
  /// perdre Premium jusqu'au contrôle suivant du serveur). Aucun message,
  /// aucun changement d'état, aucune mesure : en cas d'échec (réseau, autre
  /// compte Auryel sur le même compte Google), on ne fait rien.
  Future<void> _actualiserAbonnement(PurchaseDetails pd) async {
    final proof = pd.verificationData.serverVerificationData;
    if (proof.isEmpty || _platform != TargetPlatform.android) return;
    try {
      final token = await _auth.currentToken();
      if (_disposed || token == null || token.isEmpty) return;
      await _billing.verifyGooglePlay(
        bearer: token,
        productId: pd.productID,
        purchaseToken: proof,
      );
      if (_disposed) return;
      await _consultation.refresh();
    } on Object {
      // Silencieux : le contrôle du serveur prendra le relais.
    }
  }

  /// Consommation APRÈS réponse OK du serveur. Un échec ici n'est pas
  /// bloquant : le crédit est acquis côté serveur, et l'achat non consommé
  /// sera renvoyé (idempotent) puis consommé au prochain démarrage.
  Future<void> _consume(PurchaseDetails pd) async {
    try {
      await _gateway.consumePurchase(pd);
    } on Object {
      // Rien : reprise au prochain démarrage.
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _minuterieRestauration?.cancel();
    _subscription?.cancel();
    _subscription = null;
    super.dispose();
  }

  // --- produits ---------------------------------------------------------

  /// 1) `isAvailable()` -> `storeUnavailable` si `false`.
  /// 2) `queryProductDetails({auryel_premium_monthly, auryel_extra_hour})`.
  /// 3) produit trouvé -> `premiumProduct` / `extraHourProduct` + état `idle`.
  /// 4) dans `notFoundIDs` (ou liste vide) -> `productsUnavailable` /
  ///    `ExtraHourPurchaseState.unavailable` (NORMAL tant que le produit n'est
  ///    pas activé côté store). L'absence de `auryel_extra_hour` NE change PAS
  ///    l'état Premium, et inversement.
  /// Aucune exception non gérée ne remonte à l'UI.
  Future<void> loadProducts() async {
    if (_disposed) return;
    _produitPremium = kPremiumMonthlyProductId;
    _produitHeure = kExtraHourProductId;
    _set(PurchaseState.loadingProducts);
    _setExtra(ExtraHourPurchaseState.idle);
    try {
      final available = await _gateway.isAvailable();
      if (_disposed) return;
      if (!available) {
        _set(PurchaseState.storeUnavailable, errorCode: 'store_unavailable');
        _extraHourProduct = null;
        _setExtra(
          ExtraHourPurchaseState.unavailable,
          errorCode: 'store_unavailable',
        );
        return;
      }
      final resp = await _gateway.queryProductDetails({
        kPremiumMonthlyProductId,
        kPremiumYearlyProductId,
        ...kConsumableProductIds,
        if (_readings != null) ...kReadingProductIds,
      });
      if (_disposed) return;

      final mensuels = <ProductDetails>[];
      ProductDetails? extraHour;
      _yearlyProduct = null;
      _packs.clear();
      _readingProducts.clear();
      for (final p in resp.productDetails) {
        if (p.id == kPremiumMonthlyProductId) {
          mensuels.add(p);
        } else if (p.id == kPremiumYearlyProductId) {
          _yearlyProduct = p;
        } else if (p.id == kExtraHourProductId) {
          extraHour = p;
        } else if (kConsumableProductIds.contains(p.id)) {
          _packs[p.id] = p;
        } else if (kReadingProductIds.contains(p.id)) {
          _readingProducts[p.id] = p;
        }
      }

      // --- « 1 heure supplémentaire » (indépendant de Premium) ---
      if (extraHour == null || resp.notFoundIDs.contains(kExtraHourProductId)) {
        _extraHourProduct = null;
        _setExtra(
          ExtraHourPurchaseState.unavailable,
          errorCode: 'product_not_found',
        );
      } else {
        _extraHourProduct = extraHour;
        _setExtra(ExtraHourPurchaseState.idle);
      }

      // --- Premium --- (11/11/2026 : offre « premier mois » si proposée)
      var offre = choisirOffreMensuelle(mensuels);
      // 03/12/2026 : plus d'offre « premier mois » (6,99 € partout).
      if (kAfficherPremierMois &&
          offre != null &&
          offre.prixPremierMois == null &&
          _platform == TargetPlatform.iOS) {
        final premier = await _introPriceReader(offre.produit.id);
        // Audit H2 : « Premier mois » seulement si Apple confirme que la
        // personne y a droit (un ancien abonné paierait le prix normal).
        if (premier != null &&
            await _introEligibilityReader(offre.produit.id)) {
          offre = OffreMensuelle(
            produit: offre.produit,
            prixMensuel: offre.prixMensuel,
            prixPremierMois: premier,
          );
        }
      }
      _offreMensuelle = offre;
      if (offre == null ||
          resp.notFoundIDs.contains(kPremiumMonthlyProductId)) {
        _premiumProduct = null;
        _offreMensuelle = null;
        _set(PurchaseState.productsUnavailable, errorCode: 'product_not_found');
        return;
      }
      _premiumProduct = offre.produit;
      _set(PurchaseState.idle);
    } on Object catch (e) {
      // Toute panne de query (plateforme, plugin) -> indisponible, pas de crash.
      _premiumProduct = null;
      _offreMensuelle = null;
      _extraHourProduct = null;
      _set(PurchaseState.productsUnavailable, errorCode: 'query_failed:$e');
      _setExtra(
        ExtraHourPurchaseState.unavailable,
        errorCode: 'query_failed:$e',
      );
    }
  }

  /// Recharge l'offre quand elle manque (Google Play n'avait pas répondu au
  /// démarrage, réseau coupé…) : à l'ouverture de l'écran Tarifs et au retour
  /// dans l'appli. Sans effet si tout est chargé, si un chargement est déjà
  /// en cours ou si un achat / une vérification est en cours.
  Future<void> reloadProductsIfNeeded() async {
    if (_disposed) return;
    if (_premiumProduct != null && _extraHourProduct != null) return;
    const calmes = <PurchaseState>{
      PurchaseState.idle,
      PurchaseState.productsUnavailable,
      PurchaseState.storeUnavailable,
      PurchaseState.canceled,
      PurchaseState.storeError,
    };
    if (!calmes.contains(_state)) return;
    const heureOccupee = <ExtraHourPurchaseState>{
      ExtraHourPurchaseState.purchasing,
      ExtraHourPurchaseState.pendingStore,
      ExtraHourPurchaseState.verifying,
      ExtraHourPurchaseState.verifyRetryable,
      ExtraHourPurchaseState.requiresAuthentication,
    };
    if (heureOccupee.contains(_extraHourState)) return;
    await loadProducts();
  }

  // --- achat / restore ------------------------------------------------

  /// Lance l'achat de l'abonnement Premium. Le résultat arrive via
  /// `purchaseStream` (pas via le retour). No-op si le produit n'est pas
  /// chargé ou si un achat/vérif est déjà en cours.
  Future<void> buyPremium({bool yearly = false}) async {
    if (_disposed) return;
    final product = yearly
        ? (_yearlyProduct ?? _premiumProduct)
        : _premiumProduct;
    if (product == null || !canBuy) return;
    _produitPremium = product.id;
    _dernierAchat = product.id;
    _track('purchase_tap', product.id, ecran: true);
    _set(PurchaseState.purchasing);
    try {
      final ouvert = await _gateway.buyNonConsumable(product);
      _trackOuverture(ouvert, product.id);
    } on Object catch (e) {
      _set(PurchaseState.storeError, errorCode: 'buy_failed:$e');
    }
  }

  /// Redemande la livraison des achats non consommables. Les événements
  /// `restored` passent par EXACTEMENT le même pipeline que `purchased`.
  Future<void> restorePurchases() async {
    if (_disposed || !canRestore) return;
    _restauresOk.clear();
    _rienARestaurer = false;
    _restaurationEnCours = true;
    _minuterieRestauration?.cancel();
    notifyListeners();
    try {
      await _gateway.restorePurchases();
    } on Object catch (e) {
      _restaurationEnCours = false;
      _set(PurchaseState.storeError, errorCode: 'restore_failed:$e');
      return;
    }
    if (_disposed || !_restaurationEnCours) return;
    // Le magasin ne dit rien quand il n'y a rien à restaurer : sans aucun
    // achat renvoyé après le délai, on l'écrit clairement.
    _minuterieRestauration = Timer(_delaiRestauration, () {
      if (_disposed || !_restaurationEnCours) return;
      _restaurationEnCours = false;
      _rienARestaurer = true;
      notifyListeners();
    });
  }

  /// Reprend EXACTEMENT le dernier achat en attente de vérification, avec un
  /// Bearer frais. `completePurchase` seulement après succès serveur. No-op
  /// s'il n'y a rien en attente.
  Future<void> retryVerification() async {
    final pending = _pendingRetry;
    if (_disposed || pending == null) return;
    // Reprise : on ne re-déclenche PAS l'événement Meta (déjà émis, ou reprise
    // d'une restauration) — priorité au non-doublon de conversion.
    await _verifyAndComplete(pending, isNewPurchase: false);
  }

  /// Lance l'achat CONSOMMABLE « 1 heure supplémentaire » (répétable). Le
  /// résultat arrive via `purchaseStream`. Ne touche JAMAIS l'état Premium.
  /// Aucun ajout local de 3600 s : le crédit est décidé par le backend.
  Future<void> buyExtraHour() => buyConsumable(kExtraHourProductId);

  /// Achat d'un consommable (heure supplémentaire ou pack de minutes). Même
  /// état et même pipeline que l'heure supplémentaire.
  Future<void> buyConsumable(String productId) async {
    if (_disposed) return;
    final product = productId == kExtraHourProductId
        ? _extraHourProduct
        : _packs[productId];
    final busy =
        _extraHourState == ExtraHourPurchaseState.purchasing ||
        _extraHourState == ExtraHourPurchaseState.pendingStore ||
        _extraHourState == ExtraHourPurchaseState.verifying;
    if (product == null || busy) return;
    _produitHeure = product.id;
    _dernierAchat = product.id;
    _track('purchase_tap', product.id, ecran: true);
    _setExtra(ExtraHourPurchaseState.purchasing);
    try {
      final ouvert = await _gateway.buyConsumable(product);
      _trackOuverture(ouvert, product.id);
    } on Object catch (e) {
      _setExtra(ExtraHourPurchaseState.storeError, errorCode: 'buy_failed:$e');
    }
  }

  /// Achat d'une lecture approfondie. `relativeId` : proche choisi (lecture
  /// de couple) ; s'il manque, le serveur gardera la lecture « à compléter ».
  Future<void> buyReading(String productId, {String? relativeId}) async {
    if (_disposed) return;
    final product = _readingProducts[productId];
    if (product == null || _readings == null || _readingBusy) return;
    _readingRelative[productId] = relativeId;
    _deliveredReading = null;
    _produitLecture = product.id;
    _dernierAchat = product.id;
    _track('purchase_tap', product.id, ecran: true);
    _setReading(ReadingPurchaseState.purchasing);
    try {
      final ouvert = await _gateway.buyConsumable(product);
      _trackOuverture(ouvert, product.id);
    } on Object catch (e) {
      _setReading(ReadingPurchaseState.storeError, errorCode: 'buy_failed:$e');
    }
  }

  /// Reprend le dernier achat de lecture non enregistré (sans racheter).
  Future<void> retryReadingVerification() async {
    final pending = _readingPendingRetry;
    if (_disposed || pending == null) return;
    await _verifyAndCompleteReading(pending);
  }

  /// Reprend le dernier achat « +1 h » en attente de vérification, avec un
  /// Bearer frais. No-op s'il n'y a rien en attente.
  Future<void> retryExtraHourVerification() async {
    final pending = _extraHourPendingRetry;
    if (_disposed || pending == null) return;
    await _verifyAndCompleteExtraHour(pending);
  }

  // --- flux d'achat --------------------------------------------------

  void _onStreamError(Object error, StackTrace stack) {
    if (_disposed) return;
    _set(PurchaseState.storeError, errorCode: 'stream_error');
  }

  Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    if (purchases.any((pd) => pd.status == PurchaseStatus.restored)) {
      // Au moins un achat renvoyé : ce n'est plus « rien à restaurer ».
      _minuterieRestauration?.cancel();
      _restaurationEnCours = false;
      _rienARestaurer = false;
    }
    // Audit H6 : abonnements restaurés du plus récent au plus ancien, pour
    // que la transaction en cours soit validée d'abord.
    final ordonnes = [...purchases];
    int date(PurchaseDetails pd) => int.tryParse(pd.transactionDate ?? '') ?? 0;
    bool abonnementRestaure(PurchaseDetails pd) =>
        pd.status == PurchaseStatus.restored &&
        (pd.productID == kPremiumMonthlyProductId ||
            pd.productID == kPremiumYearlyProductId);
    final restaures = ordonnes.where(abonnementRestaure).toList();
    if (restaures.length > 1) {
      // Tri stable : les autres événements gardent leur place.
      final rangs = {
        for (var i = 0; i < restaures.length; i++) restaures[i]: i,
      };
      restaures.sort((a, b) {
        final d = date(b).compareTo(date(a));
        return d != 0 ? d : rangs[a]!.compareTo(rangs[b]!);
      });
      var k = 0;
      for (var i = 0; i < ordonnes.length; i++) {
        if (abonnementRestaure(ordonnes[i])) ordonnes[i] = restaures[k++];
      }
    }
    for (final pd in ordonnes) {
      if (_disposed) return;
      try {
        await _handleOne(pd);
      } on Object {
        // Un événement fautif ne doit jamais tuer la souscription.
        if (!_disposed) {
          _set(PurchaseState.verifyRetryable, errorCode: 'unexpected');
        }
      }
    }
  }

  Future<void> _handleOne(PurchaseDetails pd) async {
    if (kReadingProductIds.contains(pd.productID)) {
      await _handleReadingOne(pd);
      return;
    }
    // Le produit consommable « +1 h » a son propre pipeline / son propre état.
    if (kConsumableProductIds.contains(pd.productID)) {
      await _handleExtraHourOne(pd);
      return;
    }
    // Google Play annonce une annulation ou une erreur SANS identifiant de
    // produit : elle revient au circuit du dernier produit choisi (sinon
    // les boutons « 1 heure » / packs / lectures restaient bloqués).
    if (pd.productID.isEmpty &&
        (pd.status == PurchaseStatus.canceled ||
            pd.status == PurchaseStatus.error)) {
      if (kReadingProductIds.contains(_dernierAchat)) {
        await _handleReadingOne(pd);
        return;
      }
      if (kConsumableProductIds.contains(_dernierAchat)) {
        await _handleExtraHourOne(pd);
        return;
      }
    }
    _produitPremium = _produitDe(pd);
    switch (pd.status) {
      case PurchaseStatus.pending:
        // Aucune vérif backend, aucun completePurchase.
        _set(PurchaseState.pendingStore);
        return;
      case PurchaseStatus.canceled:
        _set(PurchaseState.canceled);
        return;
      case PurchaseStatus.error:
        // Aucun entitlement inventé. On NE complète pas non plus : F5-B ne
        // finalise un achat qu'après un verify backend 200.
        _set(
          PurchaseState.storeError,
          errorCode: pd.error?.code ?? 'store_error',
        );
        return;
      case PurchaseStatus.purchased:
        await _verifyAndComplete(pd, isNewPurchase: true);
        return;
      case PurchaseStatus.restored:
        if (_restauresOk.contains(pd.productID)) {
          // Ancienne transaction d'un abonnement déjà validé (audit H6) :
          // rien à renvoyer, rien à afficher.
          if (pd.pendingCompletePurchase) {
            try {
              await _gateway.completePurchase(pd);
            } on Object {
              // Sans effet sur l'abonnement déjà validé.
            }
          }
          return;
        }
        await _verifyAndComplete(pd, isNewPurchase: false);
        return;
    }
  }

  // --- verify backend + complete (ordre STRICT) ---------------------

  Future<void> _verifyAndComplete(
    PurchaseDetails pd, {
    required bool isNewPurchase,
  }) async {
    if (_disposed) return;
    _produitPremium = _produitDe(pd);
    _achatNeuf = isNewPurchase;

    final platform = _platform;
    final isAndroid = platform == TargetPlatform.android;
    final isIOS = platform == TargetPlatform.iOS;
    if (!isAndroid && !isIOS) {
      _set(PurchaseState.verifyFatal, errorCode: 'unsupported_platform');
      _pendingRetry = null;
      return;
    }

    // Preuve store selon la plateforme (POINT CRITIQUE).
    final String proof;
    if (isAndroid) {
      // Google : purchase token = serverVerificationData (JAMAIS purchaseID).
      proof = pd.verificationData.serverVerificationData;
      if (proof.isEmpty) {
        _set(PurchaseState.verifyFatal, errorCode: 'missing_store_proof');
        _pendingRetry = null;
        return;
      }
    } else {
      // Apple : transaction_id = purchaseID (JAMAIS serverVerificationData).
      final txId = pd.purchaseID;
      if (txId == null || txId.isEmpty) {
        _set(PurchaseState.verifyFatal, errorCode: 'missing_transaction_id');
        _pendingRetry = null;
        return;
      }
      proof = txId;
    }

    // Dédoublonnage des vérifs EN COURS (non permanent).
    final key = '${platform.name}|${pd.productID}|$proof';
    if (_inFlight.contains(key)) return;
    _inFlight.add(key);

    try {
      final token = await _auth.currentToken();
      if (_disposed) return;
      if (token == null || token.isEmpty) {
        _pendingRetry = pd;
        _set(
          PurchaseState.requiresAuthentication,
          errorCode: 'requires_authentication',
        );
        return;
      }

      _set(PurchaseState.verifying);

      await (isAndroid
          ? _billing.verifyGooglePlay(
              bearer: token,
              productId: pd.productID,
              purchaseToken: proof,
            )
          : _billing.verifyAppStore(
              bearer: token,
              productId: pd.productID,
              transactionId: proof,
            ));
      if (_disposed) return;

      // ORDRE STRICT : verify 200 -> refresh -> completePurchase.
      await _consultation.refresh();
      if (_disposed) return;

      if (pd.pendingCompletePurchase) {
        await _gateway.completePurchase(pd);
      }
      _pendingRetry = null;
      if (pd.status == PurchaseStatus.restored) _restauresOk.add(pd.productID);
      _set(PurchaseState.active);

      // Meta : conversion « abonnement démarré » — UNIQUEMENT après un verify
      // serveur 200 et pour un ACHAT NEUF (jamais une restauration / reprise).
      // No-op sans consentement. Aucune donnée : ni prix, ni user_id, ni reçu.
      if (isNewPurchase) {
        unawaited(_meta.logSubscriptionStarted());
      }
    } on ApiUnauthorizedException {
      // Mécanisme auth existant : purge + sessionExpired.
      await _auth.invalidateSession();
      _pendingRetry = pd;
      _set(
        PurchaseState.requiresAuthentication,
        errorCode: 'requires_authentication',
      );
    } on ApiNetworkException {
      _pendingRetry = pd;
      _set(PurchaseState.verifyRetryable, errorCode: 'network');
    } on ApiException catch (e) {
      if (pd.status == PurchaseStatus.restored && _restauresOk.isNotEmpty) {
        // Audit H6 : une restauration a déjà validé un abonnement ; un refus
        // sur une ancienne transaction n'affiche pas « achat non validé ».
        return;
      }
      switch (e.statusCode) {
        case 429:
          // Trop de vérifications d'un coup (restauration) : à réessayer.
          _pendingRetry = pd;
          _set(
            PurchaseState.verifyRetryable,
            errorCode: e.code ?? 'rate_limited',
          );
        case 409:
          // account_mismatch — fatal, aucun complete.
          _pendingRetry = null;
          _set(
            PurchaseState.verifyFatal,
            errorCode: e.code ?? 'account_mismatch',
          );
        case 422:
          // invalid_store_receipt / product_mismatch — fatal, aucun complete.
          _pendingRetry = null;
          _set(
            PurchaseState.verifyFatal,
            errorCode: e.code ?? 'invalid_store_receipt',
          );
        case 503:
          // verification_not_configured / store_verification_unavailable —
          // récupérable (ex. Apple pas encore configuré côté backend).
          _pendingRetry = pd;
          _set(
            PurchaseState.verifyRetryable,
            errorCode: e.code ?? 'verification_not_configured',
          );
        default:
          if (e.statusCode >= 500) {
            _pendingRetry = pd;
            _set(
              PurchaseState.verifyRetryable,
              errorCode: e.code ?? 'server_error',
            );
          } else {
            // 4xx inattendu (400 invalid_store/invalid_product…) : on n'envoie
            // que des valeurs valides, donc traité comme fatal.
            _pendingRetry = null;
            _set(PurchaseState.verifyFatal, errorCode: e.code ?? 'bad_request');
          }
      }
    } on FormatException {
      // 200 au corps illisible : ne se corrige pas en rejouant.
      _pendingRetry = null;
      _set(PurchaseState.verifyFatal, errorCode: 'bad_response');
    } finally {
      _inFlight.remove(key);
    }
  }

  // --- « 1 heure supplémentaire » : flux + verify (ordre STRICT) ----------

  Future<void> _handleExtraHourOne(PurchaseDetails pd) async {
    _produitHeure = _produitDe(pd);
    switch (pd.status) {
      case PurchaseStatus.pending:
        _setExtra(ExtraHourPurchaseState.pendingStore);
        return;
      case PurchaseStatus.canceled:
        _setExtra(ExtraHourPurchaseState.canceled);
        return;
      case PurchaseStatus.error:
        _setExtra(
          ExtraHourPurchaseState.storeError,
          errorCode: pd.error?.code ?? 'store_error',
        );
        return;
      case PurchaseStatus.purchased:
        await _verifyAndCompleteExtraHour(pd);
        return;
      case PurchaseStatus.restored:
        // Android : un consommable « restauré » est un achat payé mais pas
        // encore consommé -> renvoyé au serveur (idempotent), puis consommé.
        if (_platform == TargetPlatform.android) {
          await _verifyAndCompleteExtraHour(pd);
          return;
        }
        // Apple ne restaure pas les consommables. Même si un plugin ou un
        // StoreKit local émet un événement inattendu, il ne doit jamais
        // recréditer une ancienne transaction.
        _extraHourPendingRetry = null;
        _setExtra(
          ExtraHourPurchaseState.verifyFatal,
          errorCode: 'consumable_not_restorable',
        );
        return;
    }
  }

  Future<void> _verifyAndCompleteExtraHour(PurchaseDetails pd) async {
    if (_disposed) return;
    _produitHeure = _produitDe(pd);

    final isAndroid = _platform == TargetPlatform.android;
    final isIOS = _platform == TargetPlatform.iOS;
    if (!isAndroid && !isIOS) {
      _extraHourPendingRetry = null;
      _setExtra(
        ExtraHourPurchaseState.verifyFatal,
        errorCode: 'unsupported_platform',
      );
      return;
    }

    // Google : purchase token = serverVerificationData. Apple : transaction
    // ID = purchaseID. Ne jamais substituer la preuve d'une plateforme à
    // l'autre.
    final String proof;
    if (isAndroid) {
      proof = pd.verificationData.serverVerificationData;
    } else {
      proof = pd.purchaseID ?? '';
    }
    if (proof.isEmpty) {
      _extraHourPendingRetry = null;
      _setExtra(
        ExtraHourPurchaseState.verifyFatal,
        errorCode: isAndroid ? 'missing_store_proof' : 'missing_transaction_id',
      );
      return;
    }

    final key = 'extra_hour|${pd.productID}|$proof';
    if (_inFlight.contains(key)) return;
    _inFlight.add(key);

    try {
      final token = await _auth.currentToken();
      if (_disposed) return;
      if (token == null || token.isEmpty) {
        _extraHourPendingRetry = pd;
        _setExtra(
          ExtraHourPurchaseState.requiresAuthentication,
          errorCode: 'requires_authentication',
        );
        return;
      }

      _setExtra(ExtraHourPurchaseState.verifying);

      final resp = isAndroid
          ? await _billing.verifyGooglePlayPurchase(
              bearer: token,
              productId: pd.productID,
              purchaseToken: proof,
            )
          : await _billing.verifyAppStorePurchase(
              bearer: token,
              productId: pd.productID,
              transactionId: proof,
            );
      if (_disposed) return;

      // ORDRE STRICT : verify 200 -> refresh wallet -> consommation.
      // Jamais d'ajout local de 3600 s : le serveur a déjà crédité le bucket
      // `purchased`, `refresh()` relit le portefeuille (bloc `time`).
      await _consultation.refresh();
      if (_disposed) return;

      // autoConsume:false -> consommation explicite ICI seulement, après le
      // serveur : l'heure redevient ré-achetable côté Play Billing.
      await _consume(pd);
      _extraHourPendingRetry = null;
      _setExtra(
        resp.purchase.alreadyCredited
            ? ExtraHourPurchaseState.alreadyCredited
            : ExtraHourPurchaseState.credited,
      );
    } on ApiUnauthorizedException {
      await _auth.invalidateSession();
      _extraHourPendingRetry = pd;
      _setExtra(
        ExtraHourPurchaseState.requiresAuthentication,
        errorCode: 'requires_authentication',
      );
    } on ApiNetworkException {
      _extraHourPendingRetry = pd;
      _setExtra(ExtraHourPurchaseState.verifyRetryable, errorCode: 'network');
    } on ApiException catch (e) {
      if (e.statusCode == 503 || e.statusCode >= 500) {
        _extraHourPendingRetry = pd;
        _setExtra(
          ExtraHourPurchaseState.verifyRetryable,
          errorCode: e.code ?? 'server_error',
        );
      } else {
        // 409 account_mismatch / 422 invalid_store_receipt / 400 -> fatal,
        // aucun completePurchase.
        _extraHourPendingRetry = null;
        _setExtra(
          ExtraHourPurchaseState.verifyFatal,
          errorCode: e.code ?? 'bad_request',
        );
      }
    } on FormatException {
      _extraHourPendingRetry = null;
      _setExtra(ExtraHourPurchaseState.verifyFatal, errorCode: 'bad_response');
    } finally {
      _inFlight.remove(key);
    }
  }

  // --- Lectures approfondies : flux + enregistrement (ordre STRICT) -------

  Future<void> _handleReadingOne(PurchaseDetails pd) async {
    _produitLecture = _produitDe(pd);
    switch (pd.status) {
      case PurchaseStatus.pending:
        _setReading(ReadingPurchaseState.pendingStore);
        return;
      case PurchaseStatus.canceled:
        _setReading(ReadingPurchaseState.canceled);
        return;
      case PurchaseStatus.error:
        _setReading(
          ReadingPurchaseState.storeError,
          errorCode: pd.error?.code ?? 'store_error',
        );
        return;
      case PurchaseStatus.purchased:
        await _verifyAndCompleteReading(pd);
        return;
      case PurchaseStatus.restored:
        // Android : lecture payée mais pas encore consommée -> renvoyée au
        // serveur (idempotent). Ailleurs : jamais « restaurée ».
        if (_platform == TargetPlatform.android) {
          await _verifyAndCompleteReading(pd);
        }
        return;
    }
  }

  Future<void> _verifyAndCompleteReading(PurchaseDetails pd) async {
    final readings = _readings;
    if (_disposed || readings == null) return;
    _produitLecture = _produitDe(pd);
    final isAndroid = _platform == TargetPlatform.android;
    final isIOS = _platform == TargetPlatform.iOS;
    if (!isAndroid && !isIOS) {
      _readingPendingRetry = null;
      _setReading(
        ReadingPurchaseState.verifyFatal,
        errorCode: 'unsupported_platform',
      );
      return;
    }
    final proof = isAndroid
        ? pd.verificationData.serverVerificationData
        : (pd.purchaseID ?? '');
    if (proof.isEmpty) {
      _readingPendingRetry = null;
      _setReading(
        ReadingPurchaseState.verifyFatal,
        errorCode: 'missing_store_proof',
      );
      return;
    }
    final key = 'reading|${pd.productID}|$proof';
    if (_inFlight.contains(key)) return;
    _inFlight.add(key);
    try {
      final token = await _auth.currentToken();
      if (_disposed) return;
      if (token == null || token.isEmpty) {
        _readingPendingRetry = pd;
        _setReading(
          ReadingPurchaseState.requiresAuthentication,
          errorCode: 'requires_authentication',
        );
        return;
      }
      _setReading(ReadingPurchaseState.verifying);
      final reading = await readings.recordPurchase(
        bearer: token,
        store: isAndroid ? kStoreGooglePlay : kStoreAppStore,
        productId: pd.productID,
        proof: proof,
        relativeId: _readingRelative[pd.productID],
      );
      if (_disposed) return;
      // ORDRE STRICT : enregistrement serveur 200 -> consommation
      // (Play Billing : la lecture redevient achetable).
      await _consume(pd);
      _readingPendingRetry = null;
      _readingRelative.remove(pd.productID);
      _deliveredReading = reading;
      _setReading(ReadingPurchaseState.delivered);
    } on ApiUnauthorizedException {
      await _auth.invalidateSession();
      _readingPendingRetry = pd;
      _setReading(
        ReadingPurchaseState.requiresAuthentication,
        errorCode: 'requires_authentication',
      );
    } on ApiNetworkException {
      _readingPendingRetry = pd;
      _setReading(ReadingPurchaseState.verifyRetryable, errorCode: 'network');
    } on ApiException catch (e) {
      if (e.statusCode >= 500) {
        _readingPendingRetry = pd;
        _setReading(
          ReadingPurchaseState.verifyRetryable,
          errorCode: e.code ?? 'server_error',
        );
      } else {
        _readingPendingRetry = null;
        _setReading(
          ReadingPurchaseState.verifyFatal,
          errorCode: e.code ?? 'bad_request',
        );
      }
    } on FormatException {
      _readingPendingRetry = null;
      _setReading(ReadingPurchaseState.verifyFatal, errorCode: 'bad_response');
    } finally {
      _inFlight.remove(key);
    }
  }

  // --- helpers ---------------------------------------------------------

  /// Achats NEUFS livrés depuis le lancement (abonnement, réponses, tirage).
  /// Sur iPhone, un compte invisible se voit alors proposer de créer son
  /// compte (20/11/2026). Les restaurations ne comptent pas.
  int get achatsLivres => _achatsLivres;
  int _achatsLivres = 0;

  void _set(PurchaseState state, {String? errorCode}) {
    if (_disposed) return;
    if (state == PurchaseState.active &&
        _state != PurchaseState.active &&
        _achatNeuf) {
      _achatsLivres++;
    }
    _state = state;
    _errorCode = errorCode;
    notifyListeners();
    _trackEtat(
      switch (state) {
        PurchaseState.productsUnavailable ||
        PurchaseState.storeUnavailable => 'products_unavailable',
        PurchaseState.pendingStore => 'purchase_pending',
        PurchaseState.canceled => 'purchase_canceled',
        PurchaseState.storeError => 'purchase_error',
        PurchaseState.verifyRetryable ||
        PurchaseState.verifyFatal ||
        PurchaseState.requiresAuthentication => 'purchase_verify_failed',
        PurchaseState.active => 'purchase_success',
        _ => null,
      },
      _produitPremium,
      errorCode,
      restaure: !_achatNeuf,
    );
  }

  void _setReading(ReadingPurchaseState state, {String? errorCode}) {
    if (_disposed) return;
    if (state == ReadingPurchaseState.delivered &&
        _readingState != ReadingPurchaseState.delivered) {
      _achatsLivres++;
    }
    _readingState = state;
    _readingError = errorCode;
    notifyListeners();
    _trackEtat(
      switch (state) {
        ReadingPurchaseState.pendingStore => 'purchase_pending',
        ReadingPurchaseState.canceled => 'purchase_canceled',
        ReadingPurchaseState.storeError => 'purchase_error',
        ReadingPurchaseState.verifyRetryable ||
        ReadingPurchaseState.verifyFatal ||
        ReadingPurchaseState.requiresAuthentication => 'purchase_verify_failed',
        ReadingPurchaseState.delivered => 'purchase_success',
        _ => null,
      },
      _produitLecture,
      errorCode,
    );
  }

  void _setExtra(ExtraHourPurchaseState state, {String? errorCode}) {
    if (_disposed) return;
    if (state == ExtraHourPurchaseState.credited &&
        _extraHourState != ExtraHourPurchaseState.credited) {
      _achatsLivres++;
    }
    _extraHourState = state;
    _extraHourError = errorCode;
    notifyListeners();
    _trackEtat(
      switch (state) {
        ExtraHourPurchaseState.unavailable => 'products_unavailable',
        ExtraHourPurchaseState.pendingStore => 'purchase_pending',
        ExtraHourPurchaseState.canceled => 'purchase_canceled',
        ExtraHourPurchaseState.storeError => 'purchase_error',
        ExtraHourPurchaseState.verifyRetryable ||
        ExtraHourPurchaseState.verifyFatal ||
        ExtraHourPurchaseState.requiresAuthentication =>
          'purchase_verify_failed',
        ExtraHourPurchaseState.credited => 'purchase_success',
        ExtraHourPurchaseState.alreadyCredited => 'purchase_success',
        _ => null,
      },
      _produitHeure,
      errorCode,
      restaure: state == ExtraHourPurchaseState.alreadyCredited,
    );
  }

  // --- mesure du tunnel d'achat ----------------------------------------

  void _trackEtat(
    String? event,
    String produit,
    String? errorCode, {
    bool restaure = false,
  }) {
    if (event == null) return;
    _track(
      event,
      produit,
      code: event == 'purchase_success' ? null : errorCode,
      restaure: event == 'purchase_success' ? restaure : null,
    );
  }

  /// Le magasin a-t-il ouvert sa fenêtre de paiement ?
  void _trackOuverture(bool ouvert, String produit) {
    if (_disposed) return;
    if (ouvert) {
      _track('purchase_store_opened', produit);
    } else {
      _track('purchase_error', produit, code: 'launch_refused');
    }
  }

  void _track(
    String event,
    String produit, {
    String? code,
    bool? restaure,
    bool ecran = false,
  }) {
    try {
      _onEvent(event, <String, dynamic>{
        if (produit.isNotEmpty) 'product': produit,
        if (code != null) 'code': codeCourt(code),
        'restored': ?restaure,
        if (ecran) 'screen': Journey.screen,
      });
    } on Object {
      // La mesure ne doit jamais gêner un achat.
    }
  }

  /// Code d'erreur court et sans contenu : caractères simples, 80 au plus.
  @visibleForTesting
  static String codeCourt(String code) {
    final propre = code
        .replaceAll(RegExp(r'[^A-Za-z0-9_.:()\-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    if (propre.isEmpty) return 'inconnu';
    return propre.length > 80 ? propre.substring(0, 80) : propre;
  }
}

/// Fournit [PurchaseController] à l'arbre de widgets (rebuild sur
/// `notifyListeners`). Même style que [AuthScope] / [ConsultationScope].
class PurchaseScope extends InheritedNotifier<PurchaseController> {
  const PurchaseScope({
    super.key,
    required PurchaseController controller,
    required super.child,
  }) : super(notifier: controller);

  static PurchaseController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PurchaseScope>();
    assert(scope != null, 'PurchaseScope introuvable dans l’arbre.');
    return scope!.notifier!;
  }

  static PurchaseController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PurchaseScope>()?.notifier;
}
