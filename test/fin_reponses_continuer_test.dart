// Fin des réponses (12/11/2026, Nathanyel) : la question écrite après la fin
// est gardée, « Continuer avec … » ouvre les formules par-dessus la
// conversation, et la question part toute seule après l'achat.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/billing_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/iap_gateway.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/purchase.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/chat_screen.dart';
import 'package:auryel/web/pending_question_store.dart';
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

Map<String, dynamic> _credited() => {
  'time': {
    'first_free_remaining_seconds': 0,
    'premium_remaining_seconds': 0,
    'purchased_remaining_seconds': 0,
    'total_remaining_seconds': 0,
    'window_active': false,
    'window_expires_at': null,
    'replies': {'purchased_remaining': 15, 'per_consultation': 15},
  },
  'quota': {'is_premium': false},
};

Future<void> _ecrire(WidgetTester t, String texte) async {
  await t.enterText(find.byType(TextField), texte);
  await t.pump();
  await t.tap(find.byKey(const Key('chat-send-button')));
  await t.pumpAndSettle();
  if (find.text('Commencer').evaluate().isNotEmpty) {
    await t.tap(find.text('Commencer'));
    await t.pumpAndSettle();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'question gardée sur le téléphone, puis renvoyée à la réouverture',
    (t) async {
      var credite = false;
      final envois = <String>[];
      Future<http.Response> serveur(http.Request req) async {
        final path = req.url.path;
        if (path == '/api/account') {
          return _json({'user_id': 'u-1', 'email': 'camille@exemple.fr'});
        }
        if (path == '/api/consultation/message') {
          envois.add((jsonDecode(req.body) as Map)['message'].toString());
          if (!credite) return _json(_exhausted(), 402);
          return _json({
            'reply': 'Je reprends ta question.',
            'quota': {'is_premium': false},
            ..._credited(),
          });
        }
        if (path == '/api/consultation/state') {
          return _json(credite ? _credited() : _exhausted());
        }
        return _json({}, 404);
      }

      final e = await _env(serveur);
      await e.auth.restore();
      expect(e.auth.account?.userId, 'u-1');
      await _pumpChat(t, e);
      await _ecrire(t, 'Et pour lui, il va revenir ?');
      await t.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(PendingQuestionStore.key),
        contains('Et pour lui'),
      );

      // L'appli est fermée, l'achat est confirmé, on rouvre la discussion.
      credite = true;
      await t.pumpWidget(const SizedBox());
      final e2 = await _env(serveur);
      await e2.auth.restore();
      await _pumpChat(t, e2);
      await t.pump(const Duration(seconds: 10));
      await t.pumpAndSettle();
      expect(envois.last, 'Et pour lui, il va revenir ?');
      expect(find.text('Je reprends ta question.'), findsOneWidget);
      expect(prefs.getString(PendingQuestionStore.key), isNull);
    },
  );

  testWidgets('question gardée, formules par-dessus, envoi après achat', (
    t,
  ) async {
    var credite = false;
    final envois = <String>[];
    final e = await _env((req) async {
      final path = req.url.path;
      if (path == '/api/consultation/message') {
        envois.add((jsonDecode(req.body) as Map)['message'].toString());
        if (!credite) return _json(_exhausted(), 402);
        return _json({
          'reply': 'Ce qu’il a dit compte plus que son silence.',
          'quota': {'is_premium': false},
          ..._credited(),
        });
      }
      if (path == '/api/consultation/state') {
        return _json(credite ? _credited() : _exhausted());
      }
      return _json({}, 404);
    });
    await _pumpChat(t, e);
    await _ecrire(t, 'Et pour lui, il va revenir ?');

    // La question reste affichée, la carte dit qu'elle est gardée.
    expect(find.text('Et pour lui, il va revenir ?'), findsOneWidget);
    expect(
      find.text(
        'Ton message est gardé : Séléna y répondra dès que tu continues.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('utilisées'), findsNothing);

    // « Continuer avec Séléna » : les formules par-dessus la conversation.
    await t.tap(find.byKey(const Key('no-credit-premium')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('continue-sheet')), findsOneWidget);
    expect(find.byType(PremiumScreen), findsNothing);
    expect(
      find.text(
        'Ta question est gardée. Séléna y répond dès que tu as choisi.',
      ),
      findsOneWidget,
    );
    expect(find.text('1 consultation'), findsOneWidget);
    expect(
      find.text('20 réponses de Séléna et 1 tirage offert. Sans abonnement.'),
      findsOneWidget,
    );
    await t.scrollUntilVisible(
      find.textContaining('Chaque tirage écrit par ton guide'),
      100,
      scrollable: find.descendant(
        of: find.byKey(const Key('continue-sheet')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.textContaining('5 consultations chaque mois'), findsOneWidget);

    // Achat confirmé côté serveur, la feuille se ferme : la question part
    // toute seule, sans être réécrite.
    credite = true;
    Navigator.of(t.element(find.byKey(const Key('continue-sheet')))).pop();
    await t.pump(const Duration(seconds: 10));
    await t.pumpAndSettle();
    expect(envois, [
      'Et pour lui, il va revenir ?',
      'Et pour lui, il va revenir ?',
    ]);
    expect(
      find.text('Ce qu’il a dit compte plus que son silence.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('no-credit-message')), findsNothing);
  });

  testWidgets('sans achat : la question reste gardée, rien ne part', (t) async {
    final envois = <String>[];
    final e = await _env((req) async {
      final path = req.url.path;
      if (path == '/api/consultation/message') {
        envois.add('x');
        return _json(_exhausted(), 402);
      }
      if (path == '/api/consultation/state') return _json(_exhausted());
      return _json({}, 404);
    });
    await _pumpChat(t, e);
    await _ecrire(t, 'Et pour lui ?');
    await t.tap(find.byKey(const Key('no-credit-premium')));
    await t.pumpAndSettle();
    Navigator.of(t.element(find.byKey(const Key('continue-sheet')))).pop();
    await t.pumpAndSettle();
    expect(envois.length, 1);
    expect(find.text('Et pour lui ?'), findsOneWidget);
    expect(find.byKey(const Key('no-credit-message')), findsOneWidget);
  });

  testWidgets('« Toutes les formules » ouvre la page Tarifs', (t) async {
    final e = await _env((req) async {
      if (req.url.path == '/api/consultation/message') {
        return _json(_exhausted(), 402);
      }
      if (req.url.path == '/api/consultation/state') {
        return _json(_exhausted());
      }
      return _json({}, 404);
    });
    await _pumpChat(t, e);
    await _ecrire(t, 'Et pour lui ?');
    await t.tap(find.byKey(const Key('no-credit-premium')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.byKey(const Key('continue-sheet-toutes-formules')),
      100,
      scrollable: find.descendant(
        of: find.byKey(const Key('continue-sheet')),
        matching: find.byType(Scrollable),
      ),
    );
    t
        .widget<TextButton>(
          find.byKey(const Key('continue-sheet-toutes-formules')),
        )
        .onPressed!();
    await t.pumpAndSettle();
    expect(find.byType(PremiumScreen), findsOneWidget);
  });

  testWidgets('détresse : ni feuille de formules ni envoi automatique', (
    t,
  ) async {
    final e = await _env((req) async {
      if (req.url.path == '/api/consultation/message') {
        return _json(_exhausted(distress: true), 402);
      }
      if (req.url.path == '/api/consultation/state') {
        return _json({..._exhausted(distress: true)});
      }
      return _json({}, 404);
    });
    await _pumpChat(t, e);
    await _ecrire(t, 'je veux disparaître');
    expect(find.byKey(const Key('no-credit-help-3114')), findsOneWidget);
    expect(find.textContaining('Ton message est gardé'), findsNothing);
  });
}
