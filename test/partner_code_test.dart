import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/config/legal_texts.dart';
import 'package:auryel/widgets/partner_code_field.dart';

const _base = 'http://test.local';

http.Response _json(Map<String, dynamic> body, [int status = 200]) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('règles du code', () {
    test('normalisation identique au serveur', () {
      expect(normalizePartnerCode(' luna '), 'LUNA');
      expect(normalizePartnerCode('Ab3'), 'AB3');
      for (final bad in ['ab', 'x' * 17, 'LU NA', 'LUNA!', '']) {
        expect(normalizePartnerCode(bad), isNull, reason: bad);
      }
    });

    test('messages', () {
      expect(
        partnerCodeSuccessMessage('LUNA'),
        'Code LUNA activé : 1 consultation offerte',
      );
      expect(
        partnerCodeErrorMessage(ApiException(409, code: 'already_purchased')),
        contains('avant le premier achat'),
      );
      expect(
        partnerCodeErrorMessage(ApiException(404, code: 'invalid_code')),
        contains('n’existe pas'),
      );
      expect(
        partnerCodeErrorMessage(Exception('réseau')),
        contains('Connexion impossible'),
      );
    });

    test('textes légaux : le parrainage n’est plus annoncé indisponible', () {
      expect(kPremiumTermsInAppText, contains('PROGRAMME PARTENAIRES'));
      expect(
        kPremiumTermsInAppText,
        contains('auryelvoyance.com/conditions-partenaires'),
      );
      expect(
        kPremiumTermsInAppText,
        isNot(contains('Le parrainage et la boutique ne sont pas')),
      );
      expect(kPrivacyPolicyInAppText, contains('Code partenaire'));
    });
  });

  group('RewardsApi code partenaire', () {
    test('GET /api/referral/status', () async {
      final api = RewardsApi(
        ApiClient(
          baseUrl: _base,
          httpClient: MockClient((req) async {
            expect(req.method, 'GET');
            expect(req.url.path, '/api/referral/status');
            expect(req.headers['Authorization'], 'Bearer tok');
            return _json({'eligible': true, 'code': null});
          }),
        ),
      );
      final s = await api.getReferralStatus('tok');
      expect(s.eligible, isTrue);
      expect(s.code, isNull);
    });

    test('POST /api/referral/apply puis refus 409', () async {
      var calls = 0;
      final api = RewardsApi(
        ApiClient(
          baseUrl: _base,
          httpClient: MockClient((req) async {
            calls++;
            expect(req.url.path, '/api/referral/apply');
            expect(jsonDecode(req.body), {'code': 'LUNA'});
            return calls == 1
                ? _json({'status': 'ok', 'code': 'LUNA', 'bonus_seconds': 3600})
                : _json({'error': 'already_referred'}, 409);
          }),
        ),
      );
      final r = await api.applyReferralCode('tok', 'LUNA');
      expect(r.code, 'LUNA');
      expect(r.bonusSeconds, 3600);
      await expectLater(
        api.applyReferralCode('tok', 'LUNA'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'already_referred'),
        ),
      );
    });
  });

  group('PartnerCodeField', () {
    testWidgets('code valide : envoyé en majuscules, puis activé', (
      tester,
    ) async {
      String? sent;
      ReferralResult? activated;
      await tester.pumpWidget(
        _app(
          PartnerCodeField(
            onApply: (code) async {
              sent = code;
              return const ReferralResult(code: 'LUNA', bonusSeconds: 3600);
            },
            onActivated: (r) => activated = r,
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'luna');
      await tester.tap(find.byKey(const Key('partner-code-submit')));
      await tester.pumpAndSettle();
      expect(sent, 'LUNA');
      expect(activated?.code, 'LUNA');
      expect(find.byKey(const Key('partner-code-error')), findsNothing);
    });

    testWidgets('refus du serveur : message, rien d’activé', (tester) async {
      var activated = false;
      await tester.pumpWidget(
        _app(
          PartnerCodeField(
            onApply: (_) async => throw ApiException(403, code: 'own_code'),
            onActivated: (_) => activated = true,
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'LUNA');
      await tester.tap(find.byKey(const Key('partner-code-submit')));
      await tester.pumpAndSettle();
      expect(activated, isFalse);
      expect(find.text('Tu ne peux pas utiliser ton propre code.'), findsOne);
    });

    testWidgets('format invalide : aucun appel', (tester) async {
      var called = false;
      await tester.pumpWidget(
        _app(
          PartnerCodeField(
            onApply: (_) async {
              called = true;
              return const ReferralResult(code: 'X', bonusSeconds: 0);
            },
            onActivated: (_) {},
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'ab');
      await tester.tap(find.byKey(const Key('partner-code-submit')));
      await tester.pumpAndSettle();
      expect(called, isFalse);
      expect(find.byKey(const Key('partner-code-error')), findsOne);
    });
  });
}
