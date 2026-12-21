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
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/screens/chat_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/widgets/advisors_carousel.dart';

http.Response _json(Map<String, dynamic> body, [int status = 200]) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

/// Réponse POST /message minimale (sert aux tests « chat toujours utilisable »).
Map<String, dynamic> _okMessage({String reply = 'Réponse guide'}) => {
  'reply': reply,
  'consultation': {
    'id': 'c-live',
    'advisor_id': 'maia',
    'started_at': '2026-08-31T10:00:00Z',
    'expires_at': '2999-01-01T00:00:00Z',
    'seconds_remaining': 7000,
    'credit_source': 'monthly',
    'opened_now': false,
  },
  'quota': {
    'is_premium': true,
    'monthly_limit': 4,
    'monthly_used': 1,
    'monthly_remaining': 3,
    'earned_available': 0,
    'period_start': '2026-08-01T00:00:00Z',
    'period_end': '2026-09-01T00:00:00Z',
  },
};

typedef _Env = ({
  AuthController auth,
  ConsultationController consultation,
  List<String> getMessagesCalls,
  List<Uri> getMessagesUrls,
  List<Map<String, dynamic>> postBodies,
});

/// [messagesHandler] répond au `GET /api/consultation/messages`.
_Env _env(
  Future<http.Response> Function(int call) messagesHandler, {
  String? token = 'tok',
}) {
  final getCalls = <String>[];
  final getUrls = <Uri>[];
  final postBodies = <Map<String, dynamic>>[];
  final client = ApiClient(
    httpClient: MockClient((req) async {
      final path = req.url.path;
      if (path == '/api/consultation/messages' && req.method == 'GET') {
        getCalls.add(path);
        getUrls.add(req.url);
        return messagesHandler(getCalls.length);
      }
      if (path == '/api/consultation/message' && req.method == 'POST') {
        postBodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        return _json(_okMessage());
      }
      return _json({}, 404);
    }),
    baseUrl: 'http://test.local',
  );
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(client),
      tokenStore: InMemoryTokenStore(token),
    ),
    profileApi: ProfileApi(client),
    consultationApi: ConsultationApi(client),
    tirageApi: TirageApi(client),
  );
  final consultation = ConsultationController(
    api: ConsultationApi(client),
    auth: auth,
  );
  // Session active injectée (id = c-live), expiration lointaine.
  consultation.updateFromMessageResponse(
    ConsultationMessageResponse.fromJson({
      'reply': 'x',
      'consultation': {
        'id': 'c-live',
        'advisor_id': 'maia',
        'started_at': '2026-08-31T10:00:00Z',
        'expires_at': '2999-01-01T00:00:00Z',
        'seconds_remaining': 7000,
        'credit_source': 'monthly',
      },
      'quota': {
        'is_premium': true,
        'monthly_limit': 4,
        'monthly_used': 1,
        'monthly_remaining': 3,
        'earned_available': 0,
      },
    }),
  );
  addTearDown(consultation.dispose);
  return (
    auth: auth,
    consultation: consultation,
    getMessagesCalls: getCalls,
    getMessagesUrls: getUrls,
    postBodies: postBodies,
  );
}

Future<void> _pumpChat(
  WidgetTester tester,
  _Env e, {
  String? tirageId,
  String? consultationId,
  String advisorName = 'Maïa',
}) {
  final state = AuryelState(
    repository: LocalOnboardingRepository(),
    initial: OnboardingRecord(
      userId: 'u',
      selectedAdvisor: 'Maïa',
      firstName: 'N',
      birthDate: DateTime(1994, 1, 1),
      portraitData: 'x',
      portraitFeedback: 'y',
      onboardingCompleted: true,
    ),
  );
  return tester.pumpWidget(
    AuthScope(
      controller: e.auth,
      child: ConsultationScope(
        controller: e.consultation,
        child: AuryelStateScope(
          state: state,
          child: MaterialApp(
            home: ChatScreen(
              advisor: advisorByNameOrNull(advisorName)!,
              consultationId: consultationId,
              tirageId: tirageId,
            ),
          ),
        ),
      ),
    ),
  );
}

