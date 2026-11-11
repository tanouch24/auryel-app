import 'dart:convert';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/stripe_billing_api.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/billing_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/readings_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/state/purchase_controller.dart';
import 'package:auryel/data/purchase.dart';
import 'package:auryel/data/reading.dart';
import 'package:auryel/data/subscription_manager.dart';
import 'package:auryel/data/web_stripe_gateway.dart';
import 'package:auryel/state/web_payment_return.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

class _Http {
  final requests = <http.Request>[];
  int status = 200;
  Object body = {'url': 'https://checkout.stripe.com/c/pay/cs_test_123'};

  StripeBillingApi api() => StripeBillingApi(
    ApiClient(
      baseUrl: 'http://test.local',
      httpClient: MockClient((req) async {
        requests.add(req);
        return http.Response(
          jsonEncode(body),
          status,
          headers: {'content-type': 'application/json'},
        );
      }),
    ),
  );
}

class _MemoStore implements WebCheckoutMemoStore {
  WebCheckoutMemo? memo;

  @override
  Future<void> save(WebCheckoutMemo m) async => memo = m;

  @override
  Future<WebCheckoutMemo?> take() async {
    final m = memo;
    memo = null;
    return m;
  }
}

void main() {
  group('table des prix web', () {
    test('tous les produits des stores, en euros', () {
      expect(kWebStripePrices.keys.toSet(), {
        kPremiumMonthlyProductId,
        kPremiumYearlyProductId,
        ...kConsumableProductIds,
        ...kReadingProductIds,
      });
      final monthly = webProductDetails(kPremiumMonthlyProductId)!;
      expect(monthly.price, '6,99 €');
      expect(monthly.currencyCode, 'EUR');
      expect(webProductDetails(kPremiumYearlyProductId)!.rawPrice, 49.99);
      expect(webProductDetails(kExtraHourProductId)!.price, '1,99 €');
      expect(webProductDetails(kConsultationProductId)!.price, '1,99 €');
      expect(webProductDetails(kPack3ConsultationsProductId)!.rawPrice, 4.99);
      expect(webProductDetails(kPack3hProductId)!.rawPrice, 4.99);
      expect(webProductDetails(kPack10hProductId)!.rawPrice, 14.99);
      expect(webProductDetails(kReportYearProductId)!.rawPrice, 5.99);
      expect(webProductDetails(kReportCoupleProductId)!.rawPrice, 4.99);
      expect(webProductDetails('inconnu'), isNull);
    });

    test('libellé identique à Android (prix en euros)', () {
      final monthly = webProductDetails(kPremiumMonthlyProductId);
      expect(premiumPriceLabel(monthly), '6,99 €/mois');
    });
  });

  group('WebStripeIapGateway', () {
    test('produits : table locale, inconnus en notFoundIDs', () async {
      final gw = WebStripeIapGateway(
        api: _Http().api(),
        tokenProvider: () async => 'tok',
      );
      expect(await gw.isAvailable(), isTrue);
      final r = await gw.queryProductDetails({
        kPremiumMonthlyProductId,
        kReportCoupleProductId,
        'nope',
      });
      expect(r.productDetails.map((p) => p.id).toSet(), {
        kPremiumMonthlyProductId,
        kReportCoupleProductId,
      });
      expect(r.notFoundIDs, ['nope']);
    });

    test('achat : checkout authentifié, mémo, redirection', () async {
      final h = _Http();
      final opened = <Uri>[];
      final memos = <String>[];
      final gw = WebStripeIapGateway(
        api: h.api(),
        tokenProvider: () async => 'tok',
        openUrl: (u) async {
          opened.add(u);
          return true;
        },
        beforeRedirect: (id) async => memos.add(id),
      );
      final ok = await gw.buyNonConsumable(
        webProductDetails(kPremiumYearlyProductId)!,
      );
      expect(ok, isTrue);
      expect(h.requests, hasLength(1));
      final req = h.requests.single;
      expect(req.method, 'POST');
      expect(req.url.path, '/api/app/billing/stripe/checkout');
      expect(req.headers['Authorization'], 'Bearer tok');
      expect(jsonDecode(req.body), {'product_id': kPremiumYearlyProductId});
      expect(memos, [kPremiumYearlyProductId]);
      expect(opened.single.toString(), startsWith('https://checkout.stripe'));
    });

    test('consommable : même route, bon identifiant', () async {
      final h = _Http();
      final gw = WebStripeIapGateway(
        api: h.api(),
        tokenProvider: () async => 'tok',
        openUrl: (_) async => true,
      );
      await gw.buyConsumable(webProductDetails(kPack10hProductId)!);
      expect(jsonDecode(h.requests.single.body), {
        'product_id': kPack10hProductId,
      });
    });

    test('sans session : aucune requête, erreur', () async {
      final h = _Http();
      final gw = WebStripeIapGateway(
        api: h.api(),
        tokenProvider: () async => null,
        openUrl: (_) async => true,
      );
      await expectLater(
        gw.buyConsumable(webProductDetails(kExtraHourProductId)!),
        throwsA(
          isA<WebCheckoutException>().having(
            (e) => e.code,
            'code',
            kWebCheckoutRequiresAuth,
          ),
        ),
      );
      expect(h.requests, isEmpty);
    });

    test('erreur serveur : propagée, pas de redirection', () async {
      final h = _Http()
        ..status = 503
        ..body = {'error': 'stripe_not_configured'};
      var opened = false;
      final gw = WebStripeIapGateway(
        api: h.api(),
        tokenProvider: () async => 'tok',
        openUrl: (_) async => opened = true,
      );
      await expectLater(
        gw.buyNonConsumable(webProductDetails(kPremiumMonthlyProductId)!),
        throwsA(
          isA<WebCheckoutException>().having(
            (e) => e.code,
            'code',
            kWebCheckoutUnavailable,
          ),
        ),
      );
      expect(opened, isFalse);
    });

    Future<WebCheckoutException> failWith(
      int status,
      Map<String, dynamic> body, {
      Future<void> Function()? onAlreadyPremium,
    }) async {
      final h = _Http()
        ..status = status
        ..body = body;
      var opened = false;
      final gw = WebStripeIapGateway(
        api: h.api(),
        tokenProvider: () async => 'tok',
        openUrl: (_) async => opened = true,
        onAlreadyPremium: onAlreadyPremium,
      );
      try {
        await gw.buyNonConsumable(webProductDetails(kPremiumMonthlyProductId)!);
      } on WebCheckoutException catch (e) {
        expect(opened, isFalse);
        return e;
      }
      fail('aucune erreur');
    }

    test('409 already_premium : relit le compte, message clair', () async {
      var refreshed = 0;
      final e = await failWith(409, {
        'error': 'already_premium',
      }, onAlreadyPremium: () async => refreshed++);
      expect(e.code, kWebCheckoutAlreadyPremium);
      expect(refreshed, 1);
      expect(
        webCheckoutErrorMessage('buy_failed:$e'),
        'Ton Premium est déjà actif.',
      );
    });

    test('403 (mode bien-être) : refus propre', () async {
      final e = await failWith(403, {'error': 'wellbeing_mode'});
      expect(e.code, kWebCheckoutForbidden);
      expect(webCheckoutErrorMessage('buy_failed:$e'), isNotNull);
    });

    test('503 : paiement momentanément indisponible', () async {
      final e = await failWith(503, {'error': 'stripe_unavailable'});
      expect(
        webCheckoutErrorMessage('buy_failed:$e'),
        'Paiement momentanément indisponible, réessaie dans un instant.',
      );
    });

    test('code inconnu : message générique', () {
      expect(webCheckoutErrorMessage('buy_failed:http_400'), isNull);
      expect(webCheckoutErrorMessage(null), isNull);
    });

    test('lecture de couple : relative_id envoyé si choisi', () async {
      final h = _Http();
      String? relative = 'rel-42';
      final gw = WebStripeIapGateway(
        api: h.api(),
        tokenProvider: () async => 'tok',
        openUrl: (_) async => true,
        relativeIdFor: (_) => relative,
      );
      await gw.buyConsumable(webProductDetails(kReportCoupleProductId)!);
      expect(jsonDecode(h.requests.last.body), {
        'product_id': kReportCoupleProductId,
        'relative_id': 'rel-42',
      });
      relative = null;
      await gw.buyConsumable(webProductDetails(kReportCoupleProductId)!);
      expect(jsonDecode(h.requests.last.body), {
        'product_id': kReportCoupleProductId,
      });
      relative = 'rel-42';
      await gw.buyConsumable(webProductDetails(kReportYearProductId)!);
      expect(jsonDecode(h.requests.last.body), {
        'product_id': kReportYearProductId,
      });
    });

    test('URL non https refusée', () async {
      final h = _Http()..body = {'url': 'http://evil.example/pay'};
      var opened = false;
      final gw = WebStripeIapGateway(
        api: h.api(),
        tokenProvider: () async => 'tok',
        openUrl: (_) async => opened = true,
      );
      await expectLater(
        gw.buyNonConsumable(webProductDetails(kPremiumMonthlyProductId)!),
        throwsA(
          isA<WebCheckoutException>().having(
            (e) => e.code,
            'code',
            kWebCheckoutRedirectFailed,
          ),
        ),
      );
      expect(opened, isFalse);
    });

    test('page restée ouverte : événement « annulé » qui débloque', () async {
      final gw = WebStripeIapGateway(
        api: _Http().api(),
        tokenProvider: () async => 'tok',
        openUrl: (_) async => true,
        stuckDelay: const Duration(milliseconds: 10),
      );
      final events = <List<PurchaseDetails>>[];
      final sub = gw.purchaseStream.listen(events.add);
      await gw.buyConsumable(webProductDetails(kPack3hProductId)!);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      await sub.cancel();
      expect(events, hasLength(1));
      expect(events.single.single.productID, kPack3hProductId);
      expect(events.single.single.status, PurchaseStatus.canceled);
    });
  });

  group('portail Stripe', () {
    test('ouvre l’URL du portail', () async {
      final h = _Http()
        ..body = {'url': 'https://billing.stripe.com/p/session/x'};
      final opened = <Uri>[];
      final m = StripePortalSubscriptionManager(
        api: h.api(),
        tokenProvider: () async => 'tok',
        openUrl: (u) async {
          opened.add(u);
          return true;
        },
      );
      expect(await m.openManagement(), isTrue);
      expect(h.requests.single.url.path, '/api/app/billing/stripe/portal');
      expect(opened.single.host, 'billing.stripe.com');
    });

    test('404 (aucun abonnement Stripe) : false, jamais d’exception', () async {
      final h = _Http()
        ..status = 404
        ..body = {'error': 'no_stripe_subscription'};
      final m = StripePortalSubscriptionManager(
        api: h.api(),
        tokenProvider: () async => 'tok',
        openUrl: (_) async => true,
      );
      expect(await m.openManagement(), isFalse);
    });
  });

  group('retour ?paiement=', () {
    test('parsing', () {
      expect(
        parseStripeReturn(
          Uri.parse('https://app.auryelvoyance.com/?paiement=ok'),
        ),
        StripeReturn.ok,
      );
      expect(
        parseStripeReturn(
          Uri.parse('https://app.auryelvoyance.com/?paiement=annule#/'),
        ),
        StripeReturn.canceled,
      );
      expect(
        parseStripeReturn(Uri.parse('https://app.auryelvoyance.com/')),
        StripeReturn.none,
      );
      expect(
        parseStripeReturn(Uri.parse('https://app.auryelvoyance.com/?x=1')),
        StripeReturn.none,
      );
      expect(
        parseStripeReturn(Uri.parse('https://a.com/?paiement=autre')),
        StripeReturn.none,
      );
    });

    test('nettoyage de l’adresse', () {
      expect(
        stripReturnParam(
          Uri.parse('https://app.auryelvoyance.com/?paiement=ok'),
        ).toString(),
        'https://app.auryelvoyance.com/',
      );
      expect(
        stripReturnParam(
          Uri.parse('https://app.auryelvoyance.com/?a=1&paiement=ok#/'),
        ).toString(),
        'https://app.auryelvoyance.com/?a=1#/',
      );
    });

    WebPaymentReturnHandler handler(
      _MemoStore store,
      List<WebAccountSnapshot> states, {
      void Function()? onRefresh,
      void Function(String productId)? onConfirmed,
    }) {
      var i = 0;
      return WebPaymentReturnHandler(
        memoStore: store,
        refresh: () async {
          onRefresh?.call();
          if (i < states.length - 1) i++;
        },
        snapshot: () {
          final s = states[i];
          // Session pas encore restaurée : elle l'est à l'essai suivant.
          if (!s.signedIn && i < states.length - 1) i++;
          return s;
        },
        onConfirmed: onConfirmed,
        attempts: 5,
        interval: Duration.zero,
      );
    }

    const out = WebAccountSnapshot(
      signedIn: false,
      isPremium: false,
      purchasedSeconds: null,
    );

    test(
      'annulé : message neutre, mémo effacé, aucun rafraîchissement',
      () async {
        final store = _MemoStore()
          ..memo = const WebCheckoutMemo(
            productId: kPremiumMonthlyProductId,
            purchasedSecondsBefore: 0,
          );
        var refreshed = 0;
        final r = await handler(store, [
          out,
        ], onRefresh: () => refreshed++).handle(StripeReturn.canceled);
        expect(r!.message, kWebPaymentCanceledMessage);
        expect(r.confirmed, isFalse);
        expect(store.memo, isNull);
        expect(refreshed, 0);
      },
    );

    test('Premium : réessaie jusqu’au webhook', () async {
      final store = _MemoStore()
        ..memo = const WebCheckoutMemo(
          productId: kPremiumMonthlyProductId,
          purchasedSecondsBefore: 0,
        );
      var refreshed = 0;
      final confirmed = <String>[];
      final r = await handler(
        store,
        const [
          out,
          WebAccountSnapshot(
            signedIn: true,
            isPremium: false,
            purchasedSeconds: 0,
          ),
          WebAccountSnapshot(
            signedIn: true,
            isPremium: false,
            purchasedSeconds: 0,
          ),
          WebAccountSnapshot(
            signedIn: true,
            isPremium: true,
            purchasedSeconds: 0,
          ),
        ],
        onRefresh: () => refreshed++,
        onConfirmed: confirmed.add,
      ).handle(StripeReturn.ok);
      expect(r!.confirmed, isTrue);
      expect(r.message, contains('Premium est actif'));
      expect(refreshed, greaterThanOrEqualTo(2));
      // Mesure Meta « Subscribe » : une seule fois, après confirmation serveur.
      expect(confirmed, [kPremiumMonthlyProductId]);
    });

    test('pack : confirmé quand le temps acheté augmente', () async {
      final store = _MemoStore()
        ..memo = const WebCheckoutMemo(
          productId: kPack3hProductId,
          purchasedSecondsBefore: 600,
        );
      final r = await handler(store, const [
        WebAccountSnapshot(
          signedIn: true,
          isPremium: false,
          purchasedSeconds: 600,
        ),
        WebAccountSnapshot(
          signedIn: true,
          isPremium: false,
          purchasedSeconds: 11400,
        ),
      ]).handle(StripeReturn.ok);
      expect(r!.confirmed, isTrue);
      expect(r.message, contains('temps de consultation'));
    });

    test('webhook en retard : message d’attente, aucune promesse', () async {
      final store = _MemoStore()
        ..memo = const WebCheckoutMemo(
          productId: kExtraHourProductId,
          purchasedSecondsBefore: 0,
        );
      final r = await handler(store, const [
        WebAccountSnapshot(
          signedIn: true,
          isPremium: false,
          purchasedSeconds: 0,
        ),
      ]).handle(StripeReturn.ok);
      expect(r!.confirmed, isFalse);
      expect(r.message, contains('se met à jour'));
    });

    test('lecture : message vers Mes lectures', () async {
      final store = _MemoStore()
        ..memo = const WebCheckoutMemo(
          productId: kReportYearProductId,
          purchasedSecondsBefore: 0,
        );
      final r = await handler(store, const [
        WebAccountSnapshot(
          signedIn: true,
          isPremium: false,
          purchasedSeconds: 0,
        ),
      ]).handle(StripeReturn.ok);
      expect(r!.message, contains('Mes lectures'));
    });

    test('rien à faire sans paramètre', () async {
      final r = await handler(_MemoStore(), [out]).handle(StripeReturn.none);
      expect(r, isNull);
    });
  });

  group('PurchaseController + passerelle web', () {
    test('tous les produits chargés, achat -> checkout Stripe', () async {
      final h = _Http();
      final client = ApiClient(
        baseUrl: 'http://test.local',
        httpClient: MockClient((req) async {
          h.requests.add(req);
          return http.Response(
            jsonEncode(h.body),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final consultationApi = ConsultationApi(client);
      final auth = AuthController(
        repository: AuthRepository(
          api: AuthApi(client),
          tokenStore: InMemoryTokenStore('tok'),
        ),
        profileApi: ProfileApi(client),
        consultationApi: consultationApi,
        tirageApi: TirageApi(client),
      );
      final consultation = ConsultationController(
        api: consultationApi,
        auth: auth,
      );
      final opened = <Uri>[];
      late final PurchaseController controller;
      controller = PurchaseController(
        billing: BillingApi(client),
        readings: ReadingsApi(client),
        gateway: WebStripeIapGateway(
          api: StripeBillingApi(client),
          tokenProvider: auth.currentToken,
          openUrl: (u) async {
            opened.add(u);
            return true;
          },
          relativeIdFor: (id) => controller.readingRelativeFor(id),
        ),
        auth: auth,
        consultation: consultation,
      );
      addTearDown(() {
        controller.dispose();
        consultation.dispose();
      });
      await controller.initialize();
      expect(controller.state, PurchaseState.idle);
      expect(controller.canBuy, isTrue);
      expect(controller.yearlyProduct, isNotNull);
      expect(controller.canBuyExtraHour, isTrue);
      expect(controller.packProduct(kPack10hProductId), isNotNull);
      // Lectures approfondies visibles sur le web (produits Stripe).
      expect(controller.hasReadingProducts, isTrue);

      await controller.buyPremium(yearly: true);
      expect(controller.state, PurchaseState.purchasing);
      expect(jsonDecode(h.requests.last.body), {
        'product_id': kPremiumYearlyProductId,
      });
      expect(opened, hasLength(1));

      await controller.buyReading(kReportCoupleProductId, relativeId: 'r1');
      expect(jsonDecode(h.requests.last.body), {
        'product_id': kReportCoupleProductId,
        'relative_id': 'r1',
      });
    });
  });

  test('mobile : gestion d’abonnement inchangée hors web', () {
    expect(
      manageSubscriptionFallbackMessage,
      'Ouvre l’app Google Play puis Abonnements pour gérer ou résilier '
      'ton abonnement Auryel.',
    );
    expect(
      defaultSubscriptionManager,
      isNot(isA<StripePortalSubscriptionManager>()),
    );
  });

  group('audit 19/10 : sécurité du paiement web', () {
    test('URL hors Stripe refusée (checkout et portail)', () {
      for (final bad in [
        'https://evil.example/pay',
        'https://checkout.stripe.com.evil.example/x',
        'https://user@checkout.stripe.com/x',
        'https://checkout.stripe.com:8443/x',
        'http://checkout.stripe.com/x',
        'javascript:alert(1)',
      ]) {
        expect(
          () =>
              parseStripeUrl({'url': bad}, allowedHosts: kStripeCheckoutHosts),
          throwsFormatException,
          reason: bad,
        );
      }
      expect(
        () => parseStripeUrl({
          'url': 'https://billing.stripe.com/p/x',
        }, allowedHosts: kStripeCheckoutHosts),
        throwsFormatException,
      );
      expect(
        parseStripeUrl({
          'url': 'https://checkout.stripe.com/c/pay/cs_1',
        }, allowedHosts: kStripeCheckoutHosts).host,
        'checkout.stripe.com',
      );
    });

    test('checkout vers un autre domaine : aucune redirection', () async {
      final h = _Http()..body = {'url': 'https://evil.example/pay'};
      final opened = <Uri>[];
      final gw = WebStripeIapGateway(
        api: h.api(),
        tokenProvider: () async => 'tok',
        openUrl: (u) async {
          opened.add(u);
          return true;
        },
      );
      await expectLater(
        gw.buyConsumable(webProductDetails(kPack3hProductId)!),
        throwsA(
          isA<WebCheckoutException>().having(
            (e) => e.code,
            'code',
            kWebCheckoutRedirectFailed,
          ),
        ),
      );
      expect(opened, isEmpty);
    });

    test('?paiement=ok sans paiement lancé ici : aucun message', () async {
      var refreshed = 0;
      final r = await WebPaymentReturnHandler(
        memoStore: _MemoStore(),
        refresh: () async => refreshed++,
        snapshot: () => const WebAccountSnapshot(
          signedIn: true,
          isPremium: false,
          purchasedSeconds: 0,
        ),
        attempts: 3,
        interval: Duration.zero,
      ).handle(StripeReturn.ok);
      expect(r, isNull);
      expect(refreshed, 1);
    });
  });
}
