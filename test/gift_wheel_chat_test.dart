// Roue cadeau et envoi dans le chat (bugs web du 20/10/2026).
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'package:auryel/config/roue_config.dart';
import 'package:auryel/config/ads_config.dart';
import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/billing_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/widgets/gift_wheel_dialog.dart';
import 'package:auryel/api/structured_explorer_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/consultation.dart';
import 'package:auryel/data/iap_gateway.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/purchase.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/chat_screen.dart';
import 'package:auryel/screens/premium_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/state/purchase_controller.dart';
import 'package:auryel/widgets/advisors_carousel.dart';

// 11/10/2026 — délai réseau long pour l'IA, aucune promotion en détresse,
// prix barré seulement face à un prix Store en euros, mentions légales
// annuel + packs.

class _Gateway implements IapGateway {
  _Gateway(this.products);
  final List<ProductDetails> products;
  final _ctrl = StreamController<List<PurchaseDetails>>.broadcast();
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(
        productDetails: products,
        notFoundIDs: [
          for (final id in ids)
            if (!products.any((p) => p.id == id)) id,
        ],
      );
  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _ctrl.stream;
  @override
  Future<bool> buyNonConsumable(ProductDetails p) async => false;
  @override
  Future<bool> buyConsumable(ProductDetails p) async => false;
  @override
  Future<void> completePurchase(PurchaseDetails p) async {}
  @override
  Future<void> restorePurchases() async {}
  @override
  Future<void> consumePurchase(PurchaseDetails p) async {}
  @override
  Future<List<PurchaseDetails>> queryUnconsumedPurchases() async =>
      const <PurchaseDetails>[];
}

ProductDetails _monthly({String price = '4,99 €', String currency = 'EUR'}) =>
    ProductDetails(
      id: kPremiumMonthlyProductId,
      title: 'Auryel Premium',
      description: 'desc',
      price: price,
      rawPrice: 4.99,
      currencyCode: currency,
      currencySymbol: currency == 'EUR' ? '€' : r'$',
    );

http.Response _json(Map<String, dynamic> body, [int status = 200]) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

Map<String, dynamic> _exhausted({bool? distress}) => {
  'error': 'time_exhausted',
  'consultation': null,
  'time': {
    'first_free_remaining_seconds': 0,
    'premium_remaining_seconds': 0,
    'purchased_remaining_seconds': 0,
    'total_remaining_seconds': 0,
    'window_active': false,
    'window_expires_at': null,
  },
  'quota': {'is_premium': false, 'monthly_limit': 8, 'monthly_used': 8},
  'distress': ?distress,
};

typedef _Env = ({
  AuthController auth,
  ConsultationController consultation,
  PurchaseController purchase,
});

Future<_Env> _env(
  Future<http.Response> Function(http.Request) handler, {
  List<ProductDetails> products = const [],
}) async {
  final client = ApiClient(
    httpClient: MockClient(handler),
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
    rewardsApi: RewardsApi(client),
  );
  final consultation = ConsultationController(api: consultationApi, auth: auth);
  final purchase = PurchaseController(
    billing: BillingApi(client),
    gateway: _Gateway(products),
    auth: auth,
    consultation: consultation,
    platformOverride: TargetPlatform.android,
  );
  await purchase.loadProducts();
  addTearDown(() {
    purchase.dispose();
    consultation.dispose();
  });
  return (auth: auth, consultation: consultation, purchase: purchase);
}