Map<String, dynamic> _history(
  String consultationId,
  List<(String, String)> msgs,
) => {
  'consultation_id': consultationId,
  'messages': [
    for (final (role, content) in msgs)
      {'role': role, 'content': content, 'timestamp': '2026-08-31T10:00:00Z'},
  ],
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('DTO ConsultationMessagesResponse.fromJson : parsing + robustesse', () {
    final r = ConsultationMessagesResponse.fromJson(
      _history('c-1', [('user', 'salut'), ('assistant', 'bonjour')]),
    );
    expect(r.consultationId, 'c-1');
    expect(r.messages.length, 2);
    expect(r.messages.first.isUser, isTrue);
    expect(r.messages[1].isUser, isFalse);
    expect(r.messages.first.timestamp, isA<DateTime>());

    final empty = ConsultationMessagesResponse.fromJson({
      'consultation_id': null,
      'messages': null,
    });
    expect(empty.consultationId, isNull);
    expect(empty.messages, isEmpty);
  });

  test('historique conserve la recommendation native du message assistant', () {
    final r = ConsultationMessagesResponse.fromJson({
      'consultation_id': 'c-1',
      'messages': [
        {
          'id': 'm-1',
          'role': 'assistant',
          'content': 'Je te recommande cette méditation.',
          'timestamp': '2026-08-31T10:00:00Z',
          'recommendation': {
            'recommendation_id': 'rec-1',
            'content_type': 'meditation',
            'content_id': 'med-1',
            'title': 'Déposer la journée avant de dormir',
            'audio_url': 'https://example.test/med.mp3',
          },
        },
      ],
    });
    expect(r.messages.single.recommendation, isNotNull);
    expect(r.messages.single.recommendation!.recommendationId, 'rec-1');
    expect(
      r.messages.single.recommendation!.title,
      'Déposer la journée avant de dormir',
    );
  });

  test('historique conserve le mode navigation des nouvelles méditations', () {
    final r = ConsultationMessagesResponse.fromJson({
      'consultation_id': 'c-2',
      'messages': [
        {
          'id': 'm-2',
          'role': 'assistant',
          'content': 'Tu la trouveras dans Méditations.',
          'timestamp': '2026-09-18T10:00:00Z',
          'recommendation': {
            'recommendation_id': 'rec-2',
            'content_type': 'meditation',
            'content_id': 'video-med-1',
            'title': 'Déposer la journée avant de dormir',
            'image_url': 'https://example.test/thumb.webp',
            'navigation_only': true,
          },
        },
      ],
    });
    final recommendation = r.messages.single.recommendation;
    expect(recommendation, isNotNull);
    expect(recommendation!.navigationOnly, isTrue);
    expect(recommendation.audioUrl, isNull);
  });

  test('un historique avec l’ancien alias id est fail-safe sans carte', () {
    final r = ConsultationMessagesResponse.fromJson({
      'consultation_id': 'c-1',
      'messages': [
        {
          'role': 'assistant',
          'content': 'Réponse historique',
          'recommendation': {
            'id': 'rec-legacy',
            'content_type': 'meditation',
            'content_id': 'med-1',
            'title': 'Titre',
          },
        },
      ],
    });
    expect(r.messages.single.recommendation, isNull);
  });

  test('affichage des messages ne devine jamais un percent-encoding', () {
    const cases = <String, String>{
      'oui%20conseille%20moi%20une%20meditation':
          'oui%20conseille%20moi%20une%20meditation',
      'je vois littéralement %20 dans ce texte':
          'je vois littéralement %20 dans ce texte',
      '50%': '50%',
      '100% naturel 😊': '100% naturel 😊',
      '2 + 2 = 4': '2 + 2 = 4',
      'bonjour%20toi': 'bonjour%20toi',
      '%20': '%20',
      '%2520': '%2520',
      '%252F': '%252F',
      '%253F': '%253F',
      'https://example.com/test?q=bonjour%20toi':
          'https://example.com/test?q=bonjour%20toi',
      'https://example.com/a%20b/c%2Fd?q=hello%20world':
          'https://example.com/a%20b/c%2Fd?q=hello%20world',
      'https://auryelvoyance.com/test?q=%C3%A9nergie%20positive':
          'https://auryelvoyance.com/test?q=%C3%A9nergie%20positive',
      'J\'ai besoin de souffler ce soir 😊':
          'J\'ai besoin de souffler ce soir 😊',
      'Ça va mieux à 50% aujourd\'hui.': 'Ça va mieux à 50% aujourd\'hui.',
    };
    for (final entry in cases.entries) {
      expect(displayMessageContent(entry.key), entry.value);
    }
  });

  testWidgets(
    'reprise avec historique -> anciens messages affichés, dans l’ordre',
    (t) async {
      final e = _env(
        (_) async => _json(
          _history('c-live', [
            ('user', 'ma première question'),
            ('assistant', 'ma réponse de guide'),
            ('user', 'et ensuite ?'),
          ]),
        ),
      );
      await _pumpChat(t, e);
      await t.pump();
      await t.pump();

      expect(find.text('ma première question'), findsOneWidget);
      expect(find.text('ma réponse de guide'), findsOneWidget);
      expect(find.text('et ensuite ?'), findsOneWidget);

      // Ordre chronologique conservé (haut -> bas).
      final y1 = t.getTopLeft(find.text('ma première question')).dy;
      final y2 = t.getTopLeft(find.text('ma réponse de guide')).dy;
      final y3 = t.getTopLeft(find.text('et ensuite ?')).dy;
      expect(y1 < y2, isTrue);
      expect(y2 < y3, isTrue);

      // user = bulle à droite, assistant = bulle à gauche.
      final userAlign = t.widget<Align>(
        find.ancestor(
          of: find.text('ma première question'),
          matching: find.byType(Align),
        ),
      );
      final assistantAlign = t.widget<Align>(
        find.ancestor(
          of: find.text('ma réponse de guide'),
          matching: find.byType(Align),
        ),
      );
      expect(userAlign.alignment, Alignment.centerRight);
      expect(assistantAlign.alignment, Alignment.centerLeft);
      e.consultation.dispose();
    },
  );

  testWidgets('reprise depuis l’état partagé cible toujours le fil actif', (
    t,
  ) async {
    final e = _env(
      (_) async => _json(
        _history('c-live', [
          ('user', 'message récent'),
          ('assistant', 'réponse récente'),
        ]),
      ),
    );
    await _pumpChat(t, e);
    await t.pump();
    await t.pump();

    expect(
      e.getMessagesUrls.single.queryParameters['consultation_id'],
      'c-live',
    );
    expect(find.text('message récent'), findsOneWidget);
    expect(find.text('réponse récente'), findsOneWidget);
    e.consultation.dispose();
  });

  testWidgets('reprise avec historique -> carte recommendation reconstruite', (
    t,
  ) async {
    final e = _env(
      (_) async => _json({
        'consultation_id': 'c-live',
        'messages': [
          {
            'id': 'm-1',
            'role': 'assistant',
            'content': 'Je te recommande cette méditation.',
            'timestamp': '2026-08-31T10:00:00Z',
            'recommendation': {
              'recommendation_id': 'rec-1',
              'content_type': 'meditation',
              'content_id': 'med-1',
              'title': 'Déposer la journée avant de dormir',
              'audio_url': 'https://example.test/med.mp3',
            },
          },
        ],
      }),
    );
    await _pumpChat(t, e);
    await t.pump();
    await t.pump();

    expect(find.text('Je te recommande cette méditation.'), findsOneWidget);
    expect(find.text('Déposer la journée avant de dormir'), findsOneWidget);
    expect(find.text('Écouter'), findsOneWidget);
    e.consultation.dispose();
  });

  testWidgets('chargement une seule fois (GET /messages == 1)', (t) async {
    final e = _env((_) async => _json(_history('c-live', [('user', 'x')])));
    await _pumpChat(t, e);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));

    expect(e.getMessagesCalls.length, 1);
    e.consultation.dispose();
  });

  testWidgets('historique vide -> aucun faux historique, invite de départ', (
    t,
  ) async {
    final e = _env((_) async => _json(_history('c-live', const [])));
    await _pumpChat(t, e);
    await t.pump();
    await t.pump();

    expect(
      find.text('Écris ton premier message pour commencer.'),
      findsOneWidget,
    );
    expect(e.getMessagesCalls.length, 1);
    e.consultation.dispose();
  });

  testWidgets('consultation_id inattendu -> aucun message injecté', (t) async {
    final e = _env(
      (_) async => _json(
        _history('c-AUTRE', [
          ('user', 'message qui ne doit pas apparaître'),
          ('assistant', 'ni celui-ci'),
        ]),
      ),
    );
    await _pumpChat(t, e);
    await t.pump();
    await t.pump();

    expect(find.text('message qui ne doit pas apparaître'), findsNothing);
    expect(find.text('ni celui-ci'), findsNothing);
    expect(
      find.text('Écris ton premier message pour commencer.'),
      findsOneWidget,
    );
    e.consultation.dispose();
  });

  testWidgets('erreur réseau historique -> chat toujours utilisable + retry', (
    t,
  ) async {
    var call = 0;
    final e = _env((c) async {
      call = c;
      if (c == 1) throw http.ClientException('offline');
      return _json(_history('c-live', [('assistant', 'récupéré au 2e essai')]));
    });
    await _pumpChat(t, e);
    await t.pump();
    await t.pump();

    // Le chat reste utilisable : champ de saisie présent, bandeau retry visible.
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    final st = t.state(find.byType(ChatScreen));
    expect((st as dynamic).debugHistoryError, isTrue);

    // On peut envoyer un message malgré l'échec d'historique.
    await t.enterText(find.byType(TextField), 'je continue quand même');
    await t.pump();
    await t.tap(find.byKey(const Key('chat-send-button')));
    await t.pump();
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(e.postBodies.single['message'], 'je continue quand même');
    expect(e.postBodies.single['idempotency_key'], isA<String>());
    expect(find.text('Réponse guide'), findsOneWidget);

    // Retry historique -> 2e GET, messages injectés, bandeau disparu.
    await t.tap(find.text('Réessayer'));
    await t.pump();
    await t.pump();
    expect(e.getMessagesCalls.length, 2);
    expect(find.text('récupéré au 2e essai'), findsOneWidget);
    expect(
      (t.state(find.byType(ChatScreen)) as dynamic).debugHistoryError,
      isFalse,
    );
    expect(call, 2);
    e.consultation.dispose();
  });

  testWidgets(
    'tirage_id inchangé : 1er POST le porte malgré l’historique chargé',
    (t) async {
      final e = _env(
        (_) async =>
            _json(_history('c-live', [('assistant', 'contexte précédent')])),
      );
      await _pumpChat(t, e, tirageId: 'tir-77');
      await t.pump();
      await t.pump();

      expect(find.text('contexte précédent'), findsOneWidget);

      await t.enterText(find.byType(TextField), 'à propos du tirage');
      await t.pump();
      await t.tap(find.byKey(const Key('chat-send-button')));
      await t.pump();
      await t.pump();

      expect(e.postBodies.single['message'], 'à propos du tirage');
      expect(e.postBodies.single['tirage_id'], 'tir-77');
      expect(e.postBodies.single['idempotency_key'], isA<String>());
      e.consultation.dispose();
    },
  );

  // =========================================================================
  // TIMER-D.1 — §11 : l'historique ne disparaît PAS quand `expires_at` est
  // dépassé ou quand `window_active == false`.
  // =========================================================================
  testWidgets(
    'H. expires_at PASSÉ + fenêtre inactive -> historique quand même chargé',
    (t) async {
      final e = _env(
        (_) async => _json(
          _history('c-live', [
            ('user', 'question d\'il y a longtemps'),
            ('assistant', 'réponse d\'il y a longtemps'),
          ]),
        ),
      );
      // On remplace l'état injecté par une consultation « ancienne » :
      // expires_at très dans le passé, bloc time présent avec window_active=false
      // mais du temps restant (portefeuille non vide).
      e.consultation.updateFromMessageResponse(
        ConsultationMessageResponse.fromJson({
          'reply': 'x',
          'consultation': {
            'id': 'c-live',
            'advisor_id': 'maia',
            'started_at': '2020-01-01T10:00:00Z',
            'expires_at': '2020-01-01T12:00:00Z', // largement dépassé
            'seconds_remaining': 12000,
            'credit_source': 'time',
          },
          'time': {
            'first_free_remaining_seconds': 0,
            'premium_remaining_seconds': 12000,
            'purchased_remaining_seconds': 0,
            'total_remaining_seconds': 12000,
            'window_active': false,
            'window_expires_at': null,
          },
          'quota': {'is_premium': true, 'monthly_limit': 8},
        }),
      );

      expect(e.consultation.windowActive, isFalse);
      expect(e.consultation.hasResumableConsultation, isTrue);

      await _pumpChat(t, e);
      await t.pump();
      await t.pump();

      expect(e.getMessagesCalls.length, 1); // l'historique EST demandé
      expect(find.text('question d\'il y a longtemps'), findsOneWidget);
      expect(find.text('réponse d\'il y a longtemps'), findsOneWidget);
      e.consultation.dispose();
    },
  );

  // =========================================================================
  // J6-F2 — chemin multi-consultations : ChatScreen(consultationId, advisor)
  // =========================================================================
  testWidgets('§17 historique GET ciblé par consultation_id du fil fourni', (
    t,
  ) async {
    final e = _env(
      (_) async => _json(_history('c-ezra', [('assistant', 'salut à toi')])),
    );
    await _pumpChat(t, e, consultationId: 'c-ezra', advisorName: 'Ezra');
    await t.pump();
    await t.pump();

    expect(
      e.getMessagesUrls.single.queryParameters['consultation_id'],
      'c-ezra',
    );
    expect(find.text('salut à toi'), findsOneWidget);
    // §27/§9 — le header montre le conseiller FOURNI (Ezra), jamais Maïa
    // (selectedAdvisor) ni le conseiller de la session partagée.
    expect(find.text('Ezra'), findsOneWidget);
    expect(find.text('Maïa'), findsNothing);
    e.consultation.dispose();
  });

  testWidgets('§18 envoi POST porte consultation_id du fil fourni', (t) async {
    final e = _env((_) async => _json(_history('c-ezra', const [])));
    await _pumpChat(t, e, consultationId: 'c-ezra', advisorName: 'Ezra');
    await t.pump();
    await t.pump();

    await t.enterText(find.byType(TextField), 'bonjour Ezra');
    await t.pump();
    await t.tap(find.byKey(const Key('chat-send-button')));
    await t.pump();
    await t.pump();

    expect(e.postBodies.single['message'], 'bonjour Ezra');
    expect(e.postBodies.single['consultation_id'], 'c-ezra');
    expect(e.postBodies.single['idempotency_key'], isA<String>());
    e.consultation.dispose();
  });

  testWidgets('§20 historique long revient sur le message le plus récent', (
    t,
  ) async {
    final messages = <(String, String)>[
      for (var i = 0; i < 24; i++) ...[
        ('user', 'ancien message $i'),
        ('assistant', 'ancienne réponse $i'),
      ],
    ];
    final e = _env((_) async => _json(_history('c-ezra', messages)));

    await _pumpChat(t, e, consultationId: 'c-ezra', advisorName: 'Ezra');
    await t.pumpAndSettle(const Duration(milliseconds: 100));

    final messageScrollables = find
        .byType(Scrollable)
        .evaluate()
        .whereType<StatefulElement>()
        .map((element) => element.state)
        .whereType<ScrollableState>()
        .where((state) => state.position.maxScrollExtent > 0);
    expect(messageScrollables, isNotEmpty);
    expect(
      messageScrollables.any(
        (state) => state.position.pixels == state.position.minScrollExtent,
      ),
      isTrue,
    );
    expect(find.text('ancienne réponse 23'), findsOneWidget);
    e.consultation.dispose();
  });

  testWidgets('§19 fil fourni + tirageId : 1er POST porte les deux, pas de '
      'confirmation', (t) async {
    final e = _env((_) async => _json(_history('c-ezra', const [])));
    await _pumpChat(
      t,
      e,
      consultationId: 'c-ezra',
      advisorName: 'Ezra',
      tirageId: 'tir-9',
    );
    await t.pump();
    await t.pump();

    // fil existant -> aucune popup « Ouvrir une consultation »
    expect(find.text('Commencer'), findsNothing);

    await t.enterText(find.byType(TextField), 'à propos du tirage');
    await t.pump();
    await t.tap(find.byKey(const Key('chat-send-button')));
    await t.pump();
    await t.pump();

    expect(e.postBodies.single['message'], 'à propos du tirage');
    expect(e.postBodies.single['consultation_id'], 'c-ezra');
    expect(e.postBodies.single['tirage_id'], 'tir-9');
    expect(e.postBodies.single['idempotency_key'], isA<String>());
    e.consultation.dispose();
  });
}
