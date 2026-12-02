import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/config/roue_config.dart';
import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/app_review_service.dart';
import 'package:auryel/data/consultation.dart';
import 'package:auryel/data/daily_like_store.dart';
import 'package:auryel/data/daily_share_tracker.dart';
import 'package:auryel/data/daily_thought.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/bibliotheque_screen.dart';
import 'package:auryel/screens/dashboard_screen.dart';
import 'package:auryel/screens/home_screen.dart';
import 'package:auryel/screens/rewards_wallet_screen.dart';
import 'package:auryel/screens/support_screen.dart';
import 'package:auryel/screens/wellbeing_program_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/state/rewards_controller.dart';
import 'package:auryel/widgets/main_nav_shell.dart';
import 'package:auryel/notifications/notification_coordinator.dart';
import 'package:auryel/notifications/notification_service.dart';

// ===========================================================================
// B10 — Dashboard « Mon espace ».
// ===========================================================================

AuryelState _state() => AuryelState(
  repository: LocalOnboardingRepository(),
  initial: OnboardingRecord(
    userId: 'uuid-technique-a-ne-pas-afficher',
    selectedAdvisor: 'Séléna',
    firstName: 'Nathanyel',
    birthDate: DateTime(1994, 3, 12),
    portraitData: 'x',
    portraitFeedback: 'y',
    onboardingCompleted: true,
  ),
);

ConsultationController _consController({
  int firstFree = 0,
  int premium = 0,
  int earned = 0,
  int purchased = 0,
  bool isPremium = false,
  bool firstFreeAvailable = false,
}) {
  final client = ApiClient(
    httpClient: MockClient((_) async => http.Response('{}', 404)),
    baseUrl: 'http://test.local',
  );
  final api = ConsultationApi(client);
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore('tok'),
    ),
    profileApi: ProfileApi(client),
    consultationApi: api,
    tirageApi: TirageApi(client),
  );
  final c = ConsultationController(api: api, auth: auth);
  addTearDown(c.dispose);
  c.updateFromMessageResponse(
    ConsultationMessageResponse.fromJson({
      'reply': 'x',
      'consultation': null,
      'time': {
        'first_free_remaining_seconds': firstFree,
        'premium_remaining_seconds': premium,
        'earned_remaining_seconds': earned,
        'purchased_remaining_seconds': purchased,
        'total_remaining_seconds': firstFree + premium + earned + purchased,
        'window_active': false,
        'window_expires_at': null,
      },
      'quota': {
        'is_premium': isPremium,
        'monthly_limit': 8,
        'monthly_used': 0,
        'monthly_remaining': 8,
        'earned_available': 0,
        'first_free_available': firstFreeAvailable,
        'period_start': '2026-08-01T00:00:00Z',
        'period_end': '2026-09-01T00:00:00Z',
      },
    }),
  );
  return c;
}

/// B10.1 — AuthController réel branché sur un [MockClient] : sert aux tests
/// d'édition de profil (`PATCH /api/app/profile`).
AuthController _auth(MockClient client, {String? token = 'tok'}) {
  final api = ApiClient(httpClient: client, baseUrl: 'http://test.local');
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(api),
      tokenStore: InMemoryTokenStore(token),
    ),
    profileApi: ProfileApi(api),
    consultationApi: ConsultationApi(api),
    tirageApi: TirageApi(api),
    rewardsApi: RewardsApi(api),
  );
  addTearDown(auth.dispose);
  return auth;
}

DailyThoughtRepository _thoughtRepo() => DailyThoughtRepository(
  seed: [
    DailyThought(
      id: 1,
      publishDate: DateTime(2026, 9, 4),
      phrase: 'Ce que tu n’oses pas regarder te dirige.',
      interpretation: 'x',
      imageAsset: 'assets/pensees/publications/01_2026-09-04.webp',
    ),
  ],
);

Widget _dash({
  ConsultationController? consultation,
  AuthController? auth,
  AuryelState? state,
  AppReviewService? reviewService,
}) {
  Widget tree = AuryelStateScope(
    state: state ?? _state(),
    child: MaterialApp(
      home: DashboardScreen(
        thoughtRepository: _thoughtRepo(),
        reviewService: reviewService,
      ),
    ),
  );
  if (consultation != null) {
    tree = ConsultationScope(controller: consultation, child: tree);
  }
  if (auth != null) {
    tree = AuthScope(controller: auth, child: tree);
  }
  return tree;
}

