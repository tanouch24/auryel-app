// Roue en réponses (21/11/2026) et envoi dans le chat (bugs web du 20/10/2026).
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
import 'package:auryel/widgets/roue_reponses.dart';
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
  testWidgets('roue en réponses : gain du serveur, relance, un seul tirage', (
    t,
  ) async {
    var spins = 0;
    var messages = 0;
    var credited = false;
    final checks = <Map<String, dynamic>>[];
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
      if (path == '/api/app/rewards/wheel/check') {
        checks.add(jsonDecode(req.body) as Map<String, dynamic>);
        return _json({
          'eligible': true,
          'grant_id': 'g-1',
          'source': 'free_exhausted',
          'segments': [1, 2, 3],
        });
      }
      if (path == '/api/app/rewards/wheel/spin') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(body['grant_id'], 'g-1');
        spins++;
        credited = true;
        return _json({'prize': 2, 'free_replies_remaining': 2});
      }
      if (path.startsWith('/api/app/rewards/gift-wheel') ||
          path.startsWith('/api/app/rewards/question-wheel')) {
        fail('ancienne roue en minutes appelée');
      }
      return _noRoute(req);
    });
    await _pumpChat(t, e);
    await _sendFirstMessage(t);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('roue-lancer')), findsOneWidget);
    expect(find.textContaining('min'), findsNothing);
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pumpAndSettle();
    expect(find.text('+2 réponses'), findsWidgets);
    expect(find.textContaining('t’offre 2 réponses'), findsOneWidget);
    await t.tap(find.byKey(const Key('roue-continuer')));
    await t.pump(const Duration(seconds: 10));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('roue-continuer')), findsNothing);
    expect(checks, hasLength(1));
    expect(spins, 1);
    expect(messages, 2, reason: 'le message bloqué repart tout seul');
    expect(find.text('Merci, reprenons.'), findsOneWidget);
  });

  testWidgets('roue refusée par le serveur (Premium, déjà tournée) : rien', (
    t,
  ) async {
    var spins = 0;
    final e = await _env((req) async {
      final path = req.url.path;
      if (path == '/api/consultation/message') return _json(_exhausted(), 402);
      if (path == '/api/app/rewards/wheel/check') {
        return _json({'eligible': false, 'reason': 'used'});
      }
      if (path == '/api/app/rewards/wheel/spin') spins++;
      return _noRoute(req);
    });
    await _pumpChat(t, e);
    await _sendFirstMessage(t);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('roue-lancer')), findsNothing);
    expect(spins, 0);
  });

  testWidgets('deux roues demandées en même temps : une seule s’ouvre', (
    t,
  ) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Text('chat'))));
    final ctx = t.element(find.text('chat'));
    var spins = 0;
    Future<RoueTour> spin() async {
      spins++;
      return const RoueTour(prize: 1);
    }

    final first = RoueReponsesDialog.show(
      ctx,
      guideName: 'Séléna',
      onSpin: spin,
    );
    final second = await RoueReponsesDialog.show(
      ctx,
      guideName: 'Séléna',
      onSpin: spin,
    );
    expect(second, isNull);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('roue-lancer')), findsOneWidget);
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pumpAndSettle();
    expect(find.textContaining('t’offre 1 réponse.'), findsOneWidget);
    await t.tap(find.byKey(const Key('roue-continuer')));
    await t.pumpAndSettle();
    expect((await first)?.prize, 1);
    expect(spins, 1);
  });

  testWidgets('roue expirée au tour : message doux, aucun gain', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Text('chat'))));
    final ctx = t.element(find.text('chat'));
    final res = RoueReponsesDialog.show(
      ctx,
      guideName: 'Séléna',
      onSpin: () async => throw ApiException(410, code: 'expired'),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pumpAndSettle();
    expect(find.text('Cette roue n’est plus disponible.'), findsOneWidget);
    await t.tap(find.byKey(const Key('roue-continuer')));
    await t.pumpAndSettle();
    expect(await res, isNull);
  });

  testWidgets('iPhone sans compte : après la 1re réponse, compte demandé', (
    t,
  ) async {
    var messages = 0;
    final e = await _env((req) async {
      if (req.url.path == '/api/consultation/message') {
        messages++;
        return _json({
          'error': 'account_required',
          'message':
              'Crée ton compte pour recevoir la suite de ta consultation.',
        }, 403);
      }
      return _noRoute(req);
    });
    await _pumpChat(t, e);
    await _sendFirstMessage(t);
    await t.pumpAndSettle();
    expect(find.text('Crée ton compte pour continuer'), findsOneWidget);
    expect(find.byKey(const Key('creer-compte-connexion')), findsOneWidget);
    expect(find.textContaining('serveur'), findsNothing);
    expect(messages, 1);
  });

  test('cases : uniquement +1, +2 et +3 réponses, jamais de minutes', () {
    expect(RoueReponsesDialog.cases.toSet(), {1, 2, 3});
    expect(RoueReponsesDialog.libelle(1), '+1 réponse');
    expect(RoueReponsesDialog.libelle(3), '+3 réponses');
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
      expect(find.byKey(const Key('roue-lancer')), findsNothing);
      expect(find.byKey(const Key('no-credit-premium')), findsNothing);
    });
  });
}
