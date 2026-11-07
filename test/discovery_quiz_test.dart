import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/analytics/meta_events.dart';
import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/config/app_mode.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/consultation_intro.dart';
import 'package:auryel/data/discovery_quiz.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/quiz_answers_sync.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/notifications/notification_payload.dart';
import 'package:auryel/notifications/notification_service.dart';
import 'package:auryel/screens/advisor_chooser_screen.dart';
import 'package:auryel/screens/onboarding/account_creation_screen.dart';
import 'package:auryel/screens/onboarding/discovery_quiz_screen.dart';
import 'package:auryel/screens/onboarding/meta_consent_onboarding_screen.dart';
import 'package:auryel/screens/onboarding/notification_onboarding_screen.dart';
import 'package:auryel/screens/onboarding/onboarding_activation_screen.dart';
import 'package:auryel/screens/onboarding/quiz_consent_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/state/meta_consent_controller.dart';
import 'package:auryel/widgets/advisors_carousel.dart';
import 'package:auryel/widgets/main_nav_shell.dart';

class _MemoryRepo implements OnboardingRepository {
  OnboardingRecord? saved;
  @override
  Future<OnboardingRecord?> load() async => saved;
  @override
  Future<void> save(OnboardingRecord record) async => saved = record;
  @override
  Future<void> clear() async => saved = null;
}

class _FakeNotifications implements AuryelNotificationService {
  _FakeNotifications(this.status);
  NotificationPermissionStatus status;
  int requests = 0;
  @override
  Future<void> initialize() async {}
  @override
  bool get isAvailable => true;
  @override
  Future<NotificationPermissionStatus> permissionStatus() async => status;
  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    requests++;
    return status = NotificationPermissionStatus.authorized;
  }

  @override
  Future<String?> currentToken() async => null;
  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
  @override
  Stream<NotificationPayload> get onMessageOpened => const Stream.empty();
  @override
  Stream<NotificationPayload> get onForegroundMessage => const Stream.empty();
  @override
  NotificationPayload? takeInitialPayload() => null;
  @override
  void dispose() {}
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

const _astro = QuizAnswers(
  mode: 'astro',
  theme: 'amour',
  subTheme: 'complique',
  mood: 2,
  expectation: 'claire',
);

