import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/consultation_screen.dart';
import 'package:auryel/screens/dashboard_screen.dart';
import 'package:auryel/screens/home_screen.dart';
import 'package:auryel/screens/tirage_screen.dart';
import 'package:auryel/screens/premium_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/widgets/main_nav_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

AuryelState _state() => AuryelState(
  repository: LocalOnboardingRepository(),
  initial: OnboardingRecord(
    userId: 'u-1',
    selectedAdvisor: 'Maïa',
    firstName: 'Nina',
    birthDate: DateTime(1994, 1, 1),
    portraitData: 'texte',
    portraitFeedback: 'ok',
    onboardingCompleted: true,
  ),
);

AuthController _auth() {
  final client = ApiClient(
    httpClient: MockClient((req) async {
      if (req.url.path == '/api/tirages') {
        return http.Response(
          jsonEncode({'tirages': <dynamic>[], 'next_cursor': null}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    }),
    baseUrl: 'http://test.local',
  );
  return AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore('tok'),
    ),
    profileApi: ProfileApi(client),
    consultationApi: ConsultationApi(client),
    tirageApi: TirageApi(client),
  );
}

Widget _wrap() => AuthScope(
  controller: _auth(),
  child: AuryelStateScope(
    state: _state(),
    child: const MaterialApp(home: MainNavShell()),
  ),
);

// AUDIT ACCUEIL/PARCOURS — Accueil affiche désormais une mission « Consultation »
// (même libellé que le parcours bien-être serveur) : on restreint la
// recherche à la barre d'onglets elle-même (tous les onglets restent montés
// simultanément, IndexedStack).
Finder _tab(String label) => find.descendant(
  of: find.byKey(const Key('auryel-bottom-tab-bar')),
  matching: find.widgetWithText(InkWell, label),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'nav V3 : 5 onglets Accueil · Bien-être · Consultation · Boutique · Réveil '
    '(Consultation au centre), '
    '« Mon compte » a QUITTÉ la barre du bas',
    (tester) async {
      await tester.pumpWidget(_wrap());
      await tester.pumpAndSettle();

      expect(_tab('Accueil'), findsOneWidget);
      expect(_tab('Expériences'), findsOneWidget);
      expect(_tab('Consultation'), findsOneWidget);
      expect(_tab('Tarifs'), findsOneWidget);
      expect(_tab('Mon jour'), findsOneWidget);
      // 18/11/2026 : le Profil s'ouvre par « Mon compte », plus un onglet.
      expect(_tab('Profil'), findsNothing);
      expect(_tab('Bien-être'), findsNothing);
      expect(_tab('Boutique'), findsNothing);
      // Boutique retirée de la bottom nav V1 ; Mon compte n'y est plus (V2).
      expect(_tab('Méditation'), findsNothing);
      expect(_tab('Bibliothèque'), findsNothing);
      expect(_tab('Mon espace'), findsNothing);
      expect(_tab('Mon compte'), findsNothing);

      // Ordre visuel (18/11/2026) : Mon jour au centre, Tarifs en dernier.
      final tirageX = tester.getCenter(_tab('Expériences')).dx;
      final jourX = tester.getCenter(_tab('Mon jour')).dx;
      final consultX = tester.getCenter(_tab('Consultation')).dx;
      final tarifsX = tester.getCenter(_tab('Tarifs')).dx;
      expect(jourX, greaterThan(tirageX));
      expect(consultX, greaterThan(jourX));
      expect(tarifsX, greaterThan(consultX));
    },
  );

  testWidgets(
    'Accueil -> HomeScreen ; Bien-être -> programme ; Consultation -> feed ; '
    'Boutique -> bientôt disponible ; Réveil -> réglages ; bouton d\'en-tête '
    '« Mon compte » -> Dashboard ; retour Accueil',
    (tester) async {
      await tester.pumpWidget(_wrap());
      await tester.pumpAndSettle();

      // Onglet initial : Accueil.
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byKey(const Key('home-guide-hero')), findsOneWidget);

      // Mon jour (18/11/2026) : l'onglet central.
      await tester.tap(_tab('Mon jour'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('mon-jour-screen')), findsOneWidget);
      expect(find.byKey(const Key('mon-jour-compte')), findsOneWidget);
      // Dashboard utilise une flèche retour custom (PhosphorIcon), pas un
      // BackButton Material -> `pageBack()` ne la reconnaît pas.
      await tester.tap(_tab('Accueil'));
      await tester.pumpAndSettle();

      // Explorer ouvre le hub et réutilise le moteur Tarot existant.
      await tester.tap(_tab('Expériences'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('explorer-screen')), findsOneWidget);
      // Explorer : grille premium, la lecture de la main vient en premier.
      expect(find.byKey(const ValueKey('explorer-palm')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('explorer-tarot')),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('explorer-screen')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await Scrollable.ensureVisible(
        tester.element(find.byKey(const Key('explorer-tarot'))),
        alignment: 0.3,
      );
      await tester.pumpAndSettle();
      // 18/11/2026 : compte gratuit sans tirage -> fenêtre d'achat (0,99 €)
      // avant le tarot écrit par le guide.
      await tester.tap(find.byKey(const Key('explorer-tarot')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('achat-tirage-sheet')), findsOneWidget);
      expect(find.byType(TirageScreen), findsNothing);
      Navigator.of(tester.element(find.byKey(const Key('achat-tirage-sheet'))))
          .pop();
      await tester.pumpAndSettle();

      // Consultation (J6-F2 : LISTE des discussions en cours).
      await tester.tap(_tab('Consultation'));
      await tester.pumpAndSettle();
      expect(find.byType(ConsultationScreen), findsOneWidget);
      expect(find.byKey(const Key('consultation-directory')), findsOneWidget);

      // Le Dashboard n'est plus un onglet (ouvert par « Mon compte »).
      expect(find.byType(DashboardScreen), findsNothing);

      // Tarifs remplace Réveil (14/10/2026) : accès direct aux achats.
      // (écran construit à la 1re ouverture : testé dans premium_screen_test).
      expect(_tab('Tarifs'), findsOneWidget);
      expect(find.byType(PremiumScreen), findsNothing);
      expect(find.text('Réveil'), findsNothing);

      // Retour Accueil.
      await tester.tap(_tab('Accueil'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-guide-hero')), findsOneWidget);
    },
  );
}
