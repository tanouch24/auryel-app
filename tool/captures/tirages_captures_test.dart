// Captures de l'onglet Tirages (18/11/2026) : onglet hors abonnement,
// fenêtre d'achat d'un tirage, Oui / Non avec conseil, tableau des formules.
// Lancer :
//   flutter test --update-goldens tool/captures/tirages_captures_test.dart
// Images écrites dans docs/design/tirages/ (Android 360 × 800).
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/avis_compte_api.dart';
import 'package:auryel/api/billing_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/api/structured_explorer_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/iap_gateway.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/data/daily_thought.dart';
import 'package:auryel/screens/explorer_screen.dart';
import 'package:auryel/screens/mon_jour_screen.dart';
import 'package:auryel/screens/premium_screen.dart';
import 'package:auryel/screens/yes_no_screen.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/state/purchase_controller.dart';
import 'package:auryel/theme/auryel_theme.dart';
import 'package:auryel/widgets/premium_decor.dart';
import 'package:auryel/widgets/tableau_tarifs.dart';

Future<void> _loadFonts() async {
  Future<void> fam(String name, List<String> files) async {
    final l = FontLoader(name);
    for (final f in files) {
      l.addFont(rootBundle.load(f));
    }
    await l.load();
  }

  await fam('Inter', [
    'fonts/Inter/Inter-Regular.ttf',
    'fonts/Inter/Inter-Medium.ttf',
    'fonts/Inter/Inter-SemiBold.ttf',
    'fonts/Inter/Inter-Bold.ttf',
  ]);
  const ph = 'packages/phosphor_icons/lib/fonts/';
  await fam('packages/phosphor_icons/PhosphorRegular', ['${ph}Phosphor.ttf']);
  await fam('packages/phosphor_icons/PhosphorFill', ['${ph}Phosphor-Fill.ttf']);
  await fam('packages/phosphor_icons/PhosphorLight', [
    '${ph}Phosphor-Light.ttf',
  ]);
  await fam('packages/phosphor_icons/PhosphorBold', ['${ph}Phosphor-Bold.ttf']);
  await fam('CormorantGaramond', [
    'fonts/CormorantGaramond/CormorantGaramond-Variable.ttf',
    'fonts/CormorantGaramond/CormorantGaramond-Italic-Variable.ttf',
  ]);
}

class _Gateway implements IapGateway {
  final _ctrl = StreamController<List<PurchaseDetails>>.broadcast();
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(
        productDetails: [
          ProductDetails(
            id: 'auryel_tirage',
            title: '1 tirage',
            description: '',
            price: '0,99 €',
            rawPrice: 0.99,
            currencyCode: 'EUR',
          ),
        ],
        notFoundIDs: const [],
      );
  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _ctrl.stream;
  @override
  Future<bool> buyNonConsumable(ProductDetails p) async => true;
  @override
  Future<bool> buyConsumable(ProductDetails p) async => true;
  @override
  Future<void> completePurchase(PurchaseDetails p) async {}
  @override
  Future<void> restorePurchases() async {}
  @override
  Future<void> consumePurchase(PurchaseDetails p) async {}
  @override
  Future<List<PurchaseDetails>> queryUnconsumedPurchases() async => const [];
}

http.Response _json(Object b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json'},
);

