import 'dart:convert';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/data/install_referrer.dart';
import 'package:auryel/web/wa_code.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Android : parcours WhatsApp -> Play Store, `referrer=wa%3D<code>`
// (19/10/2026).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    InstallReferrerWa.arrivedThisSession = false;
  });

  test('extraction stricte du code', () {
    expect(waCodeFromReferrer('wa=Ab_9-x'), 'Ab_9-x');
    expect(waCodeFromReferrer('wa%3Dabc123'), 'abc123');
    expect(
      waCodeFromReferrer('utm_source=whatsapp&wa=abc123&utm_medium=x'),
      'abc123',
    );
    for (final bad in [
      null,
      '',
      'utm_source=google-play&utm_medium=organic',
      'wa=',
      'wa=<script>',
      'wa=a%26b',
      'wa=${'x' * 65}',
    ]) {
      expect(waCodeFromReferrer(bad), isNull, reason: '$bad');
    }
  });

  test('lu une seule fois, Android seulement', () async {
    var calls = 0;
    Future<String?> reader() async {
      calls++;
      return 'wa=abc123';
    }

    expect(
      await InstallReferrerWa.readOnce(reader: reader, isAndroid: false),
      isNull,
    );
    expect(calls, 0);
    expect(
      await InstallReferrerWa.readOnce(reader: reader, isAndroid: true),
      'abc123',
    );
    expect(InstallReferrerWa.arrivedThisSession, isTrue);
    expect(
      await InstallReferrerWa.readOnce(reader: reader, isAndroid: true),
      isNull,
    );
    expect(calls, 1);
  });

  test('panne ou lenteur du Store : silencieux, pas relu', () async {
    var calls = 0;
    expect(
      await InstallReferrerWa.readOnce(
        reader: () async {
          calls++;
          throw Exception('service indisponible');
        },
        isAndroid: true,
      ),
      isNull,
    );
    expect(
      await InstallReferrerWa.readOnce(
        reader: () async => 'wa=abc',
        isAndroid: true,
      ),
      isNull,
    );
    expect(calls, 1);
    expect(InstallReferrerWa.arrivedThisSession, isFalse);
  });

  test('inscription : wa_code envoyé une fois puis oublié', () async {
    await WaCodeStore.load(fromUrl: 'abc123');
    final bodies = <Map<String, dynamic>>[];
    final api = AuthApi(
      ApiClient(
        baseUrl: 'http://test.local',
        httpClient: MockClient((req) async {
          bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({'token': 't'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    );
    await api.registerWithPassword('a@b.fr', 'motdepasse1');
    expect(bodies.single['wa_code'], 'abc123');
    expect(WaCodeStore.current, isNull);
  });
}
