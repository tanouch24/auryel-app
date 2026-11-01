// Aperçu web des écrans « consultation » avec des données fictives (aucun
// appel au serveur, aucun compte) : accueil, Explorer, Consulter, fiche
// guide, discussion, rendus par le vrai moteur web.
//   flutter build web -t tool/web_preview/main.dart \
//     --output build/web_preview
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/rewards_api.dart' show SkyToday;
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/api/unread_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/consultation.dart';
import 'package:auryel/data/daily_thought.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/streak_sync.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/consultation_screen.dart';
import 'package:auryel/screens/explorer_screen.dart';
import 'package:auryel/screens/home_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/state/unread_controller.dart';
import 'package:auryel/theme/auryel_theme.dart';
import 'package:auryel/widgets/main_nav_scope.dart';
import 'package:auryel/widgets/main_nav_shell.dart' show AuryelTabBar;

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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  StreakSync.instance.view.value = const StreakView(
    current: 4,
    best: 7,
    activeToday: true,
    fromServer: true,
  );
  final client = ApiClient(
    httpClient: _client('unread'),
    baseUrl: 'http://apercu.local',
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
  await unread.refresh();
  final consultation = _cons(client, auth);
  await consultation.refreshConsultations();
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
  runApp(
    AuthScope(
      controller: auth,
      child: UnreadScope(
        controller: unread,
        child: ConsultationScope(
          controller: consultation,
          child: AuryelStateScope(
            state: profile,
            child: MaterialApp(
              title: 'Auryel — aperçu',
              debugShowCheckedModeBanner: false,
              theme: ThemeData.dark().copyWith(
                scaffoldBackgroundColor: AuryelColors.backgroundDeep,
              ),
              home: const _PreviewShell(),
            ),
          ),
        ),
      ),
    ),
  );
}

class _PreviewShell extends StatefulWidget {
  const _PreviewShell();

  @override
  State<_PreviewShell> createState() => _PreviewShellState();
}

class _PreviewShellState extends State<_PreviewShell> {
  int _index = 0;

  static final _thoughts = DailyThoughtRepository(
    seed: [
      DailyThought(
        id: 1,
        publishDate: DateTime(2026, 9, 4),
        phrase:
            'Ce qui t’a réveillé intérieurement ne te laissera peut-être '
            'plus revenir exactement comme avant.',
        interpretation: 'y',
        imageAsset: 'assets/pensees/publications/01_2026-09-04.webp',
      ),
    ],
  );

  static Future<SkyToday?> _sky() async => const SkyToday(
    sign: 'Poissons',
    horoscope:
        'Une parole attendue arrive enfin : accueille-la sans te presser.',
    moonFraction: 0.42,
  );

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(thoughtRepository: _thoughts, skyLoader: _sky),
      const ExplorerScreen(),
      const ConsultationScreen(),
      const Center(child: Text('Tarifs (non inclus dans l’aperçu)')),
      const Center(child: Text('Profil (non inclus dans l’aperçu)')),
    ];
    return MainNavScope(
      goToTab: (i) => setState(() => _index = i),
      currentIndex: _index,
      child: Scaffold(
        body: IndexedStack(index: _index, children: screens),
        bottomNavigationBar: AuryelTabBar(
          currentIndex: _index,
          onTap: (i) => setState(() => _index = i),
          consultationUnread: 1,
        ),
      ),
    );
  }
}