({
  AuthController auth,
  ConsultationController consultation,
  PurchaseController achats,
})
_rig() {
  final client = ApiClient(
    baseUrl: 'http://test.local',
    httpClient: MockClient((req) async {
      if (req.url.path == '/api/app/avis-de-recherche/statut') {
        return _json({
          'actif': true,
          'gratuit': true,
          'is_premium': false,
          'fait_aujourdhui': false,
          'tirage_credits': 0,
          'peut_creer': true,
        });
      }
      if (req.url.path == '/api/app/explorer/generation-status') {
        return _json({
          'experience_type': req.url.queryParameters['experience_type'],
          'is_premium': false,
          'can_generate': false,
          'daily_quota_exhausted': false,
          'premium_required': true,
          'purchase_required': true,
          'tirage_credits': 0,
        });
      }
      return _json({}, 404);
    }),
  );
  final consultationApi = ConsultationApi(client);
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore('tk'),
    ),
    profileApi: ProfileApi(client),
    consultationApi: consultationApi,
    tirageApi: TirageApi(client),
    rewardsApi: RewardsApi(client),
    structuredExplorerApi: StructuredExplorerApi(client),
    avisCompteApi: AvisCompteApi(client: client),
  );
  final consultation = ConsultationController(api: consultationApi, auth: auth);
  final achats = PurchaseController(
    billing: BillingApi(client),
    gateway: _Gateway(),
    auth: auth,
    consultation: consultation,
    platformOverride: TargetPlatform.android,
  );
  return (auth: auth, consultation: consultation, achats: achats);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _precache(WidgetTester t) async {
  final ctx = t.element(find.byType(MaterialApp).first);
  final providers = <ImageProvider>{
    for (final w in t.widgetList<Image>(find.byType(Image))) w.image,
  };
  await t.runAsync(() async {
    for (final p in providers) {
      await precacheImage(p, ctx);
    }
  });
  await t.pump(const Duration(milliseconds: 50));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> monter(WidgetTester t, Widget home) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final r = _rig();
    await t.runAsync(r.achats.loadProducts);
    await t.pumpWidget(
      AuthScope(
        controller: r.auth,
        child: ConsultationScope(
          controller: r.consultation,
          child: PurchaseScope(
            controller: r.achats,
            child: RepaintBoundary(
              key: const Key('capture-root'),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: ThemeData(
                  scaffoldBackgroundColor: AuryelColors.backgroundDeep,
                ),
                home: home,
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);
    await _precache(t);
    await _settle(t);
  }

  Future<void> photo(WidgetTester t, String nom) => expectLater(
    find.byKey(const Key('capture-root')),
    matchesGoldenFile('../../docs/design/tirages/$nom.png'),
  );

  testWidgets('capture onglet Tirages (gratuit)', (t) async {
    await monter(t, const Scaffold(body: ExplorerScreen()));
    await photo(t, 'tirages_gratuit');
  });

  testWidgets('capture fenêtre d’achat d’un tirage', (t) async {
    await monter(t, const Scaffold(body: ExplorerScreen()));
    await t.tap(find.byKey(const Key('explorer-tarot')));
    await _settle(t);
    await t.pump(const Duration(seconds: 1));
    await photo(t, 'tirages_achat');
  });

  testWidgets('capture Oui / Non avec conseil', (t) async {
    await monter(t, YesNoScreen(random: math.Random(4)));
    await t.tap(find.byKey(const Key('yesno-deck')));
    await _settle(t);
    await _precache(t);
    await t.pump(const Duration(seconds: 1));
    await photo(t, 'oui_non_resultat');
    await t.scrollUntilVisible(
      find.byKey(const Key('yesno-talk')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pump(const Duration(milliseconds: 300));
    await photo(t, 'oui_non_resultat_bas');
  });

  testWidgets('capture Mon jour', (t) async {
    await monter(
      t,
      Scaffold(
        body: MonJourScreen(
          skyLoader: () async => const SkyToday(
            sign: 'Lion',
            horoscope:
                'Une journée pour oser dire ce que tu ressens : une '
                'parole sincère ouvre une porte que tu croyais fermée.',
            moonFraction: 0.32,
          ),
          thoughtLoader: () async => DailyThought(
            id: 1,
            publishDate: DateTime(2026, 11, 18),
            phrase: 'Ce qui doit venir à toi trouvera son chemin.',
            interpretation:
                'Laisse un peu de place à l’inattendu aujourd’hui, '
                'sans chercher à tout contrôler.',
            imageAsset: 'assets/pensees/1.webp',
          ),
        ),
      ),
    );
    await photo(t, 'mon_jour');
  });

  testWidgets('capture tableau des formules', (t) async {
    await t.runAsync(_loadFonts);
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final r = _rig();
    await t.pumpWidget(
      RepaintBoundary(
        key: const Key('capture-root'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: AuryelColors.backgroundDeep,
            body: Stack(
              children: [
                const Positioned.fill(child: NightSkyBackground()),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: TableauTarifs(controller: r.achats),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await _settle(t);
    await photo(t, 'tarifs_tableau');
  });

  testWidgets('capture mentions légales de Tarifs', (t) async {
    await monter(t, const Scaffold(body: PremiumScreen(embedded: true)));
    await t.ensureVisible(find.byKey(const Key('premium-legal-footer')));
    await _settle(t);
    await photo(t, 'tarifs_mentions');
  });
}
