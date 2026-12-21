import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/data/accueil_jeux.dart';

/// Réponses des jeux d'accueil : jointes une seule fois au 1er message.
void main() {
  late List<Map<String, dynamic>> corps;
  late ConsultationApi api;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AccueilJeuxStore.oublierPourTest();
    corps = [];
    api = ConsultationApi(
      ApiClient(
        baseUrl: 'http://test.local',
        httpClient: MockClient((req) async {
          corps.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({'reply': 'ok', 'consultation': null, 'quota': null}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    );
  });

  test('sans jeux : aucun champ accueil', () async {
    await api.sendMessage(bearer: 't', message: 'Bonjour');
    expect(corps.single.containsKey('accueil'), isFalse);
  });

  test('après les jeux : joint au 1er message seulement', () async {
    await AccueilJeuxStore.garder(
      const AccueilJeux(
        sexe: 'femme',
        tranche: 2,
        prenom: 'Lucie',
        prenomTrouve: true,
        nombre: 13,
        carte: 'la_mort',
        theme: 'theme_amour',
      ),
    );
    await api.sendMessage(
      bearer: 't',
      message: 'Que se passe-t-il avec Lucie ?',
    );
    await api.sendMessage(bearer: 't', message: 'Et ensuite ?');
    expect(corps[0]['accueil'], {
      'sexe': 'femme',
      'tranche': 2,
      'prenom': 'Lucie',
      'prenom_trouve': true,
      'nombre': 13,
      'carte': 'la_mort',
      'theme': 'theme_amour',
    });
    expect(corps[1].containsKey('accueil'), isFalse);
  });

  test('jeux tous passés : rien gardé', () async {
    await AccueilJeuxStore.garder(const AccueilJeux());
    expect(AccueilJeuxStore.aEnvoyer(), isNull);
  });
}
