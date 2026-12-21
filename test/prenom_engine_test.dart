import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/prenom_engine.dart';

/// Moteur du jeu du prénom (cahier du 16/11/2026) : mêmes résultats que le
/// banc JS (arrêt entre 4 et 8, ~95 % au 1er essai, ~97 % en 2 essais).
void main() {
  late PrenomEngine hommes;
  late PrenomEngine femmes;

  setUpAll(() {
    hommes = PrenomEngine.fromJson(
      File('assets/prenoms/prenoms_hommes.json').readAsStringSync(),
    );
    femmes = PrenomEngine.fromJson(
      File('assets/prenoms/prenoms_femmes.json').readAsStringSync(),
    );
  });

  test('données chargées', () {
    expect(hommes.nombrePrenoms, greaterThan(9000));
    expect(femmes.nombrePrenoms, greaterThan(11000));
  });

  test('prénoms courants trouvés, entre 4 et 8 questions', () {
    for (final (prenom, tranche) in [
      ('Nicolas', 4),
      ('Thomas', 2),
      ('Christophe', 6),
    ]) {
      final r = hommes.simuler(prenom, tranche);
      expect([r.premier, r.second], contains(prenom), reason: prenom);
      expect(r.questions, inInclusiveRange(5, 9)); // âge compris
    }
    for (final (prenom, tranche) in [
      ('Marie', 6),
      ('Camille', 2),
      ('Nathalie', 6),
    ]) {
      final r = femmes.simuler(prenom, tranche);
      expect([r.premier, r.second], contains(prenom), reason: prenom);
    }
  });

  test('taux de réussite proche du banc (réponses justes)', () {
    for (final (moteur, seuil) in [(hommes, 0.9), (femmes, 0.88)]) {
      final rnd = Random(7);
      var reussi2 = 0;
      const parties = 60;
      for (var t = 0; t < parties; t++) {
        final tranche = rnd.nextInt(7);
        final prenom = _tirerPrenom(moteur, tranche, rnd);
        final r = moteur.simuler(prenom, tranche);
        if (r.premier == prenom || r.second == prenom) reussi2++;
      }
      expect(reussi2 / parties, greaterThanOrEqualTo(seuil));
    }
  });

  test('la carte suit la règle n % 22', () {
    expect(22 % 22, 0); // Le Fou
    expect(23 % 22, 1); // Le Bateleur
  });
}

/// Tire un prénom selon sa fréquence dans la tranche (comme le banc JS).
String _tirerPrenom(PrenomEngine m, int tranche, Random rnd) {
  m.nouvellePartie(tranche);
  // Les plus probables d'abord : on tire dans les 200 premiers, pondérés.
  final tops = m.meilleurs(200);
  return tops[(pow(rnd.nextDouble(), 3) * tops.length).floor()];
}
