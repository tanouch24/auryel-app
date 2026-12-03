// Champs privés injectés par des paramètres nommés publics.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:convert';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/api_client.dart';
import '../api/stripe_billing_api.dart';
import 'iap_gateway.dart';
import 'purchase.dart';
import 'reading.dart'
    show kReadingProductIds, kReportCoupleProductId, kReportYearProductId;

/// Prix affichés sur le WEB (aucun store pour les fournir). Ce sont les prix
/// des produits Stripe, identiques à ceux de Google Play / App Store.
/// Le montant réellement débité est celui de la page Stripe.
class WebPrice {
  const WebPrice(this.title, this.amount);

  final String title;

  /// Montant TTC en euros.
  final double amount;
}

const Map<String, WebPrice> kWebStripePrices = {
  kPremiumMonthlyProductId: WebPrice('Auryel Premium', 6.99),
  kPremiumYearlyProductId: WebPrice('Auryel Premium annuel', 49.99),
  // Consultation = 20 réponses + 1 tirage. Les produits en heures ne sont
  // plus vendus (03/12/2026 : plus aucun libellé en heures).
  kConsultationProductId: WebPrice('1 consultation (20 réponses)', 1.99),
  kPack3ConsultationsProductId: WebPrice('3 consultations (60 réponses)', 4.99),
  kTirageProductId: WebPrice('1 tirage', 0.99),
  kExtraHourProductId: WebPrice('Ancien produit (plus vendu)', 1.99),
  kPack3hProductId: WebPrice('Ancien pack (plus vendu)', 4.99),
  kPack10hProductId: WebPrice('Ancien pack (plus vendu)', 14.99),
  kReportYearProductId: WebPrice('Ton année à venir', 5.99),
  kReportCoupleProductId: WebPrice('Ta lecture de couple', 4.99),
};

/// « 6,99 € » (format français, comme Google Play).
String formatEuro(double amount) =>
    '${amount.toStringAsFixed(2).replaceAll('.', ',')} €';

/// Fiche produit construite depuis la table locale (même type que le store :
/// tout l'affichage existant — prix, prix barré, équivalent mensuel — marche
/// sans changement).
ProductDetails? webProductDetails(String id) {
  final p = kWebStripePrices[id];
  if (p == null) return null;
  return ProductDetails(
    id: id,
    title: p.title,
    description: p.title,
    price: formatEuro(p.amount),
    rawPrice: p.amount,
    currencyCode: 'EUR',
    currencySymbol: '€',
  );
}

/// Produit réglé avant la redirection vers Stripe, relu au retour pour savoir
/// quoi attendre (Premium, temps acheté, lecture).
class WebCheckoutMemo {
  const WebCheckoutMemo({
    required this.productId,
    required this.purchasedSecondsBefore,
  });

  final String productId;

  /// Temps acheté AVANT le paiement (`null` si inconnu).
  final int? purchasedSecondsBefore;

  Map<String, dynamic> toJson() => {
    'product_id': productId,
    'purchased_seconds': purchasedSecondsBefore,
  };

  static WebCheckoutMemo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['product_id'];
    if (id is! String || id.isEmpty) return null;
    final s = raw['purchased_seconds'];
    return WebCheckoutMemo(
      productId: id,
      purchasedSecondsBefore: s is int ? s : null,
    );
  }
}

/// Stockage du [WebCheckoutMemo] (localStorage sur le web).
abstract class WebCheckoutMemoStore {
  Future<void> save(WebCheckoutMemo memo);

  /// Lit ET efface (un retour de paiement ne se traite qu'une fois).
  Future<WebCheckoutMemo?> take();
}

class PrefsWebCheckoutMemoStore implements WebCheckoutMemoStore {
  const PrefsWebCheckoutMemoStore();

  static const String key = 'web_stripe_checkout_pending';

  @override
  Future<void> save(WebCheckoutMemo memo) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(memo.toJson()));
    } catch (_) {
      // Sans stockage : le retour fera un rafraîchissement générique.
    }
  }

  @override
  Future<WebCheckoutMemo?> take() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      await prefs.remove(key);
      if (raw == null) return null;
      return WebCheckoutMemo.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }
}

/// Échec d'ouverture du paiement web. `toString()` = [code] : le contrôleur
/// d'achat le range dans son `errorCode` (`buy_failed:<code>`), lu par
/// [webCheckoutErrorMessage].
class WebCheckoutException implements Exception {
  const WebCheckoutException(this.code);

  final String code;

  @override
  String toString() => code;
}

const String kWebCheckoutAlreadyPremium = 'already_premium';
const String kWebCheckoutUnavailable = 'stripe_unavailable';
const String kWebCheckoutForbidden = 'payment_forbidden';
const String kWebCheckoutRequiresAuth = 'requires_authentication';
const String kWebCheckoutRedirectFailed = 'redirect_failed';

/// Message clair pour un `errorCode` d'achat web, `null` si inconnu (le
/// message générique s'applique alors).
String? webCheckoutErrorMessage(String? errorCode) {
  if (errorCode == null) return null;
  final code = errorCode.startsWith('buy_failed:')
      ? errorCode.substring('buy_failed:'.length)
      : errorCode;
  return switch (code) {
    kWebCheckoutAlreadyPremium => 'Ton Premium est déjà actif.',
    kWebCheckoutUnavailable =>
      'Paiement momentanément indisponible, réessaie dans un instant.',
    kWebCheckoutForbidden => 'Le paiement n’est pas disponible ici.',
    kWebCheckoutRequiresAuth => 'Reconnecte-toi pour payer.',
    _ => null,
  };
}

/// Ouvre l'URL Stripe dans le MÊME onglet (Stripe renvoie ensuite vers
/// `https://app.auryelvoyance.com/?paiement=ok|annule`).
Future<bool> openInSameTab(Uri uri) =>
    launchUrl(uri, webOnlyWindowName: '_self');