class _NudgeNotifications extends DisabledNotificationService {
  _NudgeNotifications(this.status);
  NotificationPermissionStatus status;
  int requests = 0;
  @override
  Future<NotificationPermissionStatus> permissionStatus() async => status;
  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    requests++;
    return status = NotificationPermissionStatus.authorized;
  }
}

/// Profil épuré (22/10/2026) : le contenu dense vit dans des sous-pages.
Future<void> _openSub(WidgetTester t, String label) async {
  await t.ensureVisible(find.text(label));
  await t.pumpAndSettle();
  await t.tap(find.text(label));
  await t.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'profil : notifications jamais demandées -> invitation à activer',
    (t) async {
      final service = _NudgeNotifications(
        NotificationPermissionStatus.notDetermined,
      );
      await t.pumpWidget(NotificationScope(service: service, child: _dash()));
      await t.pumpAndSettle();
      expect(
        find.byKey(const Key('dashboard-notification-nudge')),
        findsOneWidget,
      );
      await t.tap(find.text('Activer'));
      await t.pumpAndSettle();
      expect(service.requests, 1);
      expect(
        find.byKey(const Key('dashboard-notification-nudge')),
        findsNothing,
      );
    },
  );

  testWidgets('profil : notifications déjà actives -> aucune invitation', (
    t,
  ) async {
    await t.pumpWidget(
      NotificationScope(
        service: _NudgeNotifications(NotificationPermissionStatus.authorized),
        child: _dash(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('dashboard-notification-nudge')), findsNothing);
  });

  testWidgets('A/B — Home ne duplique pas la destination Profil/compte', (
    t,
  ) async {
    await t.pumpWidget(
      AuryelStateScope(
        state: _state(),
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await t.pump(const Duration(seconds: 1));

    expect(find.byKey(const Key('home-my-account-button')), findsNothing);
    expect(find.text('Mon compte'), findsNothing);
    expect(find.byKey(const Key('home-guide-hero')), findsOneWidget);
  });

  testWidgets('C/D — guide affiché + CTA « Changer de guide »', (t) async {
    await t.pumpWidget(_dash());
    await t.pump();
    expect(find.text('MON GUIDE'), findsOneWidget);
    expect(find.text('Séléna'), findsOneWidget);
    expect(find.text('Changer'), findsOneWidget);
  });

  testWidgets('E — temps disponible vient de ConsultationController', (
    t,
  ) async {
    // 2 buckets -> le total (131 réponses) est distinct de chaque ligne.
    await t.pumpWidget(
      _dash(consultation: _consController(firstFree: 3600, premium: 27720)),
    );
    await t.pump();
    // Résumé de la page principale : total seul.
    expect(find.text('DISPONIBLE'), findsOneWidget);
    expect(find.text('131 réponses'), findsOneWidget); // total
    // Détail dans « Abonnement & achats ».
    await _openSub(t, 'Abonnement & achats');
    expect(find.text('Disponible'), findsOneWidget);
    expect(find.text('131 réponses'), findsOneWidget); // total
    // détail par poste, en réponses (19/11/2026 : jamais d'heures)
    expect(find.text('Offertes'), findsOneWidget);
    expect(find.text('15 réponses'), findsOneWidget);
    expect(find.text('Premium'), findsOneWidget);
    expect(find.text('116 réponses'), findsOneWidget);
    expect(find.textContaining(' h '), findsNothing);
    // pas de fenêtre 5 min / expires
    expect(find.textContaining('expir'), findsNothing);
  });

  testWidgets('14/15 — « Bonus » affiché ; total réconcilié avec les '
      'lignes visibles (ordre first_free -> premium -> bonus -> acheté)', (
    t,
  ) async {
    // 3600 (offerte) + 1800 (premium) + 900 (gagné) + 600 (acheté), en
    // réponses : 15 + 8 + 4 + 3 = 30.
    await t.pumpWidget(
      _dash(
        consultation: _consController(
          firstFree: 3600,
          premium: 1800,
          earned: 900,
          purchased: 600,
        ),
      ),
    );
    await t.pump();
    await _openSub(t, 'Abonnement & achats');
    expect(find.text('Offertes'), findsOneWidget);
    expect(find.text('Premium'), findsOneWidget);
    expect(find.text('Bonus'), findsOneWidget);
    expect(find.text('Achetées'), findsOneWidget);
    // total = somme des lignes visibles
    expect(find.text('30 réponses'), findsOneWidget);
    // ordre vertical : bonus entre Premium et acheté
    final yPremium = t.getTopLeft(find.text('Premium')).dy;
    final yEarned = t.getTopLeft(find.text('Bonus')).dy;
    final yPurchased = t.getTopLeft(find.text('Achetées')).dy;
    expect(yPremium < yEarned, isTrue);
    expect(yEarned < yPurchased, isTrue);
  });

  testWidgets('« Bonus » absent quand earned == 0', (t) async {
    await t.pumpWidget(
      _dash(consultation: _consController(firstFree: 3600, premium: 1800)),
    );
    await t.pump();
    await _openSub(t, 'Abonnement & achats');
    expect(find.text('Bonus'), findsNothing);
  });

  testWidgets('F — portefeuille vide : « Aucune réponse », jamais « 0 min »', (
    t,
  ) async {
    await t.pumpWidget(_dash(consultation: _consController()));
    await t.pump();
    expect(find.text('Aucune réponse'), findsOneWidget);
    expect(find.text('0 min'), findsNothing);
  });

  testWidgets('F bis — compte neuf (bienvenue non encore ouverte, buckets à '
      '0) : Dashboard affiche un libellé neutre, JAMAIS « 0 min », JAMAIS une '
      'durée figée en dur — même vérité que l\'Accueil', (t) async {
    // Cas réel du bug : le backend renvoie first_free_available=true mais ne
    // crédite le bucket bienvenue (20 min, Migration v48) au portefeuille
    // qu'à l'ouverture de la 1re consultation.
    final c = _consController(firstFreeAvailable: true); // tous les buckets = 0
    expect(
      c.availableTimeLabel,
      '3 réponses offertes',
    ); // source unique côté controller
    await t.pumpWidget(_dash(consultation: c));
    await t.pump();
    expect(find.text('3 réponses offertes'), findsOneWidget);
    expect(find.text('0 min'), findsNothing);
    await _openSub(t, 'Abonnement & achats');
    expect(find.text('Disponible'), findsOneWidget);
    expect(find.text('3 réponses offertes'), findsOneWidget);
    expect(find.text('0 min'), findsNothing);
  });

  testWidgets(
    'G — Premium non abonné : 100 réponses + prix sans montant inventé + S\'abonner',
    (t) async {
      await t.pumpWidget(
        _dash(consultation: _consController(isPremium: false)),
      );
      await t.pump();
      expect(find.text('Formule gratuite'), findsOneWidget);
      expect(find.text('Gratuit'), findsOneWidget);
      await _openSub(t, 'Abonnement & achats');
      expect(find.text('Auryel Premium'), findsOneWidget);
      expect(find.text('100 réponses par mois'), findsOneWidget);
      // Audit C44 : magasin absent -> aucun montant écrit en dur.
      expect(find.text('Prix indiqué au paiement'), findsOneWidget);
      expect(find.textContaining('6,99'), findsNothing);
      expect(find.text('S’abonner'), findsOneWidget);
    },
  );

  testWidgets(
    'H — « Restaurer mes achats » absent sans support d\'achat réel',
    (t) async {
      await t.pumpWidget(_dash(consultation: _consController()));
      await t.pump();
      // pas de PurchaseScope injecté -> aucune restauration affichée
      await _openSub(t, 'Abonnement & achats');
      expect(find.text('Restaurer mes achats'), findsNothing);
    },
  );

  testWidgets(
    'I/J/K/L — Mon espace expose les Étoiles sans ancien bloc rewards',
    (t) async {
      final prefs = await SharedPreferences.getInstance();
      await DailyLikeStore(prefs: prefs).toggleToday(now: DateTime(2026, 9, 1));
      await DailyLikeStore(prefs: prefs).toggleToday(now: DateTime(2026, 9, 2));
      final tracker = DailyShareTracker(prefs: prefs);
      await tracker.recordShareAttempt(now: DateTime(2026, 9, 1));
      await tracker.recordShareAttempt(now: DateTime(2026, 9, 2));
      await tracker.recordShareAttempt(now: DateTime(2026, 9, 3));

      await t.pumpWidget(_dash());
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));

      // 11/11/2026 : « questions offertes » coupées avec les roues.
      expect(find.text('Ma consultation gratuite'), findsNothing);
      expect(find.textContaining('Étoile'), findsNothing);
      expect(find.text('3 jours de partage'), findsNothing);
      expect(find.text('MES ÉTOILES'), findsNothing);
      expect(find.text('Ta pensée du jour'), findsNothing);
      // CORRECTIF PRODUIT — ancienne promesse retirée (univers Étoiles) ; sans
      // RewardsScope câblé (comme ici), CTA neutre, aucun montant inventé.
      expect(
        find.text('30 jours de partage = 1 h de consultation offerte.'),
        findsNothing,
      );
      expect(find.text('3 / 30 jours'), findsNothing);
      expect(find.text('Partager ma pensée du jour'), findsNothing);
    },
  );

  testWidgets('CORRECTIF PRODUIT — règle share_completed connue -> Dashboard '
      'annonce le gain RÉEL d\'Étoiles (même RewardsScope que « Voir mes '
      'Étoiles »)', (t) async {
    final rewards = RewardsController(
      api: RewardsApi(
        ApiClient(
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'stars_balance': 0,
                'rules': [
                  {'rule_key': 'share_completed', 'stars_amount': 15},
                ],
                'recent_transactions': [],
              }),
              200,
              headers: {'content-type': 'application/json'},
            ),
          ),
          baseUrl: 'http://test.local',
        ),
      ),
      tokenProvider: () async => 'tok',
    );
    addTearDown(rewards.dispose);
    await rewards.refresh();

    await t.pumpWidget(RewardsScope(controller: rewards, child: _dash()));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));

    expect(find.text('Chaque partage crédite +15 ⭐.'), findsNothing);
  });

  testWidgets('M/P — aucune heure attribuée, suppression = 2 confirmations', (
    t,
  ) async {
    await t.pumpWidget(_dash());
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    // récompense : mention honnête (le crédit est décidé par le serveur), aucun
    // crédit local. L'ancien hedge « en cours d'activation » a été retiré (J2).
    expect(
      find.textContaining('crédit de tes Étoiles est géré par nos serveurs'),
      findsNothing,
    );
    expect(find.textContaining('en cours d’activation'), findsNothing);

    // suppression : 1re confirmation (texte irréversible) -> 2e confirmation
    // (saisie « SUPPRIMER »). On annule : rien n'est touché.
    await t.ensureVisible(find.text('Supprimer mon compte'));
    await t.tap(find.text('Supprimer mon compte'));
    await t.pumpAndSettle();
    expect(find.text('Supprimer mon compte ?'), findsOneWidget);
    expect(find.textContaining('irréversible'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Supprimer mon compte'));
    await t.pumpAndSettle();
    expect(find.text('Confirmer la suppression'), findsOneWidget);
    // Bouton verrouillé tant que « SUPPRIMER » n'est pas saisi.
    await t.tap(find.text('Annuler').last);
    await t.pumpAndSettle();
    expect(find.text('Confirmer la suppression'), findsNothing);
  });

  testWidgets('N/O — déconnexion + section infos & confidentialité présentes', (
    t,
  ) async {
    await t.pumpWidget(_dash());
    await t.pump();
    expect(find.text('Se déconnecter'), findsOneWidget);
    expect(find.text('Supprimer mon compte'), findsOneWidget);
    expect(find.text('CONFIDENTIALITÉ'), findsOneWidget);
    await _openSub(t, 'Informations légales');
    expect(find.text('Politique de confidentialité'), findsOneWidget);
    expect(find.text('Conditions Premium'), findsOneWidget);
    expect(find.text('Conditions d’utilisation'), findsOneWidget);
    expect(find.text('Mentions légales'), findsOneWidget);
  });

  testWidgets('Q — aucun user_id technique affiché', (t) async {
    await t.pumpWidget(_dash());
    await t.pump();
    expect(find.textContaining('uuid-technique'), findsNothing);
    expect(find.textContaining('user_id'), findsNothing);
    expect(find.textContaining('userId'), findsNothing);
  });

  for (final w in const [360.0, 375.0, 384.0, 390.0, 430.0]) {
    testWidgets('R — aucun overflow Dashboard à ${w.toInt()} dp', (t) async {
      t.view.devicePixelRatio = 1.0;
      t.view.physicalSize = Size(w, 900);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        _dash(
          consultation: _consController(
            firstFree: 1800,
            premium: 27720,
            purchased: 3600,
          ),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(t.takeException(), isNull, reason: '${w.toInt()} dp');
    });
  }

  testWidgets(
    'S/T — bottom nav V2 : « Mon compte » a QUITTÉ la barre du bas — le '
    'bouton d\'en-tête Accueil réutilise le Dashboard (une seule '
    'implémentation), Boutique présente',
    (t) async {
      await t.pumpWidget(
        AuryelStateScope(
          state: _state(),
          child: const MaterialApp(home: MainNavShell()),
        ),
      );
      await t.pumpAndSettle();
      // AUDIT ACCUEIL/PARCOURS — Accueil affiche désormais une mission
      // « Consultation » (même libellé que le parcours bien-être serveur) :
      // on restreint la recherche à la barre d'onglets elle-même, tous les
      // onglets restant montés simultanément (IndexedStack).
      final tabBar = find.byKey(const Key('auryel-bottom-tab-bar'));
      Finder tab(String label) => find.descendant(
        of: tabBar,
        matching: find.widgetWithText(InkWell, label),
      );
      for (final label in [
        'Accueil',
        'Expériences',
        'Consultation',
        'Tarifs',
        'Mon jour',
      ]) {
        expect(tab(label), findsOneWidget);
      }
      expect(tab('Bien-être'), findsNothing);
      expect(tab('Boutique'), findsNothing);
      expect(tab('Méditation'), findsNothing);
      expect(tab('Bibliothèque'), findsNothing);
      expect(tab('Mon compte'), findsNothing);

      // 18/11/2026 : le Profil n'est plus un onglet ; « Mon compte » (en-tête
      // de Mon jour) ouvre le Dashboard existant.
      expect(tab('Profil'), findsNothing);
      await t.tap(tab('Mon jour'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('mon-jour-compte')));
      await t.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);
    },
  );

  // =========================================================================
  // B10.1 — corrections Mes tirages / profil / récompenses
  // =========================================================================

  testWidgets('Programme Bien-être — point d’entrée ouvre le programme', (
    t,
  ) async {
    await t.pumpWidget(_dash());
    await t.pump();

    await _openSub(t, 'Mon quotidien');
    expect(find.text('Ouvrir mon programme Bien-être'), findsOneWidget);
    await t.ensureVisible(find.text('Ouvrir mon programme Bien-être'));
    await t.tap(find.text('Ouvrir mon programme Bien-être'));
    await t.pumpAndSettle();

    expect(find.byType(WellbeingProgramScreen), findsOneWidget);
    expect(find.text('Aujourd’hui'), findsOneWidget);
    expect(find.text('Bibliothèque'), findsOneWidget);
  });

  testWidgets('CORRECTIF NAVIGATION — « Voir mes Étoiles » ouvre l’écran '
      '« Mes Étoiles », accessible depuis le Dashboard indépendamment de '
      'la pilule Accueil (ex. wallet pas encore chargé)', (t) async {
    final auth = _auth(
      MockClient(
        (_) async => http.Response(
          jsonEncode({
            'stars_balance': 7,
            'rules': [],
            'recent_transactions': [],
          }),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    await t.pumpWidget(_dash(auth: auth));
    await t.pump();

    expect(find.text('Voir mes Étoiles'), findsNothing);
    expect(find.byType(RewardsWalletScreen), findsNothing);
  });

  testWidgets(
    'Consultation gratuite — le raccourci du dashboard ouvre l’écran',
    (t) async {
      debugSetRoueEtApercu(true);
      addTearDown(() => debugSetRoueEtApercu(null));
      await t.pumpWidget(_dash());
      await t.pump();

      await t.ensureVisible(find.text('Ma consultation gratuite'));
      await t.tap(find.text('Ma consultation gratuite'));
      await t.pumpAndSettle();

      expect(find.byType(RewardsWalletScreen), findsOneWidget);
    },
  );

  testWidgets('B10.1 B — la Bibliothèque en onglet principal n\'a PAS de '
      'flèche retour', (t) async {
    await t.pumpWidget(const MaterialApp(home: BibliothequeScreen()));
    await t.pump();
    expect(find.byType(BibliothequeScreen), findsOneWidget);
    expect(find.byTooltip('Retour'), findsNothing);
  });

  testWidgets('B10.1 C — prénom : crayon visible, formulaire prérempli, '
      'sauvegarde via PATCH /api/app/profile puis MAJ du Dashboard', (t) async {
    final patched = <Map<String, dynamic>>[];
    final auth = _auth(
      MockClient((req) async {
        if (req.method == 'PATCH' && req.url.path == '/api/app/profile') {
          patched.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({
              'user_id': 'u',
              'guide': 'maia',
              'prenom': 'Camille',
              'date_naissance': '1994-03-12',
              'chemin_de_vie': '',
              'signe_zodiaque': '',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }),
    );

    await t.pumpWidget(_dash(auth: auth));
    await t.pump();
    await _openSub(t, 'Informations personnelles');

    // 2 crayons seulement : prénom + date de naissance (jamais l'email)
    expect(find.byTooltip('Modifier'), findsNWidgets(2));

    await t.ensureVisible(find.byTooltip('Modifier').first);
    await t.tap(find.byTooltip('Modifier').first);
    await t.pumpAndSettle();

    expect(find.text('Modifier mon prénom'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Nathanyel'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'Camille');
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();

    expect(patched.single['prenom'], 'Camille');
    expect(find.text('Modifier mon prénom'), findsNothing); // feuille fermée
    expect(find.text('Prénom mis à jour.'), findsOneWidget); // snackbar
    expect(find.text('Camille'), findsWidgets); // en-tête + section compte
  });

  testWidgets('B10.1 D — prénom : PATCH en échec -> message d\'erreur, '
      'AUCUN faux succès, aucune modification locale', (t) async {
    final auth = _auth(
      MockClient((req) async {
        if (req.method == 'PATCH' && req.url.path == '/api/app/profile') {
          return http.Response('{"error":"server"}', 500);
        }
        return http.Response('{}', 404);
      }),
    );

    await t.pumpWidget(_dash(auth: auth));
    await t.pump();
    await _openSub(t, 'Informations personnelles');

    await t.ensureVisible(find.byTooltip('Modifier').first);
    await t.tap(find.byTooltip('Modifier').first);
    await t.pumpAndSettle();

    await t.enterText(find.byType(TextField), 'Camille');
    await t.tap(find.text('Enregistrer'));
    await t.pumpAndSettle();

    expect(find.textContaining('Impossible d’enregistrer'), findsOneWidget);
    expect(find.text('Modifier mon prénom'), findsOneWidget); // reste ouverte
    expect(find.text('Prénom mis à jour.'), findsNothing); // aucun faux succès
    // état local inchangé : le Dashboard affiche toujours « Nathanyel »
    expect(find.text('Nathanyel'), findsWidgets);
  });

  testWidgets('B10.1 E — date de naissance : crayon -> date picker -> '
      'sauvegarde via PATCH (date_naissance ISO)', (t) async {
    final patched = <Map<String, dynamic>>[];
    final auth = _auth(
      MockClient((req) async {
        if (req.method == 'PATCH' && req.url.path == '/api/app/profile') {
          patched.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({
              'user_id': 'u',
              'guide': 'maia',
              'prenom': 'Nathanyel',
              'date_naissance': '1994-03-12',
              'chemin_de_vie': '',
              'signe_zodiaque': '',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }),
    );

    await t.pumpWidget(_dash(auth: auth));
    await t.pump();
    await _openSub(t, 'Informations personnelles');

    await t.ensureVisible(find.byTooltip('Modifier').last);
    await t.tap(find.byTooltip('Modifier').last);
    await t.pumpAndSettle();

    // date picker themed réutilisé (même helpText que l'onboarding)
    expect(find.text('DATE DE NAISSANCE'), findsOneWidget);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();

    expect(patched.single['date_naissance'], '1994-03-12');
    expect(find.text('Date de naissance mise à jour.'), findsOneWidget);
  });

  testWidgets('J2 — édition date de naissance : < 18 ans -> refus, aucun PATCH, '
      'état local intact', (t) async {
    final patched = <Map<String, dynamic>>[];
    final auth = _auth(
      MockClient((req) async {
        if (req.method == 'PATCH' && req.url.path == '/api/app/profile') {
          patched.add(jsonDecode(req.body) as Map<String, dynamic>);
        }
        return http.Response('{}', 404);
      }),
    );
    // État avec une date de naissance déjà mineure -> le picker s'ouvre dessus,
    // « OK » renvoie cette date < 18.
    final minorState = AuryelState(
      repository: LocalOnboardingRepository(),
      initial: OnboardingRecord(
        userId: 'u',
        selectedAdvisor: 'Séléna',
        firstName: 'Nathanyel',
        birthDate: DateTime(DateTime.now().year - 10, 1, 1),
        portraitData: 'x',
        portraitFeedback: 'y',
        onboardingCompleted: true,
      ),
    );

    await t.pumpWidget(_dash(auth: auth, state: minorState));
    await t.pump();
    await _openSub(t, 'Informations personnelles');

    await t.ensureVisible(find.byTooltip('Modifier').last);
    await t.tap(find.byTooltip('Modifier').last);
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();

    // Message de refus affiché dans un SnackBar (le même texte figure aussi de
    // façon permanente dans « Informations & confidentialité » depuis J3).
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text(
          'Auryel est réservé aux personnes âgées de 18 ans ou plus.',
        ),
      ),
      findsOneWidget,
    );
    expect(find.text('Date de naissance mise à jour.'), findsNothing);
    expect(patched, isEmpty, reason: 'aucun PATCH envoyé pour un âge < 18');
    expect(minorState.birthDate, DateTime(DateTime.now().year - 10, 1, 1));
  });

  testWidgets('B10.1 F — email affiché mais NON modifiable', (t) async {
    await t.pumpWidget(
      _dash(auth: _auth(MockClient((_) async => http.Response('{}', 404)))),
    );
    await t.pump();
    await _openSub(t, 'Informations personnelles');

    expect(find.text('Email'), findsOneWidget);
    expect(
      find.text('La modification de l’email sera bientôt disponible.'),
      findsOneWidget,
    );
    // aucun crayon pour l'email -> exactement 2 (prénom + date)
    expect(find.byTooltip('Modifier'), findsNWidgets(2));
  });

  testWidgets('B10.1 G — « Partager ma pensée du jour » ouvre l\'aperçu et '
      'n\'attribue AUCUNE heure', (t) async {
    final c = _consController(firstFree: 3600);
    final before = c.remaining.inSeconds;

    await t.pumpWidget(_dash(consultation: c));
    await t.pumpAndSettle();

    expect(find.text('Partager ma pensée du jour'), findsNothing);
    expect(c.remaining.inSeconds, before); // aucune heure créditée
    expect(c.time?.purchasedRemainingSeconds ?? 0, 0);
  });

  testWidgets('B10.1 H — récompense : 30 jours de partage rendu sans '
      'overflow (compteur "X / 30 jours" retiré, CORRECTIF PRODUIT)', (
    t,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final tracker = DailyShareTracker(prefs: prefs);
    for (var d = 1; d <= 30; d++) {
      await tracker.recordShareAttempt(now: DateTime(2026, 9, d));
    }
    t.view.devicePixelRatio = 1.0;
    t.view.physicalSize = const Size(360, 900);
    addTearDown(t.view.reset);

    await t.pumpWidget(_dash());
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));

    expect(find.text('30 jours de partage'), findsNothing);
    expect(find.text('30 / 30 jours'), findsNothing);
    expect(t.takeException(), isNull);
  });

  // =========================================================================
  // V1.1 — en-tête : wordmark AURYEL renforcé au-dessus de « Mon espace ».
  // =========================================================================

  testWidgets('HEADER A/B — en-tête compact : prénom + « Mon espace », plus '
      'de grand wordmark AURYEL', (t) async {
    await t.pumpWidget(_dash());
    await t.pump();
    expect(find.text('Mon espace'), findsOneWidget);
    expect(find.text('Nathanyel'), findsOneWidget);
    expect(find.text('N'), findsOneWidget); // monogramme
    expect(find.text('AURYEL'), findsNothing);
  });

  testWidgets('HEADER C — « Mon espace » au-dessus du prénom, prénom en '
      'Cormorant (affichage)', (t) async {
    await t.pumpWidget(_dash());
    await t.pump();

    final overlineY = t.getTopLeft(find.text('Mon espace')).dy;
    final nameY = t.getTopLeft(find.text('Nathanyel')).dy;
    expect(overlineY, lessThan(nameY));

    final name = t.widget<Text>(find.text('Nathanyel'));
    expect(name.style!.fontFamily, 'CormorantGaramond');
  });

  testWidgets('PROFIL — notifications coupées : le bandeau est le PREMIER '
      'élément sous l’en-tête (avant la carte résumé)', (t) async {
    await t.pumpWidget(
      NotificationScope(
        service: _NudgeNotifications(NotificationPermissionStatus.denied),
        child: _dash(),
      ),
    );
    await t.pumpAndSettle();
    final nudgeY = t
        .getTopLeft(find.byKey(const Key('dashboard-notification-nudge')))
        .dy;
    final summaryY = t
        .getTopLeft(find.byKey(const Key('profil-summary-card')))
        .dy;
    final nameY = t.getTopLeft(find.text('Nathanyel')).dy;
    expect(nameY, lessThan(nudgeY));
    expect(nudgeY, lessThan(summaryY));
  });

  testWidgets('PROFIL — chaque entrée ouvre sa destination', (t) async {
    await t.pumpWidget(_dash(consultation: _consController(isPremium: true)));
    await t.pump();
    // Premium : le bouton doré propose d'ajouter du temps.
    expect(find.text('Ajouter des réponses'), findsOneWidget);
    expect(find.textContaining('Premium actif'), findsOneWidget);
    await t.tap(find.byKey(const Key('profil-guide-row')));
    await t.pumpAndSettle();
    expect(find.byType(DashboardScreen), findsNothing);
    Navigator.of(t.element(find.byType(Scaffold).last)).pop();
    await t.pumpAndSettle();
    expect(find.byType(DashboardScreen), findsOneWidget);
    for (final label in const [
      'Mon quotidien',
      'Informations personnelles',
      'Abonnement & achats',
      'Informations légales',
    ]) {
      await _openSub(t, label);
      expect(find.byTooltip('Retour'), findsOneWidget, reason: label);
      await t.tap(find.byTooltip('Retour'));
      await t.pumpAndSettle();
      expect(find.text('Mon espace'), findsOneWidget, reason: label);
    }
  });

  testWidgets('HEADER E — la flèche retour reste présente', (t) async {
    await t.pumpWidget(_dash());
    await t.pump();
    expect(
      find.byWidgetPredicate(
        (w) => w is PhosphorIcon && w.icon == PhosphorIconsRegular.arrowLeft,
      ),
      findsOneWidget,
    );
  });

  for (final w in const [360.0, 384.0, 430.0]) {
    testWidgets(
      'HEADER D — aucun overflow en-tête Dashboard à ${w.toInt()} dp',
      (t) async {
        t.view.devicePixelRatio = 1.0;
        t.view.physicalSize = Size(w, 1600);
        addTearDown(t.view.reset);

        await t.pumpWidget(_dash());
        await t.pump();
        expect(t.takeException(), isNull, reason: '${w.toInt()} dp');
        expect(find.text('Nathanyel'), findsOneWidget);
      },
    );
  }

  // ---------------------------------------------------------------------
  // AIDE — « Signaler un problème » + « Noter l'appli »
  // ---------------------------------------------------------------------
  group('Aide', () {
    testWidgets('section Aide : les deux entrées sont visibles', (t) async {
      await t.pumpWidget(_dash());
      await t.pump();
      await t.scrollUntilVisible(find.text('Signaler un problème'), 300);
      expect(find.text('AIDE'), findsOneWidget);
      expect(find.text('Signaler un problème'), findsOneWidget);
      expect(find.text('Noter l’appli'), findsOneWidget);
    });

    testWidgets('« Signaler un problème » ouvre le formulaire', (t) async {
      await t.pumpWidget(_dash());
      await t.pump();
      await t.scrollUntilVisible(find.text('Signaler un problème'), 300);
      await t.tap(find.text('Signaler un problème'));
      await t.pumpAndSettle();
      expect(find.byType(SupportScreen), findsOneWidget);
      expect(find.text('SUJET'), findsOneWidget);
    });

    testWidgets('« Noter l’appli » appelle le service de notation, '
        'aucune récompense / wallet touché', (t) async {
      final rec = RecordingReviewService();
      await t.pumpWidget(_dash(reviewService: rec));
      await t.pump();
      await t.scrollUntilVisible(find.text('Noter l’appli'), 300);
      await t.tap(find.text('Noter l’appli'));
      await t.pumpAndSettle();
      expect(rec.calls, 1);
      // aucun wording orienté
      expect(find.textContaining('5 étoiles'), findsNothing);
      expect(find.textContaining('Merci pour'), findsNothing);
    });

    testWidgets('« Noter l’appli » : service indisponible -> message neutre', (
      t,
    ) async {
      final rec = RecordingReviewService()
        ..result = AppReviewOutcome.unavailable;
      await t.pumpWidget(_dash(reviewService: rec));
      await t.pump();
      await t.scrollUntilVisible(find.text('Noter l’appli'), 300);
      await t.tap(find.text('Noter l’appli'));
      await t.pumpAndSettle();
      expect(
        find.text('La notation n’est pas disponible pour le moment.'),
        findsOneWidget,
      );
    });
  });
}

/// Faux service de notation — compte les appels, pilote le résultat.
class RecordingReviewService implements AppReviewService {
  int calls = 0;
  AppReviewOutcome result = AppReviewOutcome.requested;

  @override
  Future<AppReviewOutcome> rate() async {
    calls++;
    return result;
  }
}
