// Accueil 24/10/2026 : tout tient sans défiler (bouton du guide ET
// « Partager la pensée » au-dessus des onglets), avec la pensée la plus
// longue du pack, sur iPhone 15/16 (390 × 844), iPhone Pro Max / Plus
// (440 × 956), Android 360 × 800 et web 390 × 844.
import 'dart:convert';

import 'package:flutter/material.dart';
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
            'preview': 'x',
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
    return http.Response('{}', 404);
  });
}

ConsultationController _cons(ApiClient client, AuthController auth) {
  final c = ConsultationController(api: ConsultationApi(client), auth: auth);
  c.updateFromMessageResponse(
    ConsultationMessageResponse.fromJson({
      'reply': 'x',
      'consultation': null,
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

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // (mode Bien-être, écran, barre d'état, zone basse) : iPhone 16 Pro Max
  // / Plus, iPhone 15 / 16, Android 360 × 800, web 390 × 844.
  // Version Android / web : mêmes écrans (l'iPhone y affiche aussi ciel du
  // jour + oui / non).
  final cases = <(bool, Size, double, double)>[
    (false, const Size(440, 956), 59, 34),
    (false, const Size(390, 844), 47, 34),
    (false, const Size(360, 800), 24, 16),
    (false, const Size(390, 844), 24, 16),
  ];
  for (final state in const ['unread', 'none']) {
    for (final (wellbeing, size, top, bottom) in cases) {
      final where =
          '${top > 40 ? 'iPhone' : 'Android'} '
          '${size.width.toInt()}×${size.height.toInt()} ($state)';
      testWidgets('sans défiler : « Partager la pensée » et le bouton du guide '
          'visibles, pensée la plus longue — $where', (t) async {
        await t.runAsync(_loadFonts);
        debugSetWellbeingMode(wellbeing);
        addTearDown(() => debugSetWellbeingMode(null));
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        addTearDown(t.view.reset);
        StreakSync.instance.view.value = const StreakView(
          current: 4,
          best: 7,
          activeToday: true,
          fromServer: true,
        );
        // La pensée la plus longue du pack de 100.
        final pack = await t.runAsync(() async {
          final raw = await rootBundle.loadString(
            DailyThoughtRepository.assetPath,
          );
          return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
        });
        final longest = pack!
            .map((e) => e['phrase'] as String)
            .reduce((a, b) => a.length >= b.length ? a : b);
        expect(longest.length, greaterThan(80));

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
              phrase: longest,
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
                    home: MediaQuery(
                      data: MediaQueryData(
                        size: size,
                        padding: EdgeInsets.only(top: top, bottom: bottom),
                      ),
                      child: Scaffold(
                        body: HomeScreen(
                          thoughtRepository: thoughts,
                          skyLoader: sky,
                        ),
                        bottomNavigationBar: _FakeTabBar(bottom: bottom),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        for (var i = 0; i < 6; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
          await t.pump(const Duration(milliseconds: 100));
        }
        await t.pump(const Duration(seconds: 1));
        expect(t.takeException(), isNull, reason: where);

        // Zone visible : sous la barre d'état, au-dessus des onglets.
        final visibleTop = top;
        final visibleBottom = size.height - 66 - bottom;
        for (final key in const [
          'home-thought-share-button',
          'home-guide-consultation-cta',
        ]) {
          final f = find.byKey(Key(key));
          expect(f, findsOneWidget, reason: '$key — $where');
          final r = t.getRect(f);
          expect(
            r.top >= visibleTop && r.bottom <= visibleBottom,
            isTrue,
            reason:
                '$key hors écran ($r, visible $visibleTop–'
                '$visibleBottom) — $where',
          );
        }
        // La pensée est entière (jamais d'ellipse) et visible.
        final phrase = find.byKey(const Key('home-thought-phrase'));
        expect(t.widget<Text>(phrase).data, longest);
        expect(t.getRect(phrase).bottom, lessThan(visibleBottom));
        // Énergie du jour reste sur l'accueil iPhone ; plus de séance.
        expect(
          find.byKey(const Key('home-energy-tile')),
          wellbeing ? findsOneWidget : findsNothing,
        );
        expect(find.byKey(const Key('home-today-session')), findsNothing);

        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 5));
      });
    }
  }
}
