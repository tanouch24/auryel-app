import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'package:auryel/config/ads_config.dart';
import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/billing_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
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
  // Tests historiques : publicités actives (comportement avant 11/10).
  setUp(() => debugSetAdsEnabled(true));
  tearDown(() => debugSetAdsEnabled(null));
  group('Délai réseau par requête', () {
    test('15 s par défaut, 60 s pour les réponses de l’IA', () {
      expect(ApiClient().timeout, const Duration(seconds: 15));
      expect(ApiClient.aiTimeout, const Duration(seconds: 60));
    });

    ApiClient slowClient() => ApiClient(
      // Délai court par défaut pour simuler « réponse plus lente que 15 s ».
      timeout: const Duration(milliseconds: 40),
      httpClient: MockClient((req) async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        if (req.url.path == '/api/consultation/message') {
          return _json({
            'reply': 'Je suis là.',
            'quota': {'is_premium': true},
          });
        }
        return _json({
          'reading_id': 'r1',
          'experience_type': 'palm',
          'status': 'completed',
        });
      }),
      baseUrl: 'http://test.local',
    );

    test('requête ordinaire lente -> délai court dépassé', () async {
      await expectLater(
        slowClient().getJson('/api/app/sky/today', bearer: 'tok'),
        throwsA(isA<ApiNetworkException>()),
      );
    });

    test('envoi au guide lent -> attend la réponse (délai long)', () async {
      final res = await ConsultationApi(slowClient())
          .sendMessage(bearer: 'tok', message: 'coucou');
      expect(res.reply, 'Je suis là.');
    });

    test('analyse photo Explorer lente -> attend la réponse', () async {
      final api = StructuredExplorerApi(slowClient());
      await api.createPhotoReading(
        bearer: 'tok',
        experienceType: 'palm',
        jpegBytes: Uint8List.fromList([1, 2, 3]),
        idempotencyKey: 'k',
      );
      await api.createDream(bearer: 'tok', dream: 'rêve', idempotencyKey: 'k2');
    });
  });

  testWidgets('réponse lente -> « Séléna réfléchit encore… » après 8 s', (
    t,
  ) async {
    final reply = Completer<http.Response>();
    final e = await _env((req) {
      if (req.url.path == '/api/consultation/message') return reply.future;
      return _noRoute(req);
    });
    await _pumpChat(t, e);
    await _sendFirstMessage(t);
    await t.pump();

    expect(find.byKey(const Key('chat-typing-indicator')), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    expect(find.byKey(const Key('chat-typing-slow-hint')), findsNothing);
    await t.pump(const Duration(seconds: 4));
    expect(find.text('Séléna réfléchit encore…'), findsOneWidget);

    reply.complete(
      _json({
        'reply': 'Je suis là.',
        'quota': {'is_premium': true},
      }),
    );
    await t.pump();
    await t.pump(const Duration(seconds: 10));
    expect(find.byKey(const Key('chat-typing-slow-hint')), findsNothing);
    expect(find.text('Je suis là.'), findsOneWidget);
  });

  group('QuotaDto.distress', () {
    test('absent -> false ; true -> true ; conservé en cache', () {
      expect(QuotaDto.fromJson(const {}).distress, isFalse);
      expect(QuotaDto.fromJson(const {'distress': 'oui'}).distress, isFalse);
      final q = QuotaDto.fromJson(const {'distress': true});
      expect(q.distress, isTrue);
      expect(QuotaDto.fromJson(q.toJson()).distress, isTrue);
    });
  });

  group('Fin de temps du chat', () {
    testWidgets('détresse -> aucune offre, ligne 3114, Premium neutre', (
      t,
    ) async {
      final e = await _env(
        (req) async => _json(_exhausted(distress: true), 402),
        products: [_monthly()],
      );
      await _pumpChat(t, e);
      await _sendFirstMessage(t);
      await t.pumpAndSettle();

      expect(find.byKey(const Key('no-credit-premium')), findsOneWidget);
      expect(find.byKey(const Key('no-credit-offer')), findsNothing);
      expect(
        find.textContaining('Offre exceptionnelle', findRichText: true),
        findsNothing,
      );
      expect(find.textContaining('29,99', findRichText: true), findsNothing);
      expect(find.byKey(const Key('no-credit-help-3114')), findsOneWidget);
      expect(find.textContaining('3114'), findsOneWidget);
      // Pas de publicité proposée en détresse.
      expect(find.text('Regarder une publicité'), findsNothing);
      expect(find.textContaining('Une courte publicité'), findsNothing);
      // L'info est propagée au quota partagé (accueil, écran Premium).
      expect(e.consultation.distress, isTrue);
    });

    testWidgets('sans détresse + prix en euros -> prix réel, sans barré', (
      t,
    ) async {
      final e = await _env(
        (req) async => _json(_exhausted(distress: false), 402),
        products: [_monthly()],
      );
      await _pumpChat(t, e);
      await _sendFirstMessage(t);
      await t.pumpAndSettle();

      expect(find.byKey(const Key('no-credit-offer')), findsNothing);
      // 11/11/2026 (étape 5) : plus aucun prix dans le chat, un seul bouton.
      expect(find.byKey(const Key('no-credit-premium')), findsOneWidget);
      expect(find.textContaining('29,99', findRichText: true), findsNothing);
      expect(
        find.textContaining('Offre exceptionnelle', findRichText: true),
        findsNothing,
      );
      expect(find.byKey(const Key('no-credit-help-3114')), findsNothing);
      expect(find.text('Regarder une publicité'), findsOneWidget);
      expect(e.consultation.distress, isFalse);
    });

    testWidgets('prix Store hors euros -> pas de prix barré', (t) async {
      final e = await _env(
        (req) async => _json(_exhausted(), 402),
        products: [_monthly(price: r'$4.99', currency: 'USD')],
      );
      await _pumpChat(t, e);
      await _sendFirstMessage(t);
      await t.pumpAndSettle();

      expect(find.byKey(const Key('no-credit-offer')), findsNothing);
      expect(find.textContaining('29,99', findRichText: true), findsNothing);
      expect(find.textContaining(r'$4.99', findRichText: true), findsNothing);
    });
  });

  group('Écran Premium', () {
    // 10/11/2026 (étape 3, légal) : plus jamais de badge ni de prix barré.
    testWidgets('prix Store en euros -> prix réel seul, sans badge ni barré', (
      t,
    ) async {
      final e = await _env(_noRoute, products: [_monthly()]);
      await _pumpPremium(t, e);
      await t.pump();
      expect(find.byKey(const Key('premium-offer-badge')), findsNothing);
      expect(find.byKey(const Key('premium-strike-price')), findsNothing);
      expect(find.text('29,99 €'), findsNothing);
      expect(find.text('OFFRE EXCEPTIONNELLE'), findsNothing);
      // 11/11/2026 : plus de comparaison « voyant 40 € » (prix à la
      // consultation, décision commune du 10/11).
      expect(find.byKey(const Key('premium-price-compare')), findsNothing);
    });

    testWidgets('détresse -> ni badge, ni prix barré, ni comparaison', (
      t,
    ) async {
      final e = await _env(_noRoute, products: [_monthly()]);
      e.consultation.applyExhausted(
        quota: QuotaDto.fromJson(const {'is_premium': false, 'distress': true}),
      );
      await _pumpPremium(t, e);
      await t.pump();
      expect(find.byKey(const Key('premium-plan')), findsOneWidget);
      expect(find.byKey(const Key('premium-offer-badge')), findsNothing);
      expect(find.byKey(const Key('premium-strike-price')), findsNothing);
      expect(find.byKey(const Key('premium-price-compare')), findsNothing);
      expect(find.textContaining('4,99 €', findRichText: true), findsWidgets);
    });

    testWidgets('prix hors euros -> pas de prix barré', (t) async {
      final e = await _env(
        _noRoute,
        products: [_monthly(price: r'$4.99', currency: 'USD')],
      );
      await _pumpPremium(t, e);
      await t.pump();
      expect(find.byKey(const Key('premium-strike-price')), findsNothing);
      expect(find.byKey(const Key('premium-offer-badge')), findsNothing);
    });

    testWidgets('prix Store non chargé -> pas de prix barré', (t) async {
      final e = await _env(_noRoute);
      await _pumpPremium(t, e);
      await t.pump();
      expect(find.byKey(const Key('premium-strike-price')), findsNothing);
      // Audit C44 : aucun montant inventé quand le magasin ne répond pas.
      expect(find.textContaining('6,99 €', findRichText: true), findsNothing);
      expect(
        find.textContaining('Prix indiqué au paiement', findRichText: true),
        findsWidgets,
      );
    });

    testWidgets(
      'mentions légales : sans annuel dans le Store, pas de mention',
      (t) async {
        final e = await _env(_noRoute, products: [_monthly()]);
        await _pumpPremium(t, e);
        await t.pump();
        expect(find.textContaining('Abonnement mensuel'), findsOneWidget);
        expect(find.byKey(const Key('premium-legal-yearly')), findsNothing);
        expect(find.textContaining('temps acheté'), findsNothing);
        final packs = t.widget<Text>(
          find.byKey(const Key('premium-legal-packs')),
        );
        expect(packs.data, contains('1 tirage offert'));
        expect(packs.data, contains('tirage à l’unité'));
      },
    );

    testWidgets('mentions légales : mensuel, annuel et packs', (t) async {
      final e = await _env(
        _noRoute,
        products: [
          _monthly(),
          ProductDetails(
            id: kPremiumYearlyProductId,
            title: 'Auryel Premium annuel',
            description: 'desc',
            price: '49,99 €',
            rawPrice: 49.99,
            currencyCode: 'EUR',
            currencySymbol: '€',
          ),
        ],
      );
      await _pumpPremium(t, e);
      await t.pump();
      expect(find.textContaining('Abonnement mensuel'), findsOneWidget);
      final yearly = t.widget<Text>(
        find.byKey(const Key('premium-legal-yearly')),
      );
      expect(
        yearly.data,
        contains('se renouvelle automatiquement chaque année'),
      );
      expect(yearly.data, contains('Google Play'));
      expect(yearly.data, contains('100 réponses chaque mois'));
      final packs = t.widget<Text>(
        find.byKey(const Key('premium-legal-packs')),
      );
      expect(packs.data, contains('achat unique'));
      expect(packs.data, contains('sans abonnement ni renouvellement'));
    });
  });
}
