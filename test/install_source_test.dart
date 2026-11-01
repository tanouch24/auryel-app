import 'dart:convert';

import 'package:auryel/analytics/first_party_analytics.dart';
import 'package:auryel/api/api_client.dart';
import 'package:auryel/data/install_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Source d'installation (01/11/2026) : utm du referrer Play ou de l'adresse
// web, envoyée une seule fois après connexion.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('lecture des utm, valeurs douteuses ignorées', () {
    expect(parseInstallSource('utm_source=google-play&utm_medium=organic'), {
      'source': 'google-play',
      'medium': 'organic',
    });
    expect(parseInstallSource('utm_source%3Dmeta%26utm_campaign%3Doct'), {
      'source': 'meta',
      'campaign': 'oct',
    });
    expect(parseInstallSource('?utm_source=site&utm_medium=<b>'), {
      'source': 'site',
    });
    expect(parseInstallSource('wa=abc123'), {'source': 'whatsapp'});
    for (final empty in [null, '', 'foo=bar', 'utm_medium=cpc']) {
      expect(parseInstallSource(empty), isEmpty, reason: '$empty');
    }
  });

  test('Android : referrer lu une fois, « direct » sans referrer', () async {
    var reads = 0;
    Future<String?> reader() async {
      reads++;
      return '';
    }

    await InstallSource.capture(reader: reader, isAndroid: true);
    await InstallSource.capture(reader: reader, isAndroid: true);
    final prefs = await SharedPreferences.getInstance();
    expect(reads, 1);
    expect(prefs.getString(InstallSource.valueKey), 'source=direct');
  });

  test('web sans utm : rien noté, on attend une visite avec utm', () async {
    await InstallSource.capture(webQuery: '');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(InstallSource.valueKey), isNull);
    await InstallSource.capture(webQuery: 'utm_source=tiktok');
    expect(prefs.getString(InstallSource.valueKey), 'source=tiktok');
  });

  test('envoyé une seule fois avec la source notée', () async {
    final bodies = <Map<String, dynamic>>[];
    final api = ApiClient(
      baseUrl: 'https://api.test',
      httpClient: MockClient((req) async {
        bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response('{"accepted":true}', 202);
      }),
    );
    final analytics = FirstPartyAnalytics(
      api: api,
      tokenProvider: () async => 't',
    );
    await InstallSource.capture(
      reader: () async => 'utm_source=google-play&utm_medium=organic',
      isAndroid: true,
    );
    await InstallSource.sendOnce(analytics);
    await InstallSource.sendOnce(analytics);
    expect(bodies, hasLength(1));
    expect(bodies.single['event_name'], 'install_attributed');
    expect(bodies.single['properties'], {
      'source': 'google-play',
      'medium': 'organic',
    });
  });
}
