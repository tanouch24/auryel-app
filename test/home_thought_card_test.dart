// Accueil 23/10/2026 : grande carte « Pensée du jour » à partager (phrase
// entière, icônes des applications, bouton doré), jamais d'invitation au
// partage en détresse.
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
import 'package:auryel/data/token_store.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/widgets/daily_message_sheet.dart';
import 'package:auryel/widgets/home_daily_tiles.dart';

const _phrase =
    'Tu n’as pas besoin de tout comprendre aujourd’hui pour avancer : '
    'un pas sincère suffit à rouvrir le chemin.';

DailyThoughtRepository _repo() => DailyThoughtRepository(
  seed: [
    DailyThought(
      id: 1,
      publishDate: DateTime(2026, 9, 4),
      phrase: _phrase,
      interpretation: 'y',
      imageAsset: 'assets/pensees/publications/01_2026-09-04.webp',
    ),
  ],
);

ConsultationController _consultation({required bool distress}) {
  final client = ApiClient(
    httpClient: MockClient((_) async => http.Response(jsonEncode({}), 404)),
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
  c.updateFromMessageResponse(
    ConsultationMessageResponse.fromJson({
      'reply': 'x',
      'consultation': null,
      'time': {
        'first_free_remaining_seconds': 600,
        'premium_remaining_seconds': 0,
        'purchased_remaining_seconds': 0,
        'total_remaining_seconds': 600,
        'window_active': false,
        'window_expires_at': null,
      },
      'quota': {
        'is_premium': false,
        'monthly_limit': 8,
        'monthly_used': 0,
        'distress': distress,
      },
    }),
  );
  return c;
}

Widget _host({ConsultationController? consultation}) {
  final card = Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: HomeThoughtCard(repository: _repo()),
    ),
  );
  final app = MaterialApp(home: card);
  if (consultation == null) return app;
  return ConsultationScope(controller: consultation, child: app);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('phrase entière en grand, invitation, icônes et bouton doré', (
    t,
  ) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(milliseconds: 300));

    expect(find.text(HomeThoughtCard.overline), findsOneWidget);
    final phrase = t.widget<Text>(find.byKey(const Key('home-thought-phrase')));
    expect(phrase.data, _phrase);
    expect(phrase.maxLines, isNull, reason: 'jamais tronquée');
    expect(phrase.style?.fontFamily, 'CormorantGaramond');
    expect(phrase.style!.fontSize!, greaterThanOrEqualTo(24));
    expect(
      find.textContaining(HomeThoughtCard.invitation, findRichText: true),
      findsOneWidget,
    );
    expect(find.text(HomeThoughtCard.shareLabel), findsOneWidget);
    for (final (_, name) in HomeThoughtCard.shareTargets) {
      expect(find.bySemanticsLabel('Partager sur $name'), findsOneWidget);
    }
    // Rien de partagé : aucun compteur inventé.
    expect(find.byKey(const Key('home-thought-shared-count')), findsNothing);
  });

  testWidgets('« Partager la pensée » ouvre la feuille de partage', (t) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(milliseconds: 300));
    await t.ensureVisible(find.text(HomeThoughtCard.shareLabel));
    await t.tap(find.text(HomeThoughtCard.shareLabel));
    await t.pumpAndSettle();
    expect(find.byType(DailyMessageSheet), findsOneWidget);
  });

  testWidgets('une icône d’application ouvre aussi la feuille', (t) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(milliseconds: 300));
    final wa = find.bySemanticsLabel('Partager sur WhatsApp');
    await t.ensureVisible(wa);
    await t.tap(wa);
    await t.pumpAndSettle();
    expect(find.byType(DailyMessageSheet), findsOneWidget);
  });

  testWidgets('toucher la phrase ouvre la feuille de la pensée', (t) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.byKey(const Key('home-thought-phrase')));
    await t.pumpAndSettle();
    expect(find.byType(DailyMessageSheet), findsOneWidget);
  });

  testWidgets('compteur affiché seulement quand des partages existent', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({
      'auryel.daily_share.days': ['2026-10-01', '2026-10-02', '2026-10-05'],
    });
    await t.pumpWidget(_host());
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Déjà partagée 3 jours, merci'), findsOneWidget);
    expect(HomeThoughtCard.sharedLine(0), isNull);
    expect(HomeThoughtCard.sharedLine(1), 'Déjà partagée 1 jour, merci');
  });

  testWidgets('détresse : la pensée reste, aucune invitation au partage', (
    t,
  ) async {
    final c = _consultation(distress: true);
    addTearDown(c.dispose);
    expect(c.distress, isTrue);
    await t.pumpWidget(_host(consultation: c));
    await t.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('home-thought-phrase')), findsOneWidget);
    expect(find.byKey(const Key('home-thought-share')), findsNothing);
    expect(find.text(HomeThoughtCard.shareLabel), findsNothing);
    expect(
      find.textContaining(HomeThoughtCard.invitation, findRichText: true),
      findsNothing,
    );
    expect(find.bySemanticsLabel('Partager sur TikTok'), findsNothing);
    // Toucher la phrase n'ouvre pas la feuille de partage.
    await t.tap(find.byKey(const Key('home-thought-phrase')));
    await t.pumpAndSettle();
    expect(find.byType(DailyMessageSheet), findsNothing);
  });

  testWidgets('hors détresse avec le contrôleur : partage visible', (t) async {
    final c = _consultation(distress: false);
    addTearDown(c.dispose);
    await t.pumpWidget(_host(consultation: c));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('home-thought-share')), findsOneWidget);
  });

  for (final size in const [Size(320, 640), Size(360, 800), Size(440, 956)]) {
    testWidgets('aucun débordement à ${size.width.toInt()} px', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      await t.pumpWidget(_host());
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
    });
  }
}
