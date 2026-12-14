import 'dart:convert';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _base = 'https://api.test';

const _etatContrat = {
  'disponible': true,
  'jetons': 4,
  'jetons_du_jour_pris': true,
  'serie': {'jours': 3, 'objectif': 7, 'bonus': 5},
  'jeux': [
    {'jeu': 'machine', 'joue': true, 'gain': 1, 'resultat': null},
    {
      'jeu': 'roue',
      'joue': true,
      'gain': 0,
      'resultat': {'signe': 'lion', 'message': 'Le Lion veille sur toi.'},
    },
    {'jeu': 'gratter', 'joue': false, 'gain': 0, 'resultat': null},
    {'jeu': 'coffre', 'joue': false, 'gain': 0, 'resultat': null},
    {'jeu': 'pendule', 'joue': false, 'gain': 0, 'resultat': null},
  ],
  'echanges': [
    {'choix': 'reponse', 'cout': 10},
  ],
};

const _partie = {
  'jeu': 'coffre',
  'resultat': {'coffre': 1, 'carte': 'la_lune', 'message': 'Une porte.'},
  'gain': 2,
  'jetons': 6,
  'deja_joue': false,
  'serie': {'jours': 7, 'objectif': 7, 'bonus': 5},
  'bonus_serie': 5,
};

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

RewardsApi _api(Future<http.Response> Function(http.Request) handler) =>
    RewardsApi(ApiClient(httpClient: MockClient(handler), baseUrl: _base));

void main() {
  group('SalleEtat.fromJson', () {
    test('lit le JSON du contrat', () {
      final e = SalleEtat.fromJson(_etatContrat);
      expect(e.disponible, isTrue);
      expect(e.jetons, 4);
      expect(e.jetonsDuJourPris, isTrue);
      expect(e.serie.jours, 3);
      expect(e.serie.objectif, 7);
      expect(e.serie.bonus, 5);
      expect(e.jeux.map((j) => j.jeu), [
        'machine',
        'roue',
        'gratter',
        'coffre',
        'pendule',
      ]);
      expect(e.jeux[0].joue, isTrue);
      expect(e.jeux[0].gain, 1);
      expect(e.jeux[0].resultat, isNull);
      expect(e.jeux[1].resultat, {
        'signe': 'lion',
        'message': 'Le Lion veille sur toi.',
      });
      expect(e.jeux[2].joue, isFalse);
      expect(e.echanges.single.choix, 'reponse');
      expect(e.echanges.single.cout, 10);
    });

    test('compte exclu', () {
      final e = SalleEtat.fromJson({
        'disponible': false,
        'jetons': 2,
        'jetons_du_jour_pris': false,
        'serie': {'jours': 0, 'objectif': 7, 'bonus': 5},
        'jeux': [],
        'echanges': [],
      });
      expect(e.disponible, isFalse);
      expect(e.jetons, 2);
      expect(e.jetonsDuJourPris, isFalse);
      expect(e.serie.jours, 0);
      expect(e.jeux, isEmpty);
      expect(e.echanges, isEmpty);
    });

    test('champs absents : valeurs sûres', () {
      final e = SalleEtat.fromJson({'disponible': true});
      expect(e.jetons, 0);
      expect(e.jetonsDuJourPris, isFalse);
      expect(e.serie.jours, 0);
      expect(e.serie.objectif, 7);
      expect(e.serie.bonus, 5);
      expect(e.jeux, isEmpty);
      expect(e.echanges, isEmpty);
    });
  });

  group('SallePartie.fromJson', () {
    test('lit la réponse du contrat', () {
      final p = SallePartie.fromJson(_partie);
      expect(p.jeu, 'coffre');
      expect(p.resultat['carte'], 'la_lune');
      expect(p.gain, 2);
      expect(p.jetons, 6);
      expect(p.dejaJoue, isFalse);
      expect(p.serie.jours, 7);
      expect(p.bonusSerie, 5);
    });

    test('bonus_serie absent : 0', () {
      final p = SallePartie.fromJson({..._partie}..remove('bonus_serie'));
      expect(p.bonusSerie, 0);
    });
  });

  group('MachineResultat : série', () {
    const tirage = {
      'cartes': ['le_fou', 'la_lune', 'le_soleil'],
      'figure': 'trois_differentes',
      'gain': 0,
      'message': 'Trois voix.',
      'jetons': 4,
      'deja_joue': false,
    };

    test('serie et bonus_serie lus, gain 0 accepté', () {
      final r = MachineResultat.fromJson({
        ...tirage,
        'serie': {'jours': 7, 'objectif': 7, 'bonus': 5},
        'bonus_serie': 5,
      });
      expect(r.tirage.gain, 0);
      expect(r.serie!.jours, 7);
      expect(r.bonusSerie, 5);
    });

    test('absents : serie null, bonus 0', () {
      final r = MachineResultat.fromJson(tirage);
      expect(r.serie, isNull);
      expect(r.bonusSerie, 0);
    });
  });

  group('RewardsApi salle', () {
    test('salleEtat : GET authentifié', () async {
      http.Request? vu;
      final api = _api((req) async {
        vu = req;
        return _json(_etatContrat);
      });
      final e = await api.salleEtat('tok');
      expect(vu!.method, 'GET');
      expect(vu!.url.path, '/api/app/salle');
      expect(vu!.headers['Authorization'], 'Bearer tok');
      expect(e.jeux, hasLength(5));
    });

    test('salleJouer sans choix : le champ est absent', () async {
      http.Request? vu;
      final api = _api((req) async {
        vu = req;
        return _json({..._partie, 'jeu': 'roue'});
      });
      final p = await api.salleJouer('tok', jeu: 'roue');
      expect(vu!.method, 'POST');
      expect(vu!.url.path, '/api/app/salle/play');
      expect(vu!.headers['Authorization'], 'Bearer tok');
      expect(jsonDecode(vu!.body), {'jeu': 'roue'});
      expect(p.jeu, 'roue');
    });

    test('salleJouer coffre : choix entier', () async {
      http.Request? vu;
      final api = _api((req) async {
        vu = req;
        return _json(_partie);
      });
      await api.salleJouer('tok', jeu: 'coffre', choix: 2);
      expect(jsonDecode(vu!.body), {'jeu': 'coffre', 'choix': 2});
    });

    test('salleJouer pendule : choix texte', () async {
      http.Request? vu;
      final api = _api((req) async {
        vu = req;
        return _json({..._partie, 'jeu': 'pendule'});
      });
      await api.salleJouer('tok', jeu: 'pendule', choix: 'amour');
      expect(jsonDecode(vu!.body), {'jeu': 'pendule', 'choix': 'amour'});
    });

    test('403 distress : ApiForbiddenException', () async {
      final api = _api((_) async => _json({'error': 'distress'}, 403));
      await expectLater(
        api.salleJouer('tok', jeu: 'roue'),
        throwsA(isA<ApiForbiddenException>()),
      );
    });
  });
}