Future<void> _pumpChat(WidgetTester t, _Env e) {
  final state = AuryelState(
    repository: LocalOnboardingRepository(),
    initial: OnboardingRecord(
      userId: 'u',
      selectedAdvisor: 'Séléna',
      firstName: 'N',
      birthDate: DateTime(1994, 1, 1),
      portraitData: 'x',
      portraitFeedback: 'y',
      onboardingCompleted: true,
    ),
  );
  return t.pumpWidget(
    AuthScope(
      controller: e.auth,
      child: AuryelStateScope(
        state: state,
        child: ConsultationScope(
          controller: e.consultation,
          child: PurchaseScope(
            controller: e.purchase,
            child: MaterialApp(
              home: ChatScreen(advisor: advisorByNameOrNull('Séléna')!),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _sendFirstMessage(WidgetTester t) async {
  await t.enterText(find.byType(TextField), 'coucou');
  await t.pump();
  await t.tap(find.byKey(const Key('chat-send-button')));
  await t.pumpAndSettle();
  await t.tap(find.text('Commencer'));
}

Future<void> _pumpPremium(WidgetTester t, _Env e) => t.pumpWidget(
  ConsultationScope(
    controller: e.consultation,
    child: PurchaseScope(
      controller: e.purchase,
      child: const MaterialApp(home: PremiumScreen()),
    ),
  ),
);

Future<http.Response> _noRoute(http.Request _) async => _json({}, 404);

void main() {
  // Roue et réponse floutée coupées depuis le 11/11/2026 : ces tests
  // vérifient l'ancien comportement, gardé derrière l'interrupteur.
  setUp(() => debugSetRoueEtApercu(true));
  tearDown(() => debugSetRoueEtApercu(null));
  testWidgets('roue cadeau : Continuer ferme et relance, un seul tirage', (
    t,
  ) async {
    var spins = 0;
    var messages = 0;
    var credited = false;
    final e = await _env((req) async {
      final path = req.url.path;
      if (path == '/api/consultation/message') {
        messages++;
        if (!credited) return _json(_exhausted(), 402);
        return _json({
          'reply': 'Merci, reprenons.',
          'quota': {'is_premium': false},
        });
      }
      if (path == '/api/app/rewards/gift-wheel') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if (body['check'] == true) {
          return _json({'eligible': true, 'credited': false});
        }
        spins++;
        credited = true;
        return _json({
          'eligible': true,
          'credited': true,
          'credited_seconds': 180,
          'time': {
            'first_free_remaining_seconds': 0,
            'premium_remaining_seconds': 0,
            'purchased_remaining_seconds': 180,
            'total_remaining_seconds': 180,
            'window_active': false,
            'window_expires_at': null,
          },
          'quota': {'is_premium': false},
        });
      }
      return _noRoute(req);
    });
    await _pumpChat(t, e);
    await _sendFirstMessage(t);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('gift-wheel-spin')), findsOneWidget);
    await t.tap(find.byKey(const Key('gift-wheel-spin')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('gift-wheel-continue')), findsOneWidget);
    await t.tap(find.byKey(const Key('gift-wheel-continue')));
    await t.pump(const Duration(seconds: 10));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('gift-wheel-continue')), findsNothing);
    expect(spins, 1);
    expect(messages, 2, reason: 'le message bloqué repart tout seul');
    expect(find.text('Merci, reprenons.'), findsOneWidget);
  });

  testWidgets('deux roues demandées en même temps : une seule s’ouvre', (
    t,
  ) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Text('chat'))));
    final ctx = t.element(find.text('chat'));
    final first = GiftWheelDialog.show(
      ctx,
      guideName: 'Séléna',
      onSpin: () async => null,
    );
    final second = await GiftWheelDialog.show(
      ctx,
      guideName: 'Séléna',
      onSpin: () async => null,
    );
    expect(second, isNull);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('gift-wheel-spin')), findsOneWidget);
    await t.tap(find.byKey(const Key('gift-wheel-spin')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('gift-wheel-continue')));
    await t.pumpAndSettle();
    expect(await first, isNull);
    expect(find.byKey(const Key('gift-wheel-continue')), findsNothing);
  });

  testWidgets('bouton d’envoi dans la zone du champ (pas de 1er appui perdu)', (
    t,
  ) async {
    final e = await _env(_noRoute);
    await _pumpChat(t, e);
    await t.pumpAndSettle();
    expect(
      find.ancestor(
        of: find.byKey(const Key('chat-send-button')),
        matching: find.byType(TextFieldTapRegion),
      ),
      findsOneWidget,
    );
  });

  group('403 minor_declared', () {
    tearDown(() => MinorDeclaredNotice.onNotice = null);

    test('message du serveur remonté (ou texte de repli)', () async {
      final got = <String>[];
      MinorDeclaredNotice.onNotice = got.add;
      final client = ApiClient(
        baseUrl: 'http://test.local',
        httpClient: MockClient(
          (_) async => _json({
            'error': 'minor_declared',
            'message': 'Réservé aux majeurs.',
          }, 403),
        ),
      );
      await expectLater(
        client.postJson('/api/app/explorer/preview', const {}, bearer: 't'),
        throwsA(isA<ApiForbiddenException>()),
      );
      expect(got, ['Réservé aux majeurs.']);
      MinorDeclaredNotice.report(null);
      expect(got.last, MinorDeclaredNotice.fallbackMessage);
    });

    testWidgets('chat : ni écran d’âge ni « serveur » ni offre', (t) async {
      final got = <String>[];
      MinorDeclaredNotice.onNotice = got.add;
      final e = await _env((req) async {
        if (req.url.path == '/api/consultation/message') {
          return _json({
            'error': 'minor_declared',
            'message': 'Réservé aux majeurs.',
          }, 403);
        }
        return _noRoute(req);
      });
      await _pumpChat(t, e);
      await _sendFirstMessage(t);
      await t.pumpAndSettle();
      expect(got, ['Réservé aux majeurs.']);
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.textContaining('serveur'), findsNothing);
      expect(find.byKey(const Key('gift-wheel-spin')), findsNothing);
      expect(find.byKey(const Key('no-credit-premium')), findsNothing);
    });
  });
}