/// Passerelle d'achat de la version WEB : Stripe Checkout.
///
/// - Produits : table locale [kWebStripePrices] (tous disponibles).
/// - Achat : `POST /api/app/billing/stripe/checkout` puis redirection dans
///   le même onglet. Aucun événement « acheté » n'est émis ici : le crédit
///   arrive par webhook serveur, relu au retour (`?paiement=ok`).
/// - Si la page est toujours là après [stuckDelay] (redirection bloquée,
///   retour arrière du navigateur), un événement `canceled` débloque le
///   bouton. Aucune vérification de reçu n'est déclenchée.
class WebStripeIapGateway implements IapGateway {
  WebStripeIapGateway({
    required StripeBillingApi api,
    required Future<String?> Function() tokenProvider,
    Future<bool> Function(Uri uri) openUrl = openInSameTab,
    Future<void> Function(String productId)? beforeRedirect,
    String? Function(String productId)? relativeIdFor,
    Future<void> Function()? onAlreadyPremium,
    this.stuckDelay = const Duration(seconds: 20),
  }) : _api = api,
       _tokenProvider = tokenProvider,
       _openUrl = openUrl,
       _beforeRedirect = beforeRedirect,
       _relativeIdFor = relativeIdFor,
       _onAlreadyPremium = onAlreadyPremium;

  final StripeBillingApi _api;
  final Future<String?> Function() _tokenProvider;
  final Future<bool> Function(Uri uri) _openUrl;
  final Future<void> Function(String productId)? _beforeRedirect;

  /// Proche déjà choisi pour une lecture de couple (sinon lecture « à
  /// compléter » après paiement).
  final String? Function(String productId)? _relativeIdFor;

  /// 409 `already_premium` : relire le compte pour afficher Premium actif.
  final Future<void> Function()? _onAlreadyPremium;
  final Duration stuckDelay;

  final StreamController<List<PurchaseDetails>> _updates =
      StreamController<List<PurchaseDetails>>.broadcast();
  Timer? _stuckTimer;

  /// Produits proposés sur le web (tous ceux de la table).
  static Set<String> get productIds => kWebStripePrices.keys.toSet();

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async {
    final found = <ProductDetails>[];
    final missing = <String>[];
    for (final id in ids) {
      final p = webProductDetails(id);
      if (p == null) {
        missing.add(id);
      } else {
        found.add(p);
      }
    }
    return ProductDetailsResponse(productDetails: found, notFoundIDs: missing);
  }

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _updates.stream;

  @override
  Future<bool> buyNonConsumable(ProductDetails product) => _checkout(product);

  @override
  Future<bool> buyConsumable(ProductDetails product) => _checkout(product);

  /// Erreurs levées en [WebCheckoutException] (le contrôleur les affiche via
  /// [webCheckoutErrorMessage]) : pas de session, déjà Premium, Stripe
  /// indisponible, refus serveur, redirection impossible.
  Future<bool> _checkout(ProductDetails product) async {
    final token = await _tokenProvider();
    if (token == null || token.isEmpty) {
      throw const WebCheckoutException(kWebCheckoutRequiresAuth);
    }
    final relativeId = product.id == kReportCoupleProductId
        ? _relativeIdFor?.call(product.id)
        : null;
    final Uri url;
    try {
      url = await _api.createCheckout(
        bearer: token,
        productId: product.id,
        relativeId: relativeId,
      );
    } on ApiUnauthorizedException {
      throw const WebCheckoutException(kWebCheckoutRequiresAuth);
    } on ApiForbiddenException {
      // En-tête X-App-Mode: wellbeing (jamais envoyé par la version web).
      throw const WebCheckoutException(kWebCheckoutForbidden);
    } on ApiNetworkException {
      throw const WebCheckoutException(kWebCheckoutUnavailable);
    } on FormatException {
      // URL absente ou hors Stripe : aucune redirection.
      throw const WebCheckoutException(kWebCheckoutRedirectFailed);
    } on ApiException catch (e) {
      if (e.statusCode == 409 && e.code == kWebCheckoutAlreadyPremium) {
        try {
          await _onAlreadyPremium?.call();
        } catch (_) {}
        throw const WebCheckoutException(kWebCheckoutAlreadyPremium);
      }
      if (e.statusCode >= 500) {
        throw const WebCheckoutException(kWebCheckoutUnavailable);
      }
      throw WebCheckoutException(e.code ?? 'http_${e.statusCode}');
    }
    await _beforeRedirect?.call(product.id);
    final opened = await _openUrl(url);
    if (!opened) {
      throw const WebCheckoutException(kWebCheckoutRedirectFailed);
    }
    _stuckTimer?.cancel();
    _stuckTimer = Timer(stuckDelay, () => _emitCanceled(product.id));
    return true;
  }

  void _emitCanceled(String productId) {
    if (_updates.isClosed) return;
    _updates.add([
      PurchaseDetails(
        productID: productId,
        verificationData: PurchaseVerificationData(
          localVerificationData: '',
          serverVerificationData: '',
          source: 'stripe',
        ),
        transactionDate: null,
        status: PurchaseStatus.canceled,
      ),
    ]);
  }

  @override
  Future<void> consumePurchase(PurchaseDetails purchase) async {}

  @override
  Future<List<PurchaseDetails>> queryUnconsumedPurchases() async =>
      const <PurchaseDetails>[];

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {}

  /// Rien à restaurer : le serveur connaît déjà les achats Stripe.
  @override
  Future<void> restorePurchases() async {}
}

/// `true` pour un produit de lecture approfondie.
bool isReadingProduct(String id) => kReadingProductIds.contains(id);
