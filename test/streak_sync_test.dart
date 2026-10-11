import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/data/daily_streak.dart';
import 'package:auryel/data/streak_sync.dart';

// Série de jours unifiée côté serveur (11/10/2026).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = DateTime(2026, 10, 11, 9);
  late List<http.Request> calls;

  RewardsApi api(http.Response Function(http.Request) handler) {
    calls = [];
    return RewardsApi(
      ApiClient(
        httpClient: MockClient((req) async {
          calls.add(req);
          return handler(req);
        }),
        baseUrl: 'http://test.local',
      ),
    );
  }

  http.Response ok(Map<String, dynamic> body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json'},
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StreakSync.instance.resetForTest();
  });

  test('lecture du modèle serveur', () {
    final s = StreakStatus.fromJson({
      'current': 4,
      'best': 9,
      'active_today': true,
      'last_active_date': '2026-10-11',
      'today': '2026-10-11',
    });
    expect((s.current, s.best, s.activeToday), (4, 9, true));
  });

  test('refresh affiche la série serveur', () async {
    StreakSync.instance.configure(
      api: api((_) => ok({'current': 3, 'best': 7, 'active_today': false})),
      token: () async => 'tok',
      clock: () => day,
    );
    final v = await StreakSync.instance.refresh();
    expect((v.current, v.best, v.fromServer), (3, 7, true));
    expect(calls.single.url.path, '/api/app/streak');
    expect(StreakSync.instance.view.value, v);
  });

  test(
    'action : POST une fois par jour, avec reprise de la série locale',
    () async {
      SharedPreferences.setMockInitialValues({
        'streak_last_day': '2026-10-10',
        'streak_count': 4,
      });
      StreakSync.instance.configure(
        api: api(
          (_) => ok({
            'current': 5,
            'best': 5,
            'active_today': true,
            'last_active_date': '2026-10-11',
          }),
        ),
        token: () async => 'tok',
        clock: () => day,
      );
      final v = await StreakSync.instance.record(StreakAction.sky);
      expect((v.current, v.fromServer), (5, true));
      final body = jsonDecode(calls.single.body) as Map<String, dynamic>;
      expect(body, {
        'action': 'sky',
        'local_streak': 5,
        'local_last_day': '2026-10-11',
      });
      await StreakSync.instance.record(StreakAction.chat);
      expect(calls, hasLength(1)); // déjà validé aujourd'hui
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('streak_srv_merged'), isTrue);
    },
  );

  test('après la reprise, plus de série locale envoyée', () async {
    SharedPreferences.setMockInitialValues({
      'streak_srv_merged': true,
      'streak_last_day': '2026-10-10',
      'streak_count': 4,
    });
    StreakSync.instance.configure(
      api: api((_) => ok({'current': 2, 'best': 2, 'active_today': true})),
      token: () async => 'tok',
      clock: () => day,
    );
    await StreakSync.instance.record(StreakAction.tirage);
    expect(jsonDecode(calls.single.body), {'action': 'tirage'});
  });

  test(
    'serveur injoignable : repli sur le cache puis la série locale',
    () async {
      SharedPreferences.setMockInitialValues({
        'streak_srv_current': 6,
        'streak_srv_best': 8,
        'streak_srv_last': '2026-10-10',
      });
      StreakSync.instance.configure(
        api: api((_) => http.Response('oops', 503)),
        token: () async => 'tok',
        clock: () => day,
      );
      final v = await StreakSync.instance.refresh();
      expect((v.current, v.best, v.fromServer), (6, 8, false));
      final r = await StreakSync.instance.record(StreakAction.thought);
      expect(r.activeToday, isTrue);
      expect(r.current, 6);
      expect(await DailyStreak.current(now: day), 1);
    },
  );

  test('sans session : série locale seulement, aucun appel', () async {
    StreakSync.instance.configure(
      api: api((_) => ok({})),
      token: () async => null,
      clock: () => day,
    );
    final v = await StreakSync.instance.record(StreakAction.explorer);
    expect((v.current, v.fromServer), (1, false));
    expect(calls, isEmpty);
  });

  test(
    'avant la reprise, on n\'affiche jamais moins que la série locale',
    () async {
      SharedPreferences.setMockInitialValues({
        'streak_last_day': '2026-10-10',
        'streak_count': 9,
      });
      StreakSync.instance.configure(
        api: api((_) => ok({'current': 0, 'best': 0, 'active_today': false})),
        token: () async => 'tok',
        clock: () => day,
      );
      final v = await StreakSync.instance.refresh();
      expect((v.current, v.best), (9, 9));
    },
  );

  // Le serveur compte les jours en Europe/Paris : le téléphone (ici réglé
  // en UTC) ne doit pas se fier à son propre jour une fois que le serveur a
  // donné le sien (`today`).
  group('jour du serveur (Europe/Paris)', () {
    test(
      'minuit à Paris passé, encore la veille au téléphone : nouvel envoi',
      () async {
        var now = DateTime.utc(2026, 10, 10, 21, 30); // Paris 23:30 le 10
        var serverToday = '2026-10-10';
        StreakSync.instance.configure(
          api: api(
            (_) => ok({
              'current': 1,
              'best': 1,
              'active_today': true,
              'today': serverToday,
            }),
          ),
          token: () async => 'tok',
          clock: () => now,
        );
        await StreakSync.instance.record(StreakAction.sky);
        now = DateTime.utc(2026, 10, 10, 22, 30); // Paris 00:30 le 11
        serverToday = '2026-10-11';
        await StreakSync.instance.record(StreakAction.chat);
        expect(calls, hasLength(2));
        // Même jour à Paris : pas de nouvel envoi.
        now = DateTime.utc(2026, 10, 11, 8);
        await StreakSync.instance.record(StreakAction.tirage);
        expect(calls, hasLength(2));
      },
    );

    test('reprise locale : envoyée avec le jour du serveur', () async {
      SharedPreferences.setMockInitialValues({
        'streak_last_day': '2026-10-09',
        'streak_count': 3,
      });
      final now = DateTime.utc(2026, 10, 10, 22, 30); // Paris : le 11
      StreakSync.instance.configure(
        api: api(
          (_) => ok({
            'current': 4,
            'best': 4,
            'active_today': false,
            'today': '2026-10-11',
          }),
        ),
        token: () async => 'tok',
        clock: () => now,
      );
      await StreakSync.instance.refresh();
      await StreakSync.instance.record(StreakAction.sky);
      final body = jsonDecode(calls.last.body) as Map<String, dynamic>;
      expect(body['local_last_day'], '2026-10-11');
    });

    test('jour serveur inconnu : repli sur le jour du téléphone', () async {
      var now = DateTime.utc(2026, 10, 10, 21, 30);
      StreakSync.instance.configure(
        api: api((_) => ok({'current': 1, 'best': 1, 'active_today': true})),
        token: () async => 'tok',
        clock: () => now,
      );
      await StreakSync.instance.record(StreakAction.sky);
      now = DateTime.utc(2026, 10, 10, 22, 30);
      await StreakSync.instance.record(StreakAction.chat);
      expect(calls, hasLength(1));
    });

    test('heure de Paris : été (+2) et hiver (+1)', () {
      expect(
        StreakSync.parisDayKey(DateTime.utc(2026, 7, 1, 22, 30)),
        '2026-07-02',
      );
      expect(
        StreakSync.parisDayKey(DateTime.utc(2026, 12, 1, 22, 30)),
        '2026-12-01',
      );
      expect(
        StreakSync.parisDayKey(DateTime.utc(2026, 12, 1, 23, 30)),
        '2026-12-02',
      );
      // Passage à l'heure d'hiver : dimanche 25/10/2026 à 01:00 UTC.
      expect(
        StreakSync.parisDayKey(DateTime.utc(2026, 10, 24, 22, 30)),
        '2026-10-25',
      );
      expect(
        StreakSync.parisDayKey(DateTime.utc(2026, 10, 25, 22, 30)),
        '2026-10-25',
      );
    });
  });
}
