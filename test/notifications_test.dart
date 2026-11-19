import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/consultation.dart';
import 'package:auryel/data/daily_thought.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/notifications/app_settings_opener.dart';
import 'package:auryel/notifications/notification_coordinator.dart';
import 'package:auryel/notifications/notification_payload.dart';
import 'package:auryel/notifications/notification_router.dart';
import 'package:auryel/notifications/notification_service.dart';
import 'package:auryel/notifications/push_token_registrar.dart';
import 'package:auryel/screens/notification_settings_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/widgets/daily_message_sheet.dart';
import 'package:auryel/widgets/main_nav_shell.dart';
import 'package:auryel/screens/chiffre_mystere_screen.dart';
import 'package:auryel/data/resultat_web_en_attente.dart';

// ===========================================================================
// LOT FCM / NOTIFICATIONS — architecture pure Dart (Firebase NON configuré).
// ===========================================================================
// ignore_for_file: prefer_initializing_formals

class _FakeNotificationService implements AuryelNotificationService {
  _FakeNotificationService({
    NotificationPayload? initial,
    this.status = NotificationPermissionStatus.notDetermined,
    this.token,
  }) : _initial = initial;

  NotificationPayload? _initial;
  NotificationPermissionStatus status;
  String? token;
  int initializeCalls = 0;
  int requestCalls = 0;

  final _opened = StreamController<NotificationPayload>.broadcast();
  final _foreground = StreamController<NotificationPayload>.broadcast();
  final _tokenRefresh = StreamController<String>.broadcast();

  void emitOpened(NotificationPayload p) => _opened.add(p);
  void emitTokenRefresh(String t) => _tokenRefresh.add(t);

  @override
  Future<void> initialize() async => initializeCalls++;

  @override
  bool get isAvailable => true;

  @override
  Future<NotificationPermissionStatus> permissionStatus() async => status;

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    requestCalls++;
    return status;
  }

  @override
  Future<String?> currentToken() async => token;

  @override
  Stream<String> get onTokenRefresh => _tokenRefresh.stream;

  @override
  Stream<NotificationPayload> get onMessageOpened => _opened.stream;

  @override
  Stream<NotificationPayload> get onForegroundMessage => _foreground.stream;

  @override
  NotificationPayload? takeInitialPayload() {
    final p = _initial;
    _initial = null;
    return p;
  }

  @override
  void dispose() {
    _opened.close();
    _foreground.close();
    _tokenRefresh.close();
  }
}

class _RecordingRegistrar implements PushTokenRegistrar {
  final List<String> registered = [];
  final List<String> unregistered = [];
  int unregisterCalls = 0;

  @override
  Future<void> register(String token) async => registered.add(token);

  @override
  Future<void> unregister(String token) async {
    unregisterCalls++;
    unregistered.add(token);
  }
}

class _RecordingOpener implements AppSettingsOpener {
  int opened = 0;
  @override
  Future<void> open() async => opened++;
}

AuryelState _state() => AuryelState(
  repository: LocalOnboardingRepository(),
  initial: OnboardingRecord(
    userId: 'u-1',
    selectedAdvisor: 'Maïa',
    firstName: 'Nina',
    birthDate: DateTime(1994, 1, 1),
    portraitData: 't',
    portraitFeedback: 'ok',
    onboardingCompleted: true,
  ),
);

