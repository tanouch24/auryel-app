// Captures des écrans « consultation » (01/11/2026) : accueil, onglet
// Consulter, fiche guide, discussion. Lancer :
//   flutter test --update-goldens tool/captures/consultation_captures_test.dart
// Images écrites dans docs/design/consultation/.
// (Base reprise de test/home_no_scroll_test.dart) (bouton du guide ET
// « Partager la pensée » au-dessus des onglets), avec la pensée la plus
// longue du pack, sur iPhone 15/16 (390 × 844), iPhone Pro Max / Plus
// (440 × 956), Android 360 × 800 et web 390 × 844.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/config/app_mode.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/api/unread_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/consultation.dart';
import 'package:auryel/data/daily_thought.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/streak_sync.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/home_screen.dart';
import 'package:auryel/screens/consultation_screen.dart';
import 'package:auryel/screens/advisor_detail_screen.dart';
import 'package:auryel/screens/chat_screen.dart';
import 'package:auryel/screens/journal_screen.dart';
import 'package:auryel/widgets/session_end_sheet.dart';
import 'package:auryel/widgets/advisors_carousel.dart';
import 'package:auryel/widgets/main_nav_shell.dart' show AuryelTabBar;
import 'package:auryel/widgets/main_nav_scope.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/state/unread_controller.dart';

/// Polices de l'app (déclarées dans pubspec) : mesures proches du réel.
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
  await fam('packages/phosphor_icons/PhosphorThin', ['${ph}Phosphor-Thin.ttf']);
  await fam('CormorantGaramond', [
    'fonts/CormorantGaramond/CormorantGaramond-Variable.ttf',
    'fonts/CormorantGaramond/CormorantGaramond-Italic-Variable.ttf',
  ]);
}

/// none : aucune discussion ; unread : le guide a écrit (non lu) ;
/// read : dernier message de l'utilisatrice, rien de non lu.
http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

MockClient _client(String state) {
  final now = DateTime.now().toUtc();
  return MockClient((req) async {
    final p = req.url.path;
    if (p == '/api/consultation/list') {
      if (state == 'none') return _json({'consultations': []});
      return _json({
        'consultations': [
          {
            'id': '11111111-1111-1111-1111-111111111111',
            'advisor_id': 'selena',
            'started_at': now
                .subtract(const Duration(days: 3))
                .toIso8601String(),
            'last_activity_at': now
                .subtract(const Duration(minutes: 5))
                .toIso8601String(),
            'window_active': false,
            'preview': 'Je repensais à ce que tu m’as dit sur Julien…',
          },
        ],
      });
    }
    if (p == '/api/consultation/messages') {
      final msgs = [
        {
          'role': 'user',
          'content':
              'Je ne sais plus quoi penser de Julien, il ne répond plus.',
          'timestamp': now.subtract(const Duration(days: 2)).toIso8601String(),
        },
        {
          'role': 'assistant',
          'content': 'Je repensais à ce que tu m’as dit sur Julien. Son silence ressemble moins à un retrait qu’à une hésitation : il cherche ses mots. Laisse-lui encore deux ou trois jours avant de relancer.',
          'timestamp': now
              .subtract(const Duration(minutes: 5))
              .toIso8601String(),
        },
        if (state == 'read')
          {
            'role': 'user',
            'content': 'Merci, ça me rassure. Je vais attendre la fin de la semaine et je te dis.',
            'timestamp': now
                .subtract(const Duration(minutes: 2))
                .toIso8601String(),
          },
      ];
      return _json({
        'consultation_id': '11111111-1111-1111-1111-111111111111',
        'messages': msgs,
      });
    }
    if (p == '/api/app/unread') {
      return _json({
        'counts': {'consultation': state == 'unread' ? 1 : 0, 'wellbeing': 0},
      });
    }
    if (p == '/api/consultation/recap') {
      return _json({
        'recap': {
          'id': 'r-today',
          'consultation_id': '11111111-1111-1111-1111-111111111111',
          'advisor_id': 'selena',
          'day': '2026-11-01',
          'points': [
            'Le silence de Julien vient de son hésitation, pas d’un rejet.',
            'Laisse-lui jusqu’à jeudi avant de lui écrire.',
            'Un message court et léger, sans reproche.',
          ],
          'created_at': now.toIso8601String(),
          'outcome': null,
        },
      });
    }
    if (p == '/api/consultation/journal') {
      return _json({
        'entries': [
          {
            'id': 'r-today',
            'consultation_id': '11111111-1111-1111-1111-111111111111',
            'advisor_id': 'selena',
            'day': '2026-11-01',
            'points': [
              'Le silence de Julien vient de son hésitation, pas d’un rejet.',
              'Laisse-lui jusqu’à jeudi avant de lui écrire.',
            ],
            'outcome': null,
          },
          {
            'id': 'r-old',
            'consultation_id': '22222222-2222-2222-2222-222222222222',
            'advisor_id': 'maia',
            'day': '2026-10-24',
            'points': [
              'L’entretien de mardi se jouera sur ta façon de parler de ton '
                  'expérience.',
              'Une réponse arrive avant la fin du mois.',
            ],
            'outcome': 'yes',
          },
        ],
      });
    }
    return http.Response('{}', 404);
  });
}

