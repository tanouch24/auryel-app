import 'package:auryel/api/rewards_api.dart';
import 'package:flutter_test/flutter_test.dart';

const _tirage = {
  'cartes': ['le_fou', 'la_lune', 'le_soleil'],
  'figure': 'trois_differentes',
  'gain': 1,
  'message': 'Trois voix différentes.',
};

void main() {
  group('MachineEtat.fromJson', () {
    test('état complet avec tirage du jour et deux échanges', () {
      final e = MachineEtat.fromJson({
        'disponible': true,
        'jetons': 12,
        'tirage_du_jour': _tirage,
        'echanges': [
          {'choix': 'reponse', 'cout': 10},
          {'choix': 'tirage', 'cout': 25},
        ],
      });
      expect(e.disponible, isTrue);
      expect(e.jetons, 12);
      expect(e.tirageDuJour, isNotNull);
      expect(e.tirageDuJour!.cartes, ['le_fou', 'la_lune', 'le_soleil']);
      expect(e.tirageDuJour!.figure, 'trois_differentes');
      expect(e.tirageDuJour!.gain, 1);
      expect(e.tirageDuJour!.message, 'Trois voix différentes.');
      expect(e.echanges.map((o) => (o.choix, o.cout)), [
        ('reponse', 10),
        ('tirage', 25),
      ]);
    });

    test('compte exclu : tirage_du_jour null et echanges vide', () {
      final e = MachineEtat.fromJson({
        'disponible': false,
        'jetons': 7,
        'tirage_du_jour': null,
        'echanges': [],
      });
      expect(e.disponible, isFalse);
      expect(e.jetons, 7);
      expect(e.tirageDuJour, isNull);
      expect(e.echanges, isEmpty);
    });

    test('un champ inconnu en plus est ignoré', () {
      final e = MachineEtat.fromJson({
        'disponible': true,
        'jetons': 0,
        'tirage_du_jour': null,
        'echanges': [
          {'choix': 'reponse', 'cout': 10, 'nouveau': 'x'},
        ],
        'futur': 42,
      });
      expect(e.echanges.single.choix, 'reponse');
    });
  });

  group('MachineTirage.fromJson', () {
    test('figure inconnue gardée telle quelle', () {
      final t = MachineTirage.fromJson({..._tirage, 'figure': 'quadruple'});
      expect(t.figure, 'quadruple');
    });

    for (final n in [0, 2, 4]) {
      test('cartes de longueur $n lève FormatException', () {
        expect(
          () => MachineTirage.fromJson({
            ..._tirage,
            'cartes': List.filled(n, 'le_fou'),
          }),
          throwsFormatException,
        );
      });
    }

    test('cartes absentes lève FormatException', () {
      final j = {..._tirage}..remove('cartes');
      expect(() => MachineTirage.fromJson(j), throwsFormatException);
    });
  });

  group('MachineResultat.fromJson', () {
    test('tirage à plat dans la réponse', () {
      final r = MachineResultat.fromJson({
        ..._tirage,
        'jetons': 13,
        'deja_joue': true,
        'inconnu': 1,
      });
      expect(r.tirage.cartes, hasLength(3));
      expect(r.tirage.gain, 1);
      expect(r.jetons, 13);
      expect(r.dejaJoue, isTrue);
    });

    test('série et bonus de série lus ; absents : null et 0', () {
      final r = MachineResultat.fromJson({
        ..._tirage,
        'gain': 0,
        'jetons': 18,
        'deja_joue': false,
        'serie': {'jours': 7, 'objectif': 7, 'bonus': 5},
        'bonus_serie': 5,
      });
      expect(r.tirage.gain, 0);
      expect(r.serie?.jours, 7);
      expect(r.serie?.objectif, 7);
      expect(r.bonusSerie, 5);
      final sans = MachineResultat.fromJson({
        ..._tirage,
        'jetons': 1,
        'deja_joue': false,
      });
      expect(sans.serie, isNull);
      expect(sans.bonusSerie, 0);
    });

    test('cartes invalides lève FormatException', () {
      expect(
        () => MachineResultat.fromJson({
          ..._tirage,
          'cartes': ['le_fou'],
          'jetons': 1,
          'deja_joue': false,
        }),
        throwsFormatException,
      );
    });
  });

  group('MachineEchangeResultat.fromJson', () {
    test('lit choix, jetons et deja_fait', () {
      final r = MachineEchangeResultat.fromJson({
        'choix': 'tirage',
        'jetons': 3,
        'deja_fait': false,
        'extra': true,
      });
      expect(r.choix, 'tirage');
      expect(r.jetons, 3);
      expect(r.dejaFait, isFalse);
    });
  });
}