/// Un jeton est toujours présent en stockage ; [signedIn] true -> on appelle
/// `restore()` (statut `signedIn`). Sinon le statut reste `unknown` (isSignedIn
/// == false), et un `restore()` ultérieur du test peut le faire basculer.
Future<AuthController> _auth({bool signedIn = false}) async {
  final client = ApiClient(
    httpClient: MockClient((req) async {
      if (req.url.path == '/api/account') {
        return http.Response(
          jsonEncode({'user_id': 'u-1', 'email': 'nina@example.com'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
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
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore('tok'),
    ),
    profileApi: ProfileApi(client),
    consultationApi: ConsultationApi(client),
    tirageApi: TirageApi(client),
  );
  if (signedIn) await auth.restore();
  addTearDown(auth.dispose);
  return auth;
}

DailyThoughtRepository _thoughts() => DailyThoughtRepository(
  seed: [
    DailyThought(
      id: 1,
      publishDate: DateTime(2026, 9, 4),
      phrase: 'Ce qui doit venir à toi trouve toujours le chemin.',
      interpretation: 'Une interprétation.',
      imageAsset: 'assets/pensees/publications/01_2026-09-04.webp',
    ),
  ],
);

/// Contrôleur de consultation dont le dernier quota est marqué « détresse ».
ConsultationController _distressController(AuthController auth) {
  final client = ApiClient(
    httpClient: MockClient((_) async => http.Response('{}', 404)),
    baseUrl: 'http://test.local',
  );
  final c = ConsultationController(api: ConsultationApi(client), auth: auth)
    ..updateFromMessageResponse(
      ConsultationMessageResponse.fromJson({
        'reply': 'x',
        'consultation': null,
        'quota': {
          'is_premium': false,
          'monthly_limit': 0,
          'monthly_used': 0,
          'monthly_remaining': 0,
          'earned_available': 0,
          'first_free_available': false,
          'distress': true,
          'period_start': '2026-10-01T00:00:00Z',
          'period_end': '2026-11-01T00:00:00Z',
        },
      }),
    );
  addTearDown(c.dispose);
  return c;
}

Future<int> _pumpShell(
  WidgetTester t,
  _FakeNotificationService fake, {
  bool signedIn = true,
  bool distress = false,
}) async {
  final auth = await _auth(signedIn: signedIn);
  Widget app = MaterialApp(
    home: MainNavShell(
      notificationsOverride: fake,
      thoughtRepositoryOverride: _thoughts(),
    ),
  );
  if (distress) {
    app = ConsultationScope(controller: _distressController(auth), child: app);
  }
  await t.pumpWidget(
    AuthScope(
      controller: auth,
      child: AuryelStateScope(state: _state(), child: app),
    ),
  );
  await t.pumpAndSettle();
  return t.widget<MainNavScope>(find.byType(MainNavScope)).currentIndex;
}

int _currentIndex(WidgetTester t) =>
    t.widget<MainNavScope>(find.byType(MainNavScope)).currentIndex;

NotificationPayload _payload(String type) =>
    NotificationPayload.fromData({'type': type});

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // -------------------------------------------------------------------------
  // ROUTER (unitaire)
  // -------------------------------------------------------------------------
  group('NotificationRouter', () {
    test('resultat_web : type connu, ouvert par MainNavShell', () {
      expect(_payload('resultat_web').type, NotificationType.resultatWeb);
      expect(
        const NotificationRouter().routeFor(NotificationType.resultatWeb),
        isNull,
      );
    });

    const router = NotificationRouter();

    // 18/11/2026 : horoscope + mot du jour -> onglet « Mon jour ».
    test('1 — daily_thought -> Mon jour', () {
      expect(
        router.routeFor(NotificationType.dailyThought)!.tabIndex,
        kTabMonJour,
      );
    });
    test('2 — daily_meditation -> Bien-être (1)', () {
      expect(
        router.routeFor(NotificationType.dailyMeditation)!.tabIndex,
        kTabBienEtre,
      );
    });
    test('3 — weekly_sleep -> Bien-être (1)', () {
      expect(
        router.routeFor(NotificationType.weeklySleep)!.tabIndex,
        kTabBienEtre,
      );
    });
    test('4 — personal_guidance -> Consultation (2), requiresAuth', () {
      final r = router.routeFor(NotificationType.personalGuidance)!;
      expect(r.tabIndex, kTabConsultation);
      expect(r.requiresAuth, isTrue);
    });
    test('5 — weekly_life_lesson supprimé -> type inconnu', () {
      expect(
        NotificationType.fromWire('weekly_life_lesson'),
        NotificationType.unknown,
      );
    });
    test('6 — type inconnu -> null (aucune navigation)', () {
      expect(router.routeFor(NotificationType.unknown), isNull);
    });
    test('ebook_monthly -> Bien-être (1)', () {
      expect(
        router.routeFor(NotificationType.ebookMonthly)!.tabIndex,
        kTabBienEtre,
      );
    });
    test('wellbeing_daily -> Bien-être (1)', () {
      final payload = NotificationPayload.fromData(const {
        'type': 'wellbeing_daily',
      });
      expect(payload.type, NotificationType.wellbeingDaily);
      expect(router.routeFor(payload.type)!.tabIndex, kTabBienEtre);
    });
    test('share_thought -> Accueil (0) ; type reconnu', () {
      expect(
        NotificationType.fromWire('share_thought'),
        NotificationType.shareThought,
      );
      expect(
        const NotificationRouter().routeFor(NotificationType.shareThought),
        const NotificationRoute(tabIndex: kTabHome),
      );
      final p = NotificationPayload.fromData(const {
        'type': 'share_thought',
        'title': 'Auryel',
        'body': 'Une amie a peut-être besoin de cette pensée aujourd’hui 💛',
      });
      expect(p.isActionable, isTrue);
      expect(p.body, contains('besoin de cette pensée'));
    });

    test('8 — aucune route ne cible un onglet hors 0..4 (jamais Boutique)', () {
      for (final t in NotificationType.values) {
        final r = router.routeFor(t);
        if (r != null) {
          expect(r.tabIndex, inInclusiveRange(0, 4));
        }
      }
    });
  });

  // -------------------------------------------------------------------------
  // PAYLOAD (tolérance)
  // -------------------------------------------------------------------------
  group('NotificationPayload', () {
    test('7 — data null / vide -> unknown, aucun crash', () {
      expect(NotificationPayload.fromData(null).type, NotificationType.unknown);
      expect(NotificationPayload.fromData({}).type, NotificationType.unknown);
    });
    test('type inconnu -> unknown ; champs partiels tolérés', () {
      final p = NotificationPayload.fromData({
        'type': 'chelou',
        'title': 'Coucou',
        'extra': 42,
      });
      expect(p.type, NotificationType.unknown);
      expect(p.title, 'Coucou');
      expect(p.isActionable, isFalse);
    });
    test('champs connus parsés', () {
      final p = NotificationPayload.fromData({
        'type': 'personal_guidance',
        'consultation_id': 'c-9',
        'advisor': 'maia',
      });
      expect(p.type, NotificationType.personalGuidance);
      expect(p.consultationId, 'c-9');
      expect(p.advisor, 'maia');
    });
  });

  // -------------------------------------------------------------------------
  // DisabledNotificationService (Firebase absent)
  // -------------------------------------------------------------------------
  group('DisabledNotificationService', () {
    test('12/13/15 — indisponible, token null, streams vides, no-op', () async {
      final s = DisabledNotificationService();
      addTearDown(s.dispose);
      await s.initialize(); // ne lève pas
      expect(s.isAvailable, isFalse);
      expect(
        await s.permissionStatus(),
        NotificationPermissionStatus.unavailable,
      );
      expect(
        await s.requestPermission(),
        NotificationPermissionStatus.unavailable,
      );
      expect(await s.currentToken(), isNull);
      expect(s.takeInitialPayload(), isNull);
    });
  });

  // -------------------------------------------------------------------------
  // COORDINATOR — token / refresh vers le registrar
  // -------------------------------------------------------------------------
  group('NotificationCoordinator', () {
    test('11/12 — start() absorbe tout, aucun crash si indisponible', () async {
      final coord = NotificationCoordinator(
        service: DisabledNotificationService(),
        registrar: _RecordingRegistrar(),
      );
      await coord.start();
      await coord.start(); // idempotent
      coord.dispose();
    });

    test(
      '13 — token null (même connecté) -> registrar jamais appelé',
      () async {
        final reg = _RecordingRegistrar();
        final coord = NotificationCoordinator(
          service: _FakeNotificationService(token: null),
          registrar: reg,
          isSignedIn: () => true,
        );
        await coord.start();
        await Future<void>.delayed(Duration.zero);
        expect(reg.registered, isEmpty);
        coord.dispose();
      },
    );

    test('14 — connecté : token initial + refresh -> registrar.register '
        'appelé', () async {
      final fake = _FakeNotificationService(token: 'tok-abc');
      final reg = _RecordingRegistrar();
      final coord = NotificationCoordinator(
        service: fake,
        registrar: reg,
        isSignedIn: () => true,
      );
      await coord.start();
      await Future<void>.delayed(Duration.zero);
      expect(reg.registered, contains('tok-abc'));

      fake.emitTokenRefresh('tok-def');
      await Future<void>.delayed(Duration.zero);
      expect(reg.registered, contains('tok-def'));
      coord.dispose();
    });

    test(
      '14b — déconnecté : le jeton est bufferisé, register PAS appelé, '
      'puis onSignedIn() le flush ; unregisterCurrent() désenregistre',
      () async {
        final fake = _FakeNotificationService(token: 'tok-buf');
        final reg = _RecordingRegistrar();
        var signedIn = false;
        final coord = NotificationCoordinator(
          service: fake,
          registrar: reg,
          isSignedIn: () => signedIn,
        );
        await coord.start();
        await Future<void>.delayed(Duration.zero);
        expect(reg.registered, isEmpty); // pas de session -> rien envoyé

        signedIn = true;
        await coord.onSignedIn();
        expect(reg.registered, contains('tok-buf'));

        await coord.unregisterCurrent();
        expect(reg.unregistered, contains('tok-buf'));
        coord.dispose();
      },
    );

    test('NoopPushTokenRegistrar — n\'échoue jamais', () async {
      const reg = NoopPushTokenRegistrar();
      await reg.register('x');
      await reg.unregister('x');
    });
  });

  group('HttpPushTokenRegistrar', () {
    test('iOS envoie platform=ios sans modifier le contrat Android', () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        baseUrl: 'http://test.local',
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode({'status': 'registered'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final registrar = HttpPushTokenRegistrar(
        apiClient: client,
        bearerProvider: () async => 'session-token',
        platform: 'ios',
      );
      await registrar.register('ios-device-token');

      expect(requests, hasLength(1));
      final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect(body['fcm_token'], 'ios-device-token');
      expect(body['platform'], 'ios');
      expect(requests.single.headers['authorization'], 'Bearer session-token');
      client.close();
    });

    test('la valeur explicite android reste inchangée', () async {
      final requests = <http.Request>[];
      final client = ApiClient(
        baseUrl: 'http://test.local',
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response('{}', 200);
        }),
      );
      final registrar = HttpPushTokenRegistrar(
        apiClient: client,
        bearerProvider: () async => 'session-token',
        platform: 'android',
      );
      await registrar.register('android-device-token');

      final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect(body['platform'], 'android');
      client.close();
    });
  });

  // -------------------------------------------------------------------------
  // ROUTING dans MainNavShell
  // -------------------------------------------------------------------------
  group('MainNavShell routing', () {
    testWidgets('1 — initial daily_thought -> Mon jour', (t) async {
      final fake = _FakeNotificationService(initial: _payload('daily_thought'));
      final idx = await _pumpShell(t, fake);
      expect(idx, kTabMonJour);
    });

    testWidgets('2 — initial daily_meditation -> Bien-être', (t) async {
      final fake = _FakeNotificationService(
        initial: _payload('daily_meditation'),
      );
      expect(await _pumpShell(t, fake), kTabBienEtre);
    });

    testWidgets('3 — onMessageOpened weekly_sleep -> Bien-être', (t) async {
      final fake = _FakeNotificationService();
      await _pumpShell(t, fake);
      expect(_currentIndex(t), kTabHome);
      fake.emitOpened(_payload('weekly_sleep'));
      await t.pumpAndSettle();
      expect(_currentIndex(t), kTabBienEtre);
    });

    testWidgets('4/10 — personal_guidance (connecté) -> onglet 2', (t) async {
      final fake = _FakeNotificationService(
        initial: _payload('personal_guidance'),
      );
      expect(await _pumpShell(t, fake, signedIn: true), kTabConsultation);
    });

    test('personal_guidance conserve le guide ciblé', () {
      final route = const NotificationRouter().routeForPayload(
        NotificationPayload.fromData(const {
          'type': 'personal_guidance',
          'advisor': 'thea',
        }),
      );
      expect(route?.tabIndex, kTabConsultation);
      expect(route?.advisorId, 'thea');
    });

    testWidgets('6/7 — type inconnu / payload vide -> onglet 0, aucun crash', (
      t,
    ) async {
      final fake = _FakeNotificationService(
        initial: _payload('n-importe-quoi'),
      );
      expect(await _pumpShell(t, fake), kTabHome);
      fake.emitOpened(NotificationPayload.fromData(null));
      await t.pumpAndSettle();
      expect(_currentIndex(t), kTabHome);
      expect(t.takeException(), isNull);
    });

    testWidgets('9 — non connecté + personal_guidance -> NON routé (différé), '
        'puis rejoué après connexion', (t) async {
      final fake = _FakeNotificationService(
        initial: _payload('personal_guidance'),
      );
      final auth = await _auth(signedIn: false);
      await t.pumpWidget(
        AuthScope(
          controller: auth,
          child: AuryelStateScope(
            state: _state(),
            child: MaterialApp(home: MainNavShell(notificationsOverride: fake)),
          ),
        ),
      );
      await t.pumpAndSettle();
      // Pas poussé de force dans Consultation.
      expect(_currentIndex(t), kTabHome);

      // La session devient valide -> la destination différée est rejouée.
      await auth.restore();
      await t.pumpAndSettle();
      expect(_currentIndex(t), kTabConsultation);
    });

    testWidgets('resultat_web (tirage web) : le résultat s’ouvre au toucher', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({
        ResultatWebEnAttente.cle: jsonEncode({
          'experience': 'chiffre',
          'nombre': 7,
        }),
      });
      ResultatWebEnAttente.annonceCetteSession = true;
      addTearDown(() => ResultatWebEnAttente.annonceCetteSession = false);
      final fake = _FakeNotificationService();
      await _pumpShell(t, fake);
      // Notification envoyée : rien ne s'ouvre tout seul.
      expect(find.byType(ChiffreMystereScreen), findsNothing);
      fake.emitOpened(_payload('resultat_web'));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(find.byType(ChiffreMystereScreen), findsOneWidget);
      // Ouvert une seule fois.
      expect(await ResultatWebEnAttente.existe(), isFalse);
    });

    testWidgets('resultat_web en attente au lancement suivant : il s’ouvre', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({
        ResultatWebEnAttente.cle: jsonEncode({
          'experience': 'chiffre',
          'nombre': 7,
        }),
      });
      final fake = _FakeNotificationService();
      await _pumpShell(t, fake);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(find.byType(ChiffreMystereScreen), findsOneWidget);
      expect(await ResultatWebEnAttente.existe(), isFalse);
    });

    testWidgets('share_thought ouverte : Accueil puis directement la feuille '
        'de partage de la pensée du jour', (t) async {
      final fake = _FakeNotificationService();
      await _pumpShell(t, fake);
      await t.tap(find.text('Expériences').last);
      await t.pumpAndSettle();
      expect(_currentIndex(t), kTabExplorer);

      fake.emitOpened(_payload('share_thought'));
      await t.pumpAndSettle();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(_currentIndex(t), kTabHome);
      expect(find.byType(DailyMessageSheet), findsOneWidget);
      expect(find.text('TA PUBLICATION DU JOUR'), findsOneWidget);
    });

    testWidgets('share_thought au démarrage à froid : feuille de partage', (
      t,
    ) async {
      final fake = _FakeNotificationService(initial: _payload('share_thought'));
      expect(await _pumpShell(t, fake), kTabHome);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(find.byType(DailyMessageSheet), findsOneWidget);
    });

    testWidgets('share_thought en détresse : aucune invitation au partage', (
      t,
    ) async {
      final fake = _FakeNotificationService(initial: _payload('share_thought'));
      await _pumpShell(t, fake, distress: true);
      fake.emitOpened(_payload('share_thought'));
      await t.pumpAndSettle();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(find.byType(DailyMessageSheet), findsNothing);
    });

    testWidgets('daily_thought (8:30) : onglet Mon jour, sans fenêtre '
        'par-dessus', (t) async {
      final fake = _FakeNotificationService();
      await _pumpShell(t, fake);
      fake.emitOpened(_payload('daily_thought'));
      await t.pumpAndSettle();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(_currentIndex(t), kTabMonJour);
      expect(find.byType(DailyMessageSheet), findsNothing);
    });

    testWidgets('daily_thought en détresse : Mon jour, aucune invitation à '
        'partager', (t) async {
      final fake = _FakeNotificationService();
      await _pumpShell(t, fake, distress: true);
      fake.emitOpened(_payload('daily_thought'));
      await t.pumpAndSettle();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(_currentIndex(t), kTabMonJour);
      expect(find.byType(DailyMessageSheet), findsNothing);
      expect(find.byKey(const Key('mon-jour-partager-mot')), findsNothing);
    });

    testWidgets(
      '8 — aucune notification ne cible la Boutique (5 onglets only)',
      (t) async {
        final fake = _FakeNotificationService();
        await _pumpShell(t, fake);
        for (final type in [
          'daily_thought',
          'daily_meditation',
          'weekly_sleep',
          'personal_guidance',
          'inconnu',
        ]) {
          fake.emitOpened(_payload(type));
          await t.pumpAndSettle();
          expect(_currentIndex(t), inInclusiveRange(0, 4));
        }
      },
    );
  });

  // -------------------------------------------------------------------------
  // NotificationSettingsScreen
  // -------------------------------------------------------------------------
  group('NotificationSettingsScreen', () {
    Future<void> pump(
      WidgetTester t,
      _FakeNotificationService fake, {
      AppSettingsOpener? opener,
    }) async {
      await t.pumpWidget(
        MaterialApp(
          home: NotificationSettingsScreen(
            serviceOverride: fake,
            settingsOpener: opener ?? const NoopAppSettingsOpener(),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('16 — unavailable : message, aucun CTA', (t) async {
      final fake = _FakeNotificationService(
        status: NotificationPermissionStatus.unavailable,
      );
      await pump(t, fake);
      expect(find.text('Notifications Auryel'), findsOneWidget);
      expect(
        find.textContaining('ne sont pas encore disponibles'),
        findsOneWidget,
      );
      expect(find.text('Activer les notifications'), findsNothing);
      expect(find.text('Ouvrir les réglages'), findsNothing);
    });

    testWidgets('17 — notDetermined : CTA « Activer les notifications » '
        'appelle requestPermission', (t) async {
      final fake = _FakeNotificationService(
        status: NotificationPermissionStatus.notDetermined,
      );
      await pump(t, fake);
      expect(find.text('Activer les notifications'), findsOneWidget);
      await t.tap(find.text('Activer les notifications'));
      await t.pumpAndSettle();
      expect(fake.requestCalls, 1);
    });

    testWidgets('17b — authorized : « activées », aucun CTA', (t) async {
      final fake = _FakeNotificationService(
        status: NotificationPermissionStatus.authorized,
      );
      await pump(t, fake);
      expect(
        find.text('Les notifications Auryel sont activées.'),
        findsOneWidget,
      );
      expect(find.text('Activer les notifications'), findsNothing);
    });

    testWidgets(
      '18 — denied : « Ouvrir les réglages » utilise l\'abstraction',
      (t) async {
        final fake = _FakeNotificationService(
          status: NotificationPermissionStatus.denied,
        );
        final opener = _RecordingOpener();
        await pump(t, fake, opener: opener);
        expect(find.text('Ouvrir les réglages'), findsOneWidget);
        await t.tap(find.text('Ouvrir les réglages'));
        await t.pumpAndSettle();
        expect(opener.opened, 1);
      },
    );

    testWidgets('scope absent -> unavailable, aucun crash', (t) async {
      await t.pumpWidget(const MaterialApp(home: NotificationSettingsScreen()));
      await t.pumpAndSettle();
      expect(
        find.textContaining('ne sont pas encore disponibles'),
        findsOneWidget,
      );
    });
  });

  // -------------------------------------------------------------------------
  // 15 — app démarre sans config Firebase (DisabledNotificationService)
  // -------------------------------------------------------------------------
  testWidgets('15 — MainNavShell démarre avec DisabledNotificationService', (
    t,
  ) async {
    final coord = NotificationCoordinator(
      service: DisabledNotificationService(),
    );
    await coord.start();
    final auth = await _auth(signedIn: true);
    await t.pumpWidget(
      AuthScope(
        controller: auth,
        child: AuryelStateScope(
          state: _state(),
          child: MaterialApp(
            home: MainNavShell(notificationsOverride: coord.service),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(MainNavShell), findsOneWidget);
    expect(_currentIndex(t), kTabHome);
    expect(t.takeException(), isNull);
    coord.dispose();
  });
}
