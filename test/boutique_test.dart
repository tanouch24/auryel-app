import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/config/roue_config.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/shop_cart_store.dart';
import 'package:auryel/data/shop_checkout_service.dart';
import 'package:auryel/data/shop_product.dart';
import 'package:auryel/screens/bibliotheque_screen.dart';
import 'package:auryel/screens/rewards_wallet_screen.dart';
import 'package:auryel/screens/dashboard_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/widgets/main_nav_shell.dart';

// ===========================================================================
// BOUTIQUE V1 — onglet Boutique (remplace « Bibliothèque » dans la bottom nav).
// ===========================================================================

AuryelState _state() => AuryelState(
  repository: LocalOnboardingRepository(),
  initial: OnboardingRecord(
    userId: 'u-1',
    selectedAdvisor: 'Séléna',
    firstName: 'Nina',
    birthDate: DateTime(1990, 1, 1),
    portraitData: 'x',
    portraitFeedback: 'y',
    onboardingCompleted: true,
  ),
);

late ShopCartStore _cart;

Widget _nav() => AuryelStateScope(
  state: _state(),
  child: ShopCartScope(
    store: _cart,
    child: const MaterialApp(home: MainNavShell()),
  ),
);

// AUDIT ACCUEIL/PARCOURS — Accueil affiche désormais une mission « Consultation »
// (même libellé que le parcours bien-être serveur) : le texte seul ne
// distingue plus l'onglet de bottom nav de cette ligne de mission (les deux
// écrans restent montés simultanément, IndexedStack). On restreint donc la
// recherche à la barre d'onglets elle-même.
Finder _tab(String label) => find.descendant(
  of: find.byKey(const Key('auryel-bottom-tab-bar')),
  matching: find.widgetWithText(InkWell, label),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ShopCartStore.debugResetInstance();
    _cart = ShopCartStore(autoLoad: false);
  });
  testWidgets('A/B/C/D — Lot 2 bottom nav = 5 destinations produit', (t) async {
    await t.pumpWidget(_nav());
    await t.pumpAndSettle();

    expect(_tab('Accueil'), findsOneWidget);
    expect(_tab('Expériences'), findsOneWidget);
    expect(_tab('Consultation'), findsOneWidget);
    expect(_tab('Tarifs'), findsOneWidget);
    // 18/11/2026 : Mon jour au centre ; le Profil s'ouvre par « Mon compte ».
    expect(_tab('Mon jour'), findsOneWidget);
    expect(_tab('Profil'), findsNothing);
    expect(_tab('Bien-être'), findsNothing);
    expect(_tab('Boutique'), findsNothing);

    expect(_tab('Méditation'), findsNothing);
    expect(_tab('Bibliothèque'), findsNothing);
    expect(_tab('Mon espace'), findsNothing);
  });

  testWidgets('E — V1 : aucune Boutique dans la coquille', (t) async {
    await t.pumpWidget(_nav());
    await t.pumpAndSettle();

    expect(_tab('Boutique'), findsNothing);
  });

  test(
    'M — seam checkout : indisponible, lève ShopCheckoutUnavailable',
    () async {
      expect(ShopCheckoutService.checkoutAvailable, isFalse);
      await expectLater(
        const ShopCheckoutService().startCheckout(kShopProducts.first),
        throwsA(isA<ShopCheckoutUnavailable>()),
      );
      await expectLater(
        const ShopCheckoutService().startCartCheckout(const [
          CartItem(productId: 'amethyste', quantity: 2),
        ]),
        throwsA(isA<ShopCheckoutUnavailable>()),
      );
    },
  );

  testWidgets('N — Dashboard « Voir mes missions » ouvre le wallet Étoiles', (
    t,
  ) async {
    await t.pumpWidget(
      AuryelStateScope(
        state: _state(),
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await t.pump();

    // 11/11/2026 : la ligne n'existe que si les roues sont réactivées.
    debugSetRoueEtApercu(true);
    addTearDown(() => debugSetRoueEtApercu(null));
    await t.pumpWidget(
      AuryelStateScope(
        state: _state(),
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await t.pump();
    await t.ensureVisible(find.text('Ma consultation gratuite'));
    await t.tap(find.text('Ma consultation gratuite'));
    await t.pumpAndSettle();

    expect(find.byType(RewardsWalletScreen), findsOneWidget);
  });

  testWidgets('O — BibliothequeScreen.showBackButton inchangé', (t) async {
    await t.pumpWidget(const MaterialApp(home: BibliothequeScreen()));
    await t.pump();
    expect(find.byTooltip('Retour'), findsNothing);

    await t.pumpWidget(
      const MaterialApp(home: BibliothequeScreen(showBackButton: true)),
    );
    await t.pump();
    expect(find.byTooltip('Retour'), findsOneWidget);
  });
}
