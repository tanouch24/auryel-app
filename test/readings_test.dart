import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/billing_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/readings_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/config/legal_texts.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/iap_gateway.dart';
import 'package:auryel/data/reading.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/readings_screen.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/state/purchase_controller.dart';

// Lectures approfondies à l'unité (11/10/2026).

class _Gateway implements IapGateway {
  final List<String> log = [];
  List<ProductDetails> products = [];
  final _ctrl = StreamController<List<PurchaseDetails>>.broadcast();

  void emit(List<PurchaseDetails> l) => _ctrl.add(l);

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async {
    log.add('query:${ids.contains(kReportYearProductId)}');
    return ProductDetailsResponse(productDetails: products, notFoundIDs: []);
  }

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _ctrl.stream;

  @override
  Future<bool> buyNonConsumable(ProductDetails product) async => true;

  @override
  Future<bool> buyConsumable(ProductDetails product) async {
    log.add('buy:${product.id}');
    return true;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async =>
      log.add('complete:${purchase.productID}');

  @override
  Future<void> restorePurchases() async {}

  @override
  Future<void> consumePurchase(PurchaseDetails purchase) async =>
      log.add('consume:${purchase.productID}');

  List<PurchaseDetails> unconsumed = [];

  @override
  Future<List<PurchaseDetails>> queryUnconsumedPurchases() async => unconsumed;
}

ProductDetails _product(String id, String price) => ProductDetails(
  id: id,
  title: id,
  description: '',
  price: price,
  rawPrice: 5.99,
  currencyCode: 'EUR',
  currencySymbol: '€',
);

PurchaseDetails _pd(String productId, {String token = 'gp-tok'}) {
  final pd = PurchaseDetails(
    purchaseID: 'pid',
    productID: productId,
    verificationData: PurchaseVerificationData(
      localVerificationData: 'l',
      serverVerificationData: token,
      source: 'test',
    ),
    transactionDate: '1',
    status: PurchaseStatus.purchased,
  );
  pd.pendingCompletePurchase = true;
  return pd;
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> _readingJson({String status = 'pending'}) => {
  'id': 'r1',
  'product_id': kReportCoupleProductId,
  'kind': 'couple',
  'status': status,
  'title': 'Lecture de couple',
};

({PurchaseController controller, _Gateway gateway, List<http.Request> requests})
_rig(Future<http.Response> Function(http.Request) handler) {
  final requests = <http.Request>[];
  final client = ApiClient(
    httpClient: MockClient((req) async {
      requests.add(req);
      return handler(req);
    }),
    baseUrl: 'http://test.local',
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
  final gateway = _Gateway();
  final controller = PurchaseController(
    billing: BillingApi(client),
    readings: ReadingsApi(client),
    gateway: gateway,
    auth: auth,
    consultation: ConsultationController(api: consultationApi, auth: auth),
    platformOverride: TargetPlatform.android,
  );
  addTearDown(controller.dispose);
  return (controller: controller, gateway: gateway, requests: requests);
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  group('données', () {
    test('Reading et catalogue lisent la réponse serveur', () {
      final c = ReadingCatalog.fromJson({
        'distress': false,
        'products': [
          {
            'product_id': kReportCoupleProductId,
            'kind': 'couple',
            'title': 'Lecture de couple',
            'description': 'd',
            'includes': ['a', 'b'],
            'needs_relative': true,
          },
        ],
      });
      expect(c.products.single.needsRelative, isTrue);
      expect(c.products.single.includes, ['a', 'b']);
      final r = Reading.fromJson({
        ..._readingJson(status: 'ready'),
        'content': '## A\ntexte',
        'advisor_name': 'Théa',
      });
      expect(r.isReady, isTrue);
      expect(r.advisorName, 'Théa');
      expect(
        Reading.fromJson(_readingJson(status: 'needs_relative')).status,
        ReadingStatus.needsRelative,
      );
    });

    test(
      'parseReadingSections découpe les titres « ## » et les paragraphes',
      () {
        final s = parseReadingSections(
          'Intro douce.\n\n## Amour\nUne **belle** phrase\nqui continue.\n\n'
          'Deuxième paragraphe.\n## Travail\nTout bouge.\n— Théa',
        );
        expect(s.map((e) => e.title), ['', 'Amour', 'Travail']);
        expect(s[1].paragraphs, [
          'Une belle phrase qui continue.',
          'Deuxième paragraphe.',
        ]);
        expect(s[2].paragraphs.single, 'Tout bouge. — Théa');
      },
    );
  });

  group('carte « Lectures approfondies » de l’Explorer', () {
    Future<void> pumpCard(WidgetTester t, PurchaseController? c) async {
      const card = MaterialApp(home: Scaffold(body: ReadingsEntryCard()));
      await t.pumpWidget(
        c == null ? card : PurchaseScope(controller: c, child: card),
      );
    }

    testWidgets('sans contrôleur d’achat : carte masquée', (t) async {
      await pumpCard(t, null);
      expect(find.byKey(const Key('explorer-readings')), findsNothing);
    });

    testWidgets('aucun prix Store de lecture chargé : carte masquée', (
      t,
    ) async {
      final rig = _rig((_) async => _json({}, 404));
      await t.runAsync(rig.controller.initialize);
      await pumpCard(t, rig.controller);
      expect(find.byKey(const Key('explorer-readings')), findsNothing);
    });

    testWidgets('un prix Store de lecture chargé : carte visible', (t) async {
      final rig = _rig((_) async => _json({}, 404));
      rig.gateway.products = [_product(kReportYearProductId, '5,99 €')];
      await t.runAsync(rig.controller.initialize);
      await pumpCard(t, rig.controller);
      expect(find.byKey(const Key('explorer-readings')), findsOneWidget);
    });
  });

  group('achat d’une lecture', () {
    test(
      'produits de lecture chargés depuis le Store, prix du Store',
      () async {
        final rig = _rig((_) async => _json({}, 404));
        rig.gateway.products = [_product(kReportYearProductId, '5,99 €')];
        await rig.controller.initialize();
        expect(rig.gateway.log.first, 'query:true');
        expect(
          rig.controller.readingProduct(kReportYearProductId)?.price,
          '5,99 €',
        );
        expect(rig.controller.readingProduct(kReportCoupleProductId), isNull);
      },
    );

    test(
      'achat -> POST readings/purchase avec le proche -> completePurchase',
      () async {
        final rig = _rig((req) async {
          if (req.url.path == '/api/app/readings/purchase') {
            return _json({
              'reading': _readingJson(),
              'already_recorded': false,
            });
          }
          return _json({}, 404);
        });
        rig.gateway.products = [_product(kReportCoupleProductId, '4,99 €')];
        await rig.controller.initialize();
        await rig.controller.buyReading(
          kReportCoupleProductId,
          relativeId: 'rel-1',
        );
        expect(rig.controller.readingState, ReadingPurchaseState.purchasing);
        rig.gateway.emit([_pd(kReportCoupleProductId)]);
        await _settle();
        final body =
            jsonDecode(rig.requests.single.body) as Map<String, dynamic>;
        expect(body, {
          'store': 'google_play',
          'product_id': kReportCoupleProductId,
          'purchase_token': 'gp-tok',
          'relative_id': 'rel-1',
        });
        expect(rig.gateway.log.last, 'consume:$kReportCoupleProductId');
        expect(rig.gateway.log.any((l) => l.startsWith('complete')), isFalse);
        expect(rig.controller.readingState, ReadingPurchaseState.delivered);
        expect(rig.controller.deliveredReading?.id, 'r1');
        // Aucune vérification « temps » : ce n'est pas un pack de minutes.
        expect(
          rig.requests.any((r) => r.url.path == '/api/billing/purchase'),
          isFalse,
        );
      },
    );

    test(
      '503 -> réessayable, achat NON finalisé, reprise sans racheter',
      () async {
        var fail = true;
        final rig = _rig((req) async {
          if (fail)
            return _json({'error': 'store_verification_unavailable'}, 503);
          return _json({'reading': _readingJson(), 'already_recorded': true});
        });
        rig.gateway.products = [_product(kReportYearProductId, '5,99 €')];
        await rig.controller.initialize();
        await rig.controller.buyReading(kReportYearProductId);
        rig.gateway.emit([_pd(kReportYearProductId)]);
        await _settle();
        expect(
          rig.controller.readingState,
          ReadingPurchaseState.verifyRetryable,
        );
        expect(
          rig.gateway.log.where(
            (l) => l.startsWith('complete') || l.startsWith('consume'),
          ),
          isEmpty,
        );
        fail = false;
        await rig.controller.retryReadingVerification();
        expect(rig.controller.readingState, ReadingPurchaseState.delivered);
        expect(rig.gateway.log.where((l) => l.startsWith('buy')).length, 1);
      },
    );

    test(
      'lecture restored (non consommée) -> enregistrée puis consommée',
      () async {
        final rig = _rig(
          (_) async =>
              _json({'reading': _readingJson(), 'already_recorded': true}),
        );
        rig.gateway.products = [_product(kReportYearProductId, '5,99 €')];
        await rig.controller.initialize();
        rig.gateway.emit([
          _pd(kReportYearProductId)..status = PurchaseStatus.restored,
        ]);
        await _settle();
        expect(rig.requests.single.url.path, '/api/app/readings/purchase');
        expect(rig.gateway.log.last, 'consume:$kReportYearProductId');
      },
    );

    test(
      'démarrage : lecture payée non consommée -> renvoyée au serveur',
      () async {
        final rig = _rig(
          (_) async =>
              _json({'reading': _readingJson(), 'already_recorded': false}),
        );
        rig.gateway.products = [_product(kReportYearProductId, '5,99 €')];
        rig.gateway.unconsumed = [_pd(kReportYearProductId)];
        await rig.controller.initialize();
        await _settle();
        expect(rig.requests.single.url.path, '/api/app/readings/purchase');
        expect(rig.gateway.log.last, 'consume:$kReportYearProductId');
      },
    );

    test('422 -> échec définitif, pas de completePurchase', () async {
      final rig = _rig(
        (_) async => _json({'error': 'invalid_store_receipt'}, 422),
      );
      rig.gateway.products = [_product(kReportYearProductId, '5,99 €')];
      await rig.controller.initialize();
      await rig.controller.buyReading(kReportYearProductId);
      rig.gateway.emit([_pd(kReportYearProductId)]);
      await _settle();
      expect(rig.controller.readingState, ReadingPurchaseState.verifyFatal);
      expect(rig.controller.readingError, 'invalid_store_receipt');
      expect(
        rig.gateway.log.where(
          (l) => l.startsWith('complete') || l.startsWith('consume'),
        ),
        isEmpty,
      );
    });
  });

  test('ReadingsApi.generate envoie le proche choisi', () async {
    final requests = <http.Request>[];
    final api = ReadingsApi(
      ApiClient(
        httpClient: MockClient((req) async {
          requests.add(req);
          return _json({
            'reading': {..._readingJson(status: 'ready'), 'content': 'x'},
          });
        }),
        baseUrl: 'http://test.local',
      ),
    );
    final r = await api.generate('tok', 'r1', relativeId: 'rel-9');
    expect(r.isReady, isTrue);
    expect(requests.single.url.path, '/api/app/readings/r1/generate');
    expect(jsonDecode(requests.single.body), {'relative_id': 'rel-9'});
  });

  test('confidentialité et conditions mentionnent les lectures', () {
    final privacy = kPrivacyPolicyInAppText.replaceAll('\n', ' ');
    expect(privacy, contains('Lectures approfondies'));
    expect(privacy, contains('supprimées avec votre compte'));
    final terms = kPremiumTermsInAppText.replaceAll('\n', ' ');
    expect(terms, contains('LECTURES APPROFONDIES'));
    expect(terms, contains('sans payer à nouveau'));
  });
}