ConsultationController _cons(ApiClient client, AuthController auth) {
  final c = ConsultationController(api: ConsultationApi(client), auth: auth);
  c.updateFromMessageResponse(
    ConsultationMessageResponse.fromJson({
      'reply': 'x',
      'consultation': {
        'id': '11111111-1111-1111-1111-111111111111',
        'advisor_id': 'selena',
        'started_at': '2026-10-29T10:00:00Z',
        'expires_at': null,
        'seconds_remaining': 1080,
        'credit_source': 'first_free',
      },
      'time': {
        'first_free_remaining_seconds': 1080,
        'premium_remaining_seconds': 0,
        'earned_remaining_seconds': 0,
        'purchased_remaining_seconds': 0,
        'total_remaining_seconds': 1080,
        'window_active': false,
        'window_expires_at': null,
      },
      'quota': {
        'is_premium': false,
        'monthly_limit': 8,
        'monthly_used': 0,
        'monthly_remaining': 8,
        'earned_available': 0,
        'first_free_available': false,
        'period_start': '2026-10-01T00:00:00Z',
        'period_end': '2026-11-01T00:00:00Z',
      },
    }),
  );
  return c;
}

/// Barre d'onglets factice : même hauteur que la vraie (66 + zone basse).
class _FakeTabBar extends StatelessWidget {
  const _FakeTabBar({required this.bottom});
  final double bottom;
  @override
  Widget build(BuildContext context) => SizedBox(height: 66 + bottom);
}

