import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/prenom_engine.dart';

/// Âge en 5 choix (au lieu de 8) : le taux en 2 essais reste au-dessus de 90 %.
void main() {
  test('âges larges : hommes et femmes, au moins 90 % en 2 essais', () {
    for (final f in ['prenoms_hommes', 'prenoms_femmes']) {
      final m = PrenomEngine.fromJson(
        File('assets/prenoms/$f.json').readAsStringSync(),
      );
      final rnd = Random(11);
      var ok1 = 0, ok2 = 0, total = 0, q = 0;
      for (var t = 0; t < PrenomEngine.nbTranches; t++) {
        final groupe = PrenomEngine.agesLarges
            .firstWhere((g) => g.$2.contains(t))
            .$2;
        for (var k = 0; k < 15; k++) {
          final prenom = m.tirerPrenom(t, rnd);
          final key = PrenomEngine.normaliser(prenom);
          final lettres = key.replaceAll(RegExp(r'[^A-Z]'), '');
          m.nouvellePartieTranches(groupe);
          while (!m.doitSArreter) {
            final qq = m.meilleureQuestion();
            if (qq < 0) break;
            m.repondre(qq, m.questions[qq].repondre(lettres, key));
          }
          final top = m.meilleurs(2);
          if (top[0] == prenom) ok1++;
          if (top.contains(prenom)) ok2++;
          q += m.questionsPosees + 1;
          total++;
        }
      }
      // ignore: avoid_print
      print(
        '$f : $ok1/$total au 1er, $ok2/$total en 2 essais, ${(q / total).toStringAsFixed(1)} questions',
      );
      expect(ok2 / total, greaterThanOrEqualTo(0.9));
    }
  });
}
