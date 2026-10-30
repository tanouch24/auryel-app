import 'dart:async';

import '../data/purchase.dart';
import '../data/web_stripe_gateway.dart';

/// Retour de la page Stripe vers l'app web :
/// `https://app.auryelvoyance.com/?paiement=ok` ou `?paiement=annule`.
enum StripeReturn { none, ok, canceled }

const String kStripeReturnParam = 'paiement';

/// Lit `?paiement=` dans l'adresse de la page (avant le `#`).
StripeReturn parseStripeReturn(Uri uri) {
  final v = uri.queryParameters[kStripeReturnParam]?.trim().toLowerCase();
  return switch (v) {
    'ok' => StripeReturn.ok,
    'annule' || 'annulé' || 'cancel' || 'canceled' => StripeReturn.canceled,
    _ => StripeReturn.none,
  };
}

/// Même adresse sans `?paiement=` (les autres paramètres et le `#` restent).
Uri stripReturnParam(Uri uri) {
  if (!uri.queryParameters.containsKey(kStripeReturnParam)) return uri;
  final params = Map<String, String>.of(uri.queryParameters)
    ..remove(kStripeReturnParam);
  final base = Uri(
    scheme: uri.scheme,
    userInfo: uri.userInfo,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: uri.path,
    queryParameters: params.isEmpty ? null : params,
    fragment: uri.hasFragment ? uri.fragment : null,
  );
  return base;
}

/// Ce que l'app relit pendant l'attente du webhook.
class WebAccountSnapshot {
  const WebAccountSnapshot({
    required this.signedIn,
    required this.isPremium,
    required this.purchasedSeconds,
  });

  final bool signedIn;
  final bool isPremium;
  final int? purchasedSeconds;
}

/// Message affiché après un retour de Stripe.
class WebPaymentOutcome {
  const WebPaymentOutcome(this.message, {this.confirmed = false});

  final String message;

  /// `true` si le crédit a été vu côté serveur.
  final bool confirmed;
}

const String kWebPaymentCanceledMessage =
    'Paiement annulé : aucun montant n’a été débité.';

/// Traite un retour `?paiement=` : relit le solde / le statut Premium
/// plusieurs fois (le webhook Stripe peut arriver quelques secondes après la
/// redirection), puis renvoie le message de confirmation. Aucune promesse de
/// crédit n'est faite tant que le serveur ne l'a pas confirmé.
class WebPaymentReturnHandler {
  WebPaymentReturnHandler({
    required this.memoStore,
    required this.refresh,
    required this.snapshot,
    this.onConfirmed,
    this.attempts = 8,
    this.interval = const Duration(seconds: 2),
  });

  final WebCheckoutMemoStore memoStore;

  /// Relit le compte (`ConsultationController.refresh`). Ne lève jamais.
  final Future<void> Function() refresh;
  final WebAccountSnapshot Function() snapshot;

  /// Appelé une fois quand le serveur a confirmé l'achat (mesure Meta
  /// `Subscribe` pour un abonnement, sous accord uniquement).
  final void Function(String productId)? onConfirmed;
  final int attempts;
  final Duration interval;

  Future<WebPaymentOutcome?> handle(StripeReturn ret) async {
    if (ret == StripeReturn.none) return null;
    final memo = await memoStore.take();
    // Aucun paiement lancé depuis ce navigateur (lien `?paiement=` tapé ou
    // partagé, retour rejoué) : simple relecture du compte, aucun message
    // (jamais de faux « paiement reçu »).
    if (memo == null) {
      if (ret == StripeReturn.ok && snapshot().signedIn) {
        try {
          await refresh();
        } catch (_) {}
      }
      return null;
    }
    if (ret == StripeReturn.canceled) {
      return const WebPaymentOutcome(kWebPaymentCanceledMessage);
    }
    final productId = memo.productId;
    for (var i = 0; i < attempts; i++) {
      if (i > 0) await Future<void>.delayed(interval);
      final before = snapshot();
      if (!before.signedIn) continue; // session en cours de restauration
      try {
        await refresh();
      } catch (_) {
        continue;
      }
      if (_credited(memo, snapshot())) {
        onConfirmed?.call(productId);
        return WebPaymentOutcome(confirmedMessage(productId), confirmed: true);
      }
    }
    return WebPaymentOutcome(pendingMessage(productId));
  }

  static bool _credited(WebCheckoutMemo? memo, WebAccountSnapshot now) {
    if (!now.signedIn) return false;
    final id = memo?.productId;
    if (id == kPremiumMonthlyProductId || id == kPremiumYearlyProductId) {
      return now.isPremium;
    }
    if (id != null && kConsumableProductIds.contains(id)) {
      final before = memo?.purchasedSecondsBefore;
      final after = now.purchasedSeconds;
      if (before == null || after == null) return false;
      return after > before;
    }
    // Lecture ou produit inconnu : rien de lisible dans le solde, un
    // rafraîchissement réussi suffit.
    return true;
  }

  static String confirmedMessage(String? productId) {
    if (productId == kPremiumMonthlyProductId ||
        productId == kPremiumYearlyProductId) {
      return 'Merci ! Ton abonnement Premium est actif.';
    }
    if (productId != null && kConsumableProductIds.contains(productId)) {
      return 'Merci ! Ton temps de consultation a bien été ajouté.';
    }
    if (productId != null && isReadingProduct(productId)) {
      return 'Merci ! Ta lecture sera prête dans Profil › Mes lectures '
          'd’ici quelques instants.';
    }
    return 'Merci ! Ton paiement a bien été reçu.';
  }

  static String pendingMessage(String? productId) {
    if (productId != null && isReadingProduct(productId)) {
      return 'Paiement reçu. Ta lecture apparaîtra dans Profil › Mes '
          'lectures d’ici quelques instants.';
    }
    return 'Paiement reçu. Ton compte se met à jour, cela peut prendre '
        'une minute.';
  }
}