Future<void> _precacheImages(WidgetTester t) async {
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

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.pump(const Duration(seconds: 1));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Lecteur du vocal de la fiche : aucun plugin audio en test.
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in const [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
    ]) {
      m.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
    }
    m.setMockStreamHandler(
      const EventChannel('xyz.luan/audioplayers.global/events'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  });

  // (nom, écran, barre d'état, zone basse)
  final sizes = <(String, Size, double, double)>[
    ('iphone_390x844', const Size(390, 844), 47, 34),
    ('android_360x800', const Size(360, 800), 24, 16),
  ];

  for (final (sizeName, size, top, bottom) in sizes) {
    for (final screen in const [
      'accueil_message',
      'accueil_premier',
      'consulter',
      'fiche_luna',
      'discussion',
      'fin_de_seance',
      'journal',
    ]) {
      testWidgets('capture $screen — $sizeName', (t) async {
        await t.runAsync(_loadFonts);
        // Le lecteur du vocal ouvre un canal d'événements par lecteur (nom
        // aléatoire) : sans plugin en test, on ignore cette seule erreur.
        final previous = FlutterError.onError;
        FlutterError.onError = (d) {
          if (d.exception is MissingPluginException) return;
          previous?.call(d);
        };
        addTearDown(() => FlutterError.onError = previous);
        debugSetWellbeingMode(false);
        addTearDown(() => debugSetWellbeingMode(null));
        t.view.devicePixelRatio = 3;
        t.view.physicalSize = size * 3;
        addTearDown(t.view.reset);
        StreakSync.instance.view.value = const StreakView(
          current: 4,
          best: 7,
          activeToday: true,
          fromServer: true,
        );
        final state = screen == 'accueil_premier' ? 'none' : 'unread';
        final client = ApiClient(
          httpClient: _client(state),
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
        final unread = UnreadController(
          api: UnreadApi(client),
          tokenProvider: () async => 'tok',
        );
        await t.runAsync(unread.refresh);
        final profile = AuryelState(
          repository: LocalOnboardingRepository(),
          initial: OnboardingRecord(
            userId: 'u',
            selectedAdvisor: 'Séléna',
            firstName: 'Camille',
            birthDate: DateTime(1994, 3, 12),
            portraitData: 'x',
            portraitFeedback: 'y',
            onboardingCompleted: true,
          ),
        );
        final thoughts = DailyThoughtRepository(
          seed: [
            DailyThought(
              id: 1,
              publishDate: DateTime(2026, 9, 4),
              phrase:
                  'Ce qui t’a réveillé intérieurement ne te laissera '
                  'peut-être plus revenir exactement comme avant.',
              interpretation: 'y',
              imageAsset: 'assets/pensees/publications/01_2026-09-04.webp',
            ),
          ],
        );
        Future<SkyToday?> sky() async => const SkyToday(
          sign: 'Poissons',
          horoscope: 'Une parole attendue arrive enfin : accueille-la sans te presser.',
          moonFraction: 0.42,
        );
        final consultation = _cons(client, auth);
        addTearDown(consultation.dispose);
        await t.runAsync(consultation.refreshConsultations);

        final selena = advisorByName('Séléna');
        final luna = advisorByName('Luna');
        final tab = switch (screen) {
          'consulter' => 2,
          _ => 0,
        };
        final Widget page = switch (screen) {
          'consulter' => const ConsultationScreen(),
          'fiche_luna' => AdvisorDetailScreen(
            advisor: luna,
            selectedAdvisorName: 'Séléna',
          ),
          'journal' => const JournalScreen(),
          'fin_de_seance' => _EndSheetHost(advisor: selena),
          'discussion' => ChatScreen(
            advisor: selena,
            consultationId: '11111111-1111-1111-1111-111111111111',
            playIntroAudio: false,
          ),
          _ => HomeScreen(thoughtRepository: thoughts, skyLoader: sky),
        };
        final withTabs = screen.startsWith('accueil') || screen == 'consulter';
        await t.pumpWidget(
          AuthScope(
            controller: auth,
            child: UnreadScope(
              controller: unread,
              child: ConsultationScope(
                controller: consultation,
                child: AuryelStateScope(
                  state: profile,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    // MediaQuery + zone capturée autour du Navigator : les
                    // feuilles du bas sont dans l'image.
                    builder: (context, child) => MediaQuery(
                      data: MediaQueryData(
                        size: size,
                        devicePixelRatio: 3,
                        padding: EdgeInsets.only(top: top, bottom: bottom),
                        viewPadding: EdgeInsets.only(top: top, bottom: bottom),
                      ),
                      child: RepaintBoundary(
                        key: const Key('capture-root'),
                        child: child!,
                      ),
                    ),
                    home: MainNavScope(
                      goToTab: (_) {},
                      currentIndex: tab,
                      child: Scaffold(
                        body: page,
                        bottomNavigationBar: withTabs
                            ? AuryelTabBar(
                                currentIndex: tab,
                                onTap: (_) {},
                                consultationUnread: 1,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await _settle(t);
        await _precacheImages(t);
        await _settle(t);
        await _precacheImages(t);
        await expectLater(
          find.byKey(const Key('capture-root')),
          matchesGoldenFile(
            '../../docs/design/consultation/${screen}_$sizeName.png',
          ),
        );
        // Version haute définition (×3) pour le site et les stores.
        final boundary = t.renderObject<RenderRepaintBoundary>(
          find.byKey(const Key('capture-root')),
        );
        await t.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 3);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('docs/design/consultation/hd/${screen}_$sizeName.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(bytes!.buffer.asUint8List());
        });
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 5));
      });
    }
  }
}

/// Ouvre la feuille de fin de séance au-dessus de la discussion.
class _EndSheetHost extends StatefulWidget {
  const _EndSheetHost({required this.advisor});

  final AdvisorInfo advisor;

  @override
  State<_EndSheetHost> createState() => _EndSheetHostState();
}

class _EndSheetHostState extends State<_EndSheetHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SessionEndSheet.show(
        context,
        advisor: widget.advisor,
        consultationId: '11111111-1111-1111-1111-111111111111',
      );
    });
  }

  @override
  Widget build(BuildContext context) => ChatScreen(
    advisor: widget.advisor,
    consultationId: '11111111-1111-1111-1111-111111111111',
    playIntroAudio: false,
  );
}