Future<void> _tap(WidgetTester t, String key) async {
  await t.ensureVisible(find.byKey(Key(key)));
  await t.pumpAndSettle();
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

Widget _app(AuryelState state, Widget home) => AuryelStateScope(
  state: state,
  child: MaterialApp(home: home),
);

class _MetaEvents implements MetaEvents {
  bool consent = false;
  final List<String> logged = [];

  @override
  bool get isActive => consent;

  @override
  Future<void> setConsent(bool granted) async => consent = granted;

  @override
  Future<void> logOnboardingCompleted() async {
    if (consent) logged.add('onboarding_completed');
  }

  @override
  Future<void> logPaywallViewed() async {}

  @override
  Future<void> logSubscriptionStarted() async {}

  @override
  Future<void> logConsultationStarted() async {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => debugSetWellbeingMode(null));

  group('données du quiz', () {
    test('guide recommandé selon le sujet (spécialités des guides)', () {
      QuizAnswers a(String theme, [String? sub]) =>
          QuizAnswers(mode: 'astro', theme: theme, subTheme: sub);
      expect(recommendGuideKey(a('amour', 'couple')), 'selena');
      expect(recommendGuideKey(a('amour', 'complique')), 'luna');
      expect(recommendGuideKey(a('travail', 'cherche')), 'maia');
      expect(recommendGuideKey(a('travail', 'changer')), 'kael');
      expect(recommendGuideKey(a('argent', 'projet')), 'orion');
      expect(recommendGuideKey(a('famille', 'conflit')), 'raphael');
      expect(recommendGuideKey(a('moi', 'sens')), 'cassandre');
      expect(recommendGuideKey(a('moi', 'confiance')), 'kael');
      const wb = QuizAnswers(mode: 'wellbeing', theme: 'sommeil');
      expect(recommendGuideKey(wb), 'luna');
      // Toutes les clés existent.
      for (final theme in [...kQuizThemesAstro, ...kQuizThemesWellbeing]) {
        for (final sub in quizFollowUps(theme.id)) {
          final key = recommendGuideKey(a(theme.id, sub.id));
          expect(advisorByGuideKey(key), isNotNull, reason: theme.id);
        }
      }
    });

    test(
      'chaque sujet a sa question et ses amorces, sans écriture inclusive',
      () {
        final texts = <String>[];
        for (final (themes, mode) in [
          (kQuizThemesAstro, 'astro'),
          (kQuizThemesWellbeing, 'wellbeing'),
        ]) {
          for (final theme in themes) {
            texts.add(theme.label);
            texts.add(quizFollowUpTitle(theme.id));
            for (final sub in [null, ...quizFollowUps(theme.id)]) {
              final a = QuizAnswers(
                mode: mode,
                theme: theme.id,
                subTheme: sub?.id,
              );
              if (sub != null) texts.add(sub.label);
              final line = quizOpeningLine(a);
              expect(line, isNotNull, reason: '${theme.id}/${sub?.id}');
              texts.add(line!);
              final starters = quizStarters(a);
              expect(starters.length, greaterThanOrEqualTo(3));
              for (final s in starters) {
                texts
                  ..add(s.label)
                  ..add(s.prefill);
              }
            }
          }
        }
        for (final o in [
          ...kQuizMoods,
          ...kQuizExpectationsAstro,
          ...kQuizExpectationsWellbeing,
        ]) {
          texts.add(o.label);
        }
        texts.addAll(kZodiacRevealLines.values);
        for (final t in texts) {
          expect(t.contains('·'), isFalse, reason: t);
        }
      },
    );

    test('mode bien-être : jamais de signe ni de voyance', () {
      final wb = QuizAnswers(
        mode: 'wellbeing',
        theme: 'stress',
        subTheme: 'pensees',
        sign: 'Gémeaux',
      );
      final line = quizOpeningLine(wb, birthDate: DateTime(1995, 6, 12))!;
      expect(line, isNot(contains('Gémeaux')));
      expect(wb.toServerPayload()['sign'], isNull);
      for (final o in kQuizThemesWellbeing) {
        expect([
          'amour',
          'argent',
          'travail',
          'famille',
          'moi',
        ], isNot(contains(o.id)));
      }
    });

    test('mode astro : le signe est cité brièvement, humeur basse prise en '
        'compte', () {
      final line = quizOpeningLine(_astro, birthDate: DateTime(1995, 6, 12))!;
      expect(line, startsWith('Ce n’est pas facile en ce moment, je le sens.'));
      expect(
        line,
        contains('Gémeaux… tu m’as dit que c’est compliqué en amour'),
      );
    });

    test('sérialisation + corps envoyé au serveur', () {
      final a = _astro.copyWith(
        recommendedGuide: 'luna',
        chosenGuide: 'luna',
        sign: 'Gémeaux',
        answeredAt: DateTime.utc(2026, 10, 22, 19),
      );
      final back = QuizAnswers.fromJson(
        jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>,
      );
      expect(back.toJson(), a.toJson());
      final record = OnboardingRecord.fromJson(
        jsonDecode(
          jsonEncode(
            OnboardingRecord.empty.toJson()..['quizAnswers'] = a.toJson(),
          ),
        ) as Map<String, dynamic>,
      );
      expect(record.quizAnswers?.theme, 'amour');
      expect(a.toServerPayload(), {
        'version': 1,
        'mode': 'astro',
        'theme': 'amour',
        'theme_label': 'Amour',
        'sub_theme': 'complique',
        'sub_theme_label': 'C’est compliqué',
        'mood': 2,
        'mood_label': 'Bof',
        'expectation': 'claire',
        'expectation_label': 'Une réponse claire',
        'recommended_guide': 'luna',
        'chosen_guide': 'luna',
        'sign': 'Gémeaux',
        'answered_at': '2026-10-22T19:00:00.000Z',
        'summary_fr':
            'Sujet : Amour (c’est compliqué). Humeur : bof (2/5). '
            'Attente : une réponse claire.',
      });
    });

    test('1re bulle : salutation + phrase du guide + question du sujet', () {
      final luna = advisorByGuideKey('luna')!;
      final lines = ConsultationIntroStore.introLines(
        luna,
        DateTime(1995, 6, 12),
        firstName: 'Natha',
        now: DateTime.utc(2026, 10, 22, 19),
        quiz: _astro,
      );
      expect(lines, hasLength(1));
      expect(lines.single, startsWith('Bonsoir Natha. C’est Luna.'));
      expect(
        lines.single,
        contains('tu m’as dit que c’est compliqué en amour'),
      );
      // Arrivée WhatsApp : le fil WhatsApp prime, pas la question du quiz.
      final wa = ConsultationIntroStore.introLines(
        luna,
        DateTime(1995, 6, 12),
        firstName: 'Natha',
        now: DateTime.utc(2026, 10, 22, 19),
        quiz: _astro,
        fromWhatsapp: true,
        whatsappThemeLabel: 'l’amour',
      );
      expect(wa.single, isNot(contains('compliqué')));
    });
  });

  group('envoi au serveur', () {
    test(
      'POST /api/app/onboarding-answers, une seule fois ; 404 ignoré',
      () async {
        final posts = <Map<String, dynamic>>[];
        var status = 404;
        final client = ApiClient(
          httpClient: MockClient((req) async {
            if (req.url.path == '/api/app/onboarding-answers') {
              posts.add(jsonDecode(req.body) as Map<String, dynamic>);
              expect(req.headers['authorization'], 'Bearer tok');
              return _json({'ok': status == 200}, status);
            }
            return _json({}, 404);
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
        final answers = _astro.copyWith(answeredAt: DateTime(2026, 10, 22));
        // Route absente (serveur pas encore déployé) : rien de bloquant.
        await QuizAnswersSync.sendIfNeeded(
          answers: answers,
          send: auth.sendOnboardingAnswers,
        );
        expect(posts, hasLength(1));
        expect(posts.single['theme'], 'amour');
        status = 200;
        await QuizAnswersSync.sendIfNeeded(
          answers: answers,
          send: auth.sendOnboardingAnswers,
        );
        await QuizAnswersSync.sendIfNeeded(
          answers: answers,
          send: auth.sendOnboardingAnswers,
        );
        expect(posts, hasLength(2), reason: 'renvoyé après 404, puis plus');
        auth.dispose();
      },
    );
  });

  group('écrans du quiz', () {
    testWidgets('parcours astro : signe, sujet, guide, accord + 18 ans, '
        'puis compte', (t) async {
      final state = AuryelState(repository: _MemoryRepo());
      await t.pumpWidget(
        _app(state, const DiscoveryQuizScreen(wellbeing: false)),
      );
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('quiz-first-name')), 'Natha');
      await t.pump();
      await t.tap(find.byKey(const Key('gender-Femme')));
      await _tap(t, 'quiz-name-continue');

      // 18+ : une date de mineur bloque, rien n'est écrit.
      final minorYear = DateTime.now().year - 12;
      await t.enterText(
        find.byKey(const Key('quiz-birth-date')),
        '01/01/$minorYear',
      );
      await t.pump();
      expect(find.byKey(const Key('quiz-minor')), findsOneWidget);
      await _tap(t, 'quiz-birth-continue');
      expect(state.birthDate, isNull);
      await t.enterText(find.byKey(const Key('quiz-birth-date')), '12/06/1995');
      await t.pump();
      await _tap(t, 'quiz-birth-continue');
      expect(state.firstName, 'Natha');
      expect(state.birthDate, DateTime(1995, 6, 12));

      // Révélation du signe.
      expect(find.text('Gémeaux'), findsOneWidget);
      await _tap(t, 'quiz-sign-continue');

      await _tap(t, 'quiz-theme-amour');
      expect(find.text('En amour, en ce moment…'), findsOneWidget);
      await _tap(t, 'quiz-sub-complique');
      await _tap(t, 'quiz-mood-2');
      await _tap(t, 'quiz-expect-claire');

      // Recherche (animée) puis guide recommandé.
      await t.pumpAndSettle();
      expect(find.byKey(const Key('quiz-guide-name')), findsOneWidget);
      expect(find.text('Luna'), findsOneWidget);
      await _tap(t, 'quiz-guide-continue');

      // Accord IA + 18 ans : bouton actif seulement avec les deux cases.
      expect(find.byType(QuizConsentScreen), findsOneWidget);
      expect(
        find.text(
          'Une partie de nos échanges est gérée par une intelligence '
          'artificielle.',
        ),
        findsOneWidget,
      );
      await _tap(t, 'quiz-consent-accept');
      expect(find.byType(QuizConsentScreen), findsOneWidget);
      await _tap(t, 'quiz-consent-adult');
      await _tap(t, 'quiz-consent-accept');
      expect(find.byType(QuizConsentScreen), findsOneWidget);
      await _tap(t, 'quiz-consent-ai');
      await _tap(t, 'quiz-consent-accept');

      // Compte : le guide est déjà connu et nommé.
      expect(find.byType(AccountCreationScreen), findsOneWidget);
      expect(find.text('Crée ton espace pour retrouver Luna.'), findsOneWidget);
      expect(state.selectedAdvisor, 'Luna');
      expect(state.guideRevealed, isTrue);
      final saved = state.quizAnswers!;
      expect(saved.theme, 'amour');
      expect(saved.subTheme, 'complique');
      expect(saved.mood, 2);
      expect(saved.expectation, 'claire');
      expect(saved.chosenGuide, 'luna');
      expect(saved.sign, 'Gémeaux');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('profile_genre'), 'f');
      expect(prefs.getInt('ai_consent.accepted_version'), 1);
    });

    testWidgets('mode bien-être : pas de signe, thèmes bien-être', (t) async {
      debugSetWellbeingMode(true);
      final state = AuryelState(repository: _MemoryRepo());
      await t.pumpWidget(_app(state, const DiscoveryQuizScreen()));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('quiz-first-name')), 'Natha');
      await t.pump();
      await _tap(t, 'quiz-name-continue');
      await t.enterText(find.byKey(const Key('quiz-birth-date')), '12/06/1995');
      await t.pump();
      await _tap(t, 'quiz-birth-continue');
      // Directement le sujet : aucune révélation de signe.
      expect(find.byKey(const Key('quiz-sign-name')), findsNothing);
      expect(find.text('Gémeaux'), findsNothing);
      expect(find.byKey(const Key('quiz-theme-amour')), findsNothing);
      await _tap(t, 'quiz-theme-sommeil');
      await _tap(t, 'quiz-sub-reveils');
      await _tap(t, 'quiz-skip'); // humeur passée
      await _tap(t, 'quiz-expect-dormir');
      await t.pumpAndSettle();
      expect(find.text('Luna'), findsOneWidget);
      await _tap(t, 'quiz-guide-continue');
      expect(state.quizAnswers?.mode, 'wellbeing');
      expect(state.quizAnswers?.sign, isNull);
      expect(state.quizAnswers?.mood, isNull);
    });

    testWidgets('roulette : un appui saute à la fin ; animations réduites '
        '-> révélation directe', (t) async {
      Widget quiz() => const DiscoveryQuizScreen(
        wellbeing: false,
        initialStep: QuizStep.guide,
        initialAnswers: _astro,
      );
      final state = AuryelState(repository: _MemoryRepo());
      await t.pumpWidget(_app(state, quiz()));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('On cherche ton guide…'), findsOneWidget);
      expect(find.byKey(const Key('quiz-guide-name')), findsNothing);
      await t.tap(find.byKey(const Key('quiz-guide-roulette')));
      await t.pump();
      expect(find.byKey(const Key('quiz-guide-name')), findsOneWidget);
      expect(find.text('Continuer avec Luna'), findsOneWidget);
      expect(find.text('Découvrir les autres guides'), findsOneWidget);

      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: _app(AuryelState(repository: _MemoryRepo()), quiz()),
        ),
      );
      await t.pump();
      expect(find.byKey(const Key('quiz-guide-name')), findsOneWidget);
      expect(find.text('On cherche ton guide…'), findsNothing);
      await t.pumpAndSettle();
    });

    testWidgets(
      '« Découvrir les autres guides » : choix direct dans la liste',
      (t) async {
        final state = AuryelState(
          repository: _MemoryRepo(),
          initial: OnboardingRecord(
            userId: null,
            selectedAdvisor: null,
            firstName: 'Natha',
            birthDate: DateTime(1995, 6, 12),
            portraitData: null,
            portraitFeedback: null,
            onboardingCompleted: false,
          ),
        );
        await t.pumpWidget(
          _app(
            state,
            const DiscoveryQuizScreen(
              wellbeing: false,
              initialStep: QuizStep.guide,
              initialAnswers: _astro,
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Luna'), findsOneWidget);
        await _tap(t, 'quiz-guide-other');
        expect(find.byType(AdvisorChooserScreen), findsOneWidget);
        expect(find.text('Choisir un autre guide'), findsOneWidget);
        await t.scrollUntilVisible(
          find.text('Orion'),
          200,
          scrollable: find.descendant(
            of: find.byType(AdvisorChooserScreen),
            matching: find.byType(Scrollable),
          ),
        );
        await t.tap(find.text('Orion'));
        await t.pumpAndSettle();
        expect(find.byType(AdvisorChooserScreen), findsNothing);
        expect(find.text('Continuer avec Orion'), findsOneWidget);
        expect(find.text('TON CHOIX'), findsOneWidget);
      },
    );
  });

  group('activations', () {
    testWidgets('notifications puis widget puis offres, toujours « Plus '
        'tard »', (t) async {
      final service = _FakeNotifications(
        NotificationPermissionStatus.notDetermined,
      );
      var finished = false;
      final state = AuryelState(repository: _MemoryRepo());
      await t.pumpWidget(
        _app(
          state,
          OnboardingActivationScreen(
            advisor: advisorByGuideKey('selena')!,
            steps: const [
              ActivationStep.notifications,
              ActivationStep.widget,
              ActivationStep.offers,
            ],
            notificationsOverride: service,
            canPinOverride: false,
            onFinished: () => finished = true,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text(
          'Séléna t’écrira chaque matin ta pensée du jour, et te préviendra '
          'quand elle a un message pour toi.',
        ),
        findsOneWidget,
      );
      await _tap(t, 'activation-notifications-enable');
      expect(service.requests, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(NotificationOnboardingScreen.shownPrefsKey), isTrue);

      expect(find.text('Ta pensée du jour, sans ouvrir l’app'), findsOneWidget);
      await _tap(t, 'activation-later');
      expect(prefs.getBool('widget_prompt_shown'), isTrue);

      expect(
        find.text('Recevoir les surprises et cadeaux de Séléna ?'),
        findsOneWidget,
      );
      await _tap(t, 'activation-offers-no');
      expect(finished, isTrue);
    });

    testWidgets('accord Meta posé avant la 1re discussion (régression)', (
      t,
    ) async {
      final events = _MetaEvents();
      final controller = MetaConsentController(events: events);
      var finished = false;
      await t.pumpWidget(
        AnalyticsScope(
          events: events,
          controller: controller,
          child: _app(
            AuryelState(repository: _MemoryRepo()),
            OnboardingActivationScreen(
              advisor: advisorByGuideKey('selena')!,
              steps: const [ActivationStep.offers],
              canPinOverride: false,
              onFinished: () => finished = true,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Non merci'));
      await t.pumpAndSettle();
      expect(finished, isFalse);
      expect(find.byType(MetaConsentOnboardingScreen), findsOneWidget);
      await t.tap(find.text('Oui, avec plaisir'));
      await t.pumpAndSettle();
      expect(finished, isTrue);
      expect(controller.granted, isTrue);
      expect(events.logged, ['onboarding_completed']);
    });

    testWidgets(
      'Réveil : heure par défaut 07:00, « Plus tard » ne règle rien',
      (t) async {
        var finished = false;
        await t.pumpWidget(
          _app(
            AuryelState(repository: _MemoryRepo()),
            OnboardingActivationScreen(
              advisor: advisorByGuideKey('orion')!,
              steps: const [ActivationStep.wake],
              canPinOverride: false,
              onFinished: () => finished = true,
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Veux-tu que Orion te réveille ?'), findsOneWidget);
        expect(find.text('Me réveiller à 07:00'), findsOneWidget);
        await _tap(t, 'activation-later');
        expect(finished, isTrue);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('auryel.wake_alarm.enabled'), isNull);
      },
    );
  });

  testWidgets('1re discussion : bulle sur le sujet du quiz et amorces '
      'adaptées (pré-remplies, jamais envoyées)', (t) async {
    var userMessages = 0;
    final client = ApiClient(
      httpClient: MockClient((request) async {
        switch (request.url.path) {
          case '/api/account':
            return _json({'user_id': 'user-luna', 'email': 't@e.com'});
          case '/api/consultation/list':
            return _json({'consultations': <dynamic>[]});
          case '/api/consultation/open':
            return _json({
              'consultation': {
                'id': 'thread-luna',
                'advisor_id': 'luna',
                'started_at': '2026-10-01T10:00:00Z',
                'expires_at': '2026-10-01T12:00:00Z',
                'credit_source': 'time',
                'opened_now': true,
              },
            });
          case '/api/consultation/messages':
            return _json({
              'consultation_id': 'thread-luna',
              'messages': <dynamic>[],
            });
          case '/api/consultation/message':
            userMessages++;
            return _json({});
          case '/api/consultation/state':
            return _json({'consultation': null, 'quota': null});
          default:
            return _json({}, 404);
        }
      }),
      baseUrl: 'http://test.local',
    );
    final auth = AuthController(
      repository: AuthRepository(
        api: AuthApi(client),
        tokenStore: InMemoryTokenStore('token'),
      ),
      profileApi: ProfileApi(client),
      consultationApi: ConsultationApi(client),
      tirageApi: TirageApi(client),
    );
    final controller = ConsultationController(
      api: auth.consultationApi,
      auth: auth,
    );
    addTearDown(() {
      controller.dispose();
      auth.dispose();
    });
    await auth.restore();
    await t.pumpWidget(
      AuthScope(
        controller: auth,
        child: ConsultationScope(
          controller: controller,
          child: AuryelStateScope(
            state: AuryelState(
              repository: LocalOnboardingRepository(),
              initial: OnboardingRecord(
                userId: 'user-luna',
                selectedAdvisor: 'Luna',
                firstName: 'Natha',
                birthDate: DateTime(1995, 6, 12),
                portraitData: null,
                portraitFeedback: null,
                onboardingCompleted: true,
                quizAnswers: _astro.copyWith(chosenGuide: 'luna'),
              ),
            ),
            child: const MaterialApp(
              home: MainNavShell(
                initialTabIndex: kTabConsultation,
                initialConsultationAdvisorId: 'luna',
                initialConsultationOnboardingEntry: true,
                initialConsultationPlayIntroAudio: false,
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(
      find.textContaining('tu m’as dit que c’est compliqué en amour'),
      findsOneWidget,
    );
    expect(find.textContaining('C’est Luna.'), findsOneWidget);
    expect(find.byKey(const Key('chat-first-starters')), findsNothing);
    expect(userMessages, 0);
  });
}
