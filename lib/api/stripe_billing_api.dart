import 'api_client.dart';

/// Paiement WEB par Stripe Checkout (version navigateur uniquement).
///
///   POST /api/app/billing/stripe/checkout  (Bearer)
///     { "product_id": "…", "relative_id": "…" (lecture de couple, facultatif) }
///     -> { "url": "https://checkout.stripe.com/…" }
///     409 already_premium · 403 mode bien-être · 503 Stripe indisponible
///   POST /api/app/billing/stripe/portal    (Bearer)  {}
///     -> { "url": "https://billing.stripe.com/…" }   (404 sans abonnement)
///
/// Le crédit (Premium, temps, lecture) n'est JAMAIS décidé ici : il arrive
/// par le webhook Stripe côté serveur. L'app relit ensuite le solde.
class StripeBillingApi {
  StripeBillingApi(this._client);

  final ApiClient _client;

  static const String checkoutPath = '/api/app/billing/stripe/checkout';
  static const String portalPath = '/api/app/billing/stripe/portal';

  /// URL de la page de paiement Stripe pour [productId].
  Future<Uri> createCheckout({
    required String bearer,
    required String productId,
    String? relativeId,
  }) async {
    final json = await _client.postJson(checkoutPath, {
      'product_id': productId,
      if (relativeId != null && relativeId.isNotEmpty)
        'relative_id': relativeId,
    }, bearer: bearer);
    return parseStripeUrl(json, allowedHosts: kStripeCheckoutHosts);
  }

  /// URL du portail client Stripe (gérer / résilier l'abonnement web).
  /// 404 -> [ApiException] (aucun abonnement Stripe).
  Future<Uri> createPortal({required String bearer}) async {
    final json = await _client.postJson(
      portalPath,
      const <String, dynamic>{},
      bearer: bearer,
    );
    return parseStripeUrl(json, allowedHosts: kStripePortalHosts);
  }
}

/// Hôtes acceptés pour la page de paiement Stripe Checkout.
const Set<String> kStripeCheckoutHosts = {'checkout.stripe.com'};

/// Hôtes acceptés pour le portail client Stripe.
const Set<String> kStripePortalHosts = {'billing.stripe.com'};

/// `{"url": "https://…"}` -> [Uri]. Refuse tout ce qui n'est pas une URL
/// https absolue vers un hôte Stripe attendu ([allowedHosts]) : jamais de
/// redirection vers une adresse douteuse, même si le serveur était trompé.
Uri parseStripeUrl(
  Map<String, dynamic> json, {
  Set<String> allowedHosts = const {
    'checkout.stripe.com',
    'billing.stripe.com',
  },
}) {
  final raw = json['url'];
  if (raw is! String || raw.trim().isEmpty) {
    throw const FormatException('stripe: `url` absente');
  }
  final uri = Uri.tryParse(raw.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      (uri.hasPort && uri.port != 443) ||
      !allowedHosts.contains(uri.host.toLowerCase())) {
    throw const FormatException('stripe: `url` invalide');
  }
  return uri;
}
