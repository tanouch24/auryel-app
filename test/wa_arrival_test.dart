import 'dart:convert';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/data/consultation_intro.dart';
import 'package:auryel/screens/onboarding/first_name_screen.dart';
import 'package:auryel/web/wa_arrival.dart';
import 'package:auryel/widgets/advisors_carousel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

AdvisorInfo _guide(String key) =>
    kAdvisors.firstWhere((a) => a.guideKey == key);

WaApi _api(
  List<http.Request> log,
  Future<http.Response> Function(http.Request) handler,
) => WaApi(
  ApiClient(
    baseUrl: 'http://test.local',
    httpClient: MockClient((req) async {
      log.add(req);
      return handler(req);
    }),
  ),
);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  tearDown(() {
    WaArrival.api = null;
    WaArrival.invite.value = null;
  });

  group('invitation ?wa=', () {
    test('200 : prénom et guide', () async {
      final log = <http.Request>[];
      WaArrival.api = _api(
        log,
        (_) async => _json({
          'first_name': 'Léa',
          'guide_key': 'Myriam',
          'guide_name': 'Myriam',
        }),
      );
      await WaArrival.resolve('AB12');
      expect(log.single.method, 'GET');
      expect(log.single.url.path, '/api/app/wa/AB12');
      expect(log.single.headers['Authorization'], isNull);
      expect(WaArrival.invite.value!.guideKey, 'myriam');
      expect(WaArrival.invite.value!.firstName, 'Léa');
    });

    test('404 / panne / code douteux : parcours normal', () async {
      final log = <http.Request>[];
      WaArrival.api = _api(log, (_) async => _json({'error': 'x'}, 404));
      await WaArrival.resolve('AB12');
      expect(WaArrival.invite.value, isNull);
      WaArrival.api = _api(log, (_) async => throw http.ClientException('x'));
      await WaArrival.resolve('AB12');
      expect(WaArrival.invite.value, isNull);
      final before = log.length;
      await WaArrival.resolve('../admin');
      expect(log.length, before, reason: 'aucun appel pour un code invalide');
    });
  });

  group('contexte de la 1re consultation', () {
    test('authentifié, from_whatsapp et thème', () async {
      final log = <http.Request>[];
      WaArrival.api = _api(
        log,
        (_) async => _json({
          'from_whatsapp': true,
          'guide_key': 'selena',
          'theme': 'amour',
          'theme_label': 'l’amour',
          'first_name': 'Léa',
          'whatsapp_summary':
              'Sur WhatsApp, tu m’as écrit : « Mon chef me met la pression »',
        }),
      );
      final ctx = await WaArrival.contextFor('tok');
      expect(log.single.url.path, '/api/app/wa/context');
      expect(log.single.headers['Authorization'], 'Bearer tok');
      expect(ctx.fromWhatsapp, isTrue);
      expect(ctx.themeLabel, 'l’amour');
      expect(ctx.whatsappSummary, contains('Mon chef'));
      expect(
        WaContext.fromJson({'from_whatsapp': true, 'whatsapp_summary': ' '})
            .whatsappSummary,
        isNull,
      );
    });

    test('erreur réseau, 404 ou sans session : accueil normal', () async {
      final log = <http.Request>[];
      WaArrival.api = _api(log, (_) async => _json({}, 404));
      expect((await WaArrival.contextFor('tok')).fromWhatsapp, isFalse);
      WaArrival.api = _api(log, (_) async => throw http.ClientException('x'));
      expect((await WaArrival.contextFor('tok')).fromWhatsapp, isFalse);
      expect((await WaArrival.contextFor(null)).fromWhatsapp, isFalse);
      WaArrival.api = null;
      expect((await WaArrival.contextFor('tok')).fromWhatsapp, isFalse);
    });
  });

  group('accueil repris après WhatsApp', () {
    final morning = DateTime.utc(2026, 10, 19, 7); // 9 h à Paris

    test('une bulle : retrouvailles, intuition, thème', () {
      final lines = ConsultationIntroStore.introLines(
        _guide('selena'),
        DateTime(1995, 6, 1),
        firstName: 'Léa',
        seed: 'compte',
        now: morning,
        fromWhatsapp: true,
        whatsappThemeLabel: 'l’amour',
      );
      expect(lines, hasLength(1));
      expect(
        lines[0],
        startsWith(
          'Bonjour Léa, c’est Séléna. Contente de te retrouver ici après '
          'WhatsApp. Gémeaux…',
        ),
      );
      expect(
        lines[0],
        endsWith('Tu m’as parlé de l’amour : raconte-moi où tu en es.'),
      );
    });

    test('résumé WhatsApp : la bulle se termine par le message', () {
      List<String> lines(String? summary) => ConsultationIntroStore.introLines(
        _guide('selena'),
        DateTime(1995, 6, 1),
        firstName: 'Léa',
        seed: 'compte',
        now: morning,
        fromWhatsapp: true,
        whatsappThemeLabel: 'le travail',
        whatsappSummary: summary,
      );
      expect(
        lines('Sur WhatsApp, tu m’as écrit : « Mon chef me met la pression »')
            .last,
        endsWith(
          'Sur WhatsApp, tu m’as écrit : « Mon chef me met la pression ». '
          'Raconte-moi où tu en es.',
        ),
      );
      expect(
        lines('Sur WhatsApp, tu m’as écrit : « Je suis perdue. »').last,
        endsWith(
          'Sur WhatsApp, tu m’as écrit : « Je suis perdue. » '
          'Raconte-moi où tu en es.',
        ),
      );
      expect(
        lines('Tu m’as parlé de ton chef.').last,
        endsWith('Tu m’as parlé de ton chef. Raconte-moi où tu en es.'),
      );
      // Résumé vide : la phrase de thème habituelle.
      expect(
        lines('').last,
        endsWith('Tu m’as parlé de le travail : raconte-moi où tu en es.'),
      );
      // Compte non WhatsApp : le résumé est ignoré.
      expect(
        ConsultationIntroStore.introLines(
          _guide('selena'),
          null,
          now: morning,
          whatsappSummary: 'Sur WhatsApp, tu m’as écrit : « x »',
        ).last,
        endsWith(ConsultationIntroStore.tellMeLine),
      );
    });

    test('theme_phrase : « Tu m’as parlé d’un doute »', () {
      List<String> lines({String? summary, String? phrase}) =>
          ConsultationIntroStore.introLines(
            _guide('kael'),
            null,
            now: morning,
            fromWhatsapp: true,
            whatsappThemeLabel: 'le doute',
            whatsappSummary: summary,
            whatsappThemePhrase: phrase,
          );
      expect(
        lines(phrase: 'd’un doute, d’un silence').last,
        endsWith(
          'Tu m’as parlé d’un doute, d’un silence : raconte-moi où tu en es.',
        ),
      );
      expect(
        lines(phrase: ' ').last,
        endsWith('Tu m’as parlé de le doute : raconte-moi où tu en es.'),
      );
      expect(
        lines(summary: 'Tu m’as écrit hier.', phrase: 'de l’amour').last,
        endsWith('Tu m’as écrit hier. Raconte-moi où tu en es.'),
      );
      expect(
        WaContext.fromJson({'theme_phrase': 'de l’amour'}).themePhrase,
        'de l’amour',
      );
    });

    test('guide masculin, sans thème : question habituelle', () {
      final lines = ConsultationIntroStore.introLines(
        _guide('orion'),
        DateTime(1995, 6, 1),
        firstName: 'Sam',
        now: morning,
        fromWhatsapp: true,
      );
      expect(lines[0], contains('c’est Orion. Content de te retrouver'));
      expect(lines.single, endsWith(ConsultationIntroStore.invitationLine));
      for (final l in lines) {
        expect(l, isNot(contains('·')));
      }
    });

    test('sans WhatsApp : accueil normal inchangé', () {
      final lines = ConsultationIntroStore.introLines(
        _guide('selena'),
        DateTime(1995, 6, 1),
        firstName: 'Léa',
        now: morning,
      );
      expect(lines[0], startsWith('Bonjour Léa, moi c’est Séléna.'));
      expect(lines.single, endsWith(ConsultationIntroStore.invitationLine));
    });
  });

  testWidgets('bandeau « <Guide> t’attend, <Prénom> »', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WaInviteBanner(
            invite: WaInvite(firstName: 'Léa', guideKey: 'myriam'),
          ),
        ),
      ),
    );
    expect(find.text('Myriam t’attend, Léa'), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: WaInviteBanner(invite: null))),
    );
    expect(find.byKey(const Key('wa-invite-banner')), findsNothing);
  });
}
