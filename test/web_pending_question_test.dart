import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:auryel/config/roue_config.dart';
import 'package:auryel/web/pending_question_store.dart';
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

// Retour de paiement web : question en suspens reprise ; bouton « Lire la
// réponse » (tests de bout en bout du 19/10/2026).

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
  // Roue et réponse floutée coupées depuis le 11/11/2026 : ces tests
  // vérifient l'ancien comportement, gardé derrière l'interrupteur.
  setUp(() => debugSetRoueEtApercu(true));
  tearDown(() => debugSetRoueEtApercu(null));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('PendingQuestionStore', () {
    final at = DateTime(2026, 10, 19, 12);
    PendingQuestion q({String user = 'u'}) => PendingQuestion(
      userId: user,
      consultationId: 'c1',
      guideKey: 'selena',
      message: 'Va-t-il revenir ?',
      teaserId: 'tz1',
      idempotencyKey: 'k1',
      savedAt: at,
    );

    test('reprise une seule fois, champs intacts', () async {
      const store = PendingQuestionStore();
      await store.save(q());
      final got = await store.take(
        userId: 'u',
        now: at.add(const Duration(hours: 2)),
      );
      expect(got!.message, 'Va-t-il revenir ?');
      expect(got.teaserId, 'tz1');
      expect(got.idempotencyKey, 'k1');
      expect(got.consultationId, 'c1');
      expect(await store.take(userId: 'u', now: at), isNull);
    });

    test('plus de 24 h ou autre compte : rien, et effacée', () async {
      const store = PendingQuestionStore();
      await store.save(q());
      expect(
        await store.take(userId: 'u', now: at.add(const Duration(hours: 25))),
        isNull,
      );
      await store.save(q(user: 'autre'));
      expect(await store.take(userId: 'u', now: at), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(PendingQuestionStore.key), isFalse);
    });
  });

  testWidgets('« Lire la réponse » ouvre Premium', (t) async {
    final e = await _env((req) async {
      if (req.url.path == '/api/consultation/message') {
        return _json(_exhausted(), 402);
      }
      if (req.url.path == '/api/consultation/teaser') {
        return _json({
          'eligible': true,
          'teaser_id': 'tz1',
          'first_sentence': 'Je le sens revenir.',
        });
      }
      return _noRoute(req);
    }, products: [_monthly()]);
    await _pumpChat(t, e);
    await _sendFirstMessage(t);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('chat-locked-reply')), findsOneWidget);
    await t.tap(find.byKey(const Key('locked-reply-unlock')));
    await t.pumpAndSettle();
    expect(find.byType(PremiumScreen), findsOneWidget);
  });

  testWidgets('retour de paiement : la question repart telle quelle', (
    t,
  ) async {
    final sent = <Map<String, dynamic>>[];
    final e = await _env((req) async {
      if (req.url.path == '/api/consultation/message') {
        sent.add(jsonDecode(req.body) as Map<String, dynamic>);
        return _json({
          'reply': 'Voici ce que je vois.',
          'quota': {'is_premium': true},
        });
      }
      return _noRoute(req);
    });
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
    await t.pumpWidget(
      AuthScope(
        controller: e.auth,
        child: AuryelStateScope(
          state: state,
          child: ConsultationScope(
            controller: e.consultation,
            child: PurchaseScope(
              controller: e.purchase,
              child: MaterialApp(
                home: ChatScreen(
                  advisor: advisorByNameOrNull('Séléna')!,
                  resumeQuestion: PendingQuestion(
                    userId: 'u',
                    guideKey: 'selena',
                    message: 'Va-t-il revenir ?',
                    teaserId: 'tz1',
                    idempotencyKey: 'k1',
                    savedAt: DateTime.now(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 10));
    await t.pumpAndSettle();
    expect(find.text('Commencer'), findsNothing, reason: 'pas de confirmation');
    expect(sent, hasLength(1));
    expect(sent.single['message'], 'Va-t-il revenir ?');
    expect(sent.single['teaser_id'], 'tz1');
    expect(sent.single['idempotency_key'], 'k1');
    expect(find.text('Voici ce que je vois.'), findsOneWidget);
  });

  for (final withTirage in [true, false]) {
    testWidgets('chat : tirage du guide ${withTirage ? 'affiché' : 'absent'}', (
      t,
    ) async {
      final e = await _env((req) async {
        if (req.url.path == '/api/consultation/message') {
          return _json({
            'reply': 'Je tire trois cartes pour toi.',
            'quota': {'is_premium': true},
            if (withTirage)
              'tirage': {
                'spread': 'trois_cartes',
                'cards': [
                  {
                    'key': 'l_amoureux',
                    'name': 'L’Amoureux',
                    'position': 'Toi',
                  },
                  {
                    'key': 'le_chariot',
                    'name': 'Le Chariot',
                    'position': 'Lui',
                  },
                  {'key': 'le_soleil', 'name': 'Le Soleil', 'position': 'Lien'},
                ],
              },
          });
        }
        return _noRoute(req);
      });
      await _pumpChat(t, e);
      await _sendFirstMessage(t);
      // Réponse arrivée : avec un tirage, le texte attend les cartes.
      for (
        var i = 0;
        i < 200 &&
            find.byKey(const Key('chat-tirage')).evaluate().isEmpty &&
            find.text('Je tire trois cartes pour toi.').evaluate().isEmpty;
        i++
      ) {
        await t.pump(const Duration(milliseconds: 50));
      }
      if (withTirage) {
        expect(find.byKey(const Key('chat-tirage')), findsOneWidget);
        expect(find.text('Je tire trois cartes pour toi.'), findsNothing);
      }
      await t.pump(const Duration(seconds: 10));
      await t.pumpAndSettle();
      expect(find.text('Je tire trois cartes pour toi.'), findsOneWidget);
      expect(
        find.byKey(const Key('chat-tirage')),
        withTirage ? findsOneWidget : findsNothing,
      );
      if (withTirage) {
        // Cartes AVANT le texte.
        expect(
          t.getRect(find.byKey(const Key('chat-tirage'))).top,
          lessThan(t.getRect(find.text('Je tire trois cartes pour toi.')).top),
        );
      }
    });
  }
}
