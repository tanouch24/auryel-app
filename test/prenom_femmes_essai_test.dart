import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/prenom_engine.dart';

/// Contrôle demandé par le cahier (16/11/2026) avant la mise en ligne :
/// au moins 50 parties côté femmes, 10 par tranche d'âge, réponses justes,
/// prénoms tirés selon leur fréquence réelle (INSEE). Objectif : 90 % en
/// 2 essais au moins.
void main() {
  test('femmes : 70 parties (10 par tranche), au moins 90 % en 2 essais', () {
    final m = PrenomEngine.fromJson(
      File('assets/prenoms/prenoms_femmes.json').readAsStringSync(),
    );
    final rnd = Random(2026);
    final lignes = <String>[];
    var premier = 0, deux = 0, total = 0, questions = 0;
    for (var t = 0; t < PrenomEngine.nbTranches; t++) {
      var p1 = 0, p2 = 0;
      for (var k = 0; k < 10; k++) {
        final prenom = m.tirerPrenom(t, rnd);
        final r = m.simuler(prenom, t);
        final ok1 = r.premier == prenom;
        final ok2 = ok1 || r.second == prenom;
        if (ok1) p1++;
        if (ok2) p2++;
        questions += r.questions;
        lignes.add(
          '| ${PrenomEngine.tranchesAge[t]} | $prenom | ${r.premier} | ${r.second} | ${r.questions} | ${ok1
              ? '1er essai'
              : ok2
              ? '2e essai'
              : 'raté'} |',
        );
      }
      premier += p1;
      deux += p2;
      total += 10;
      lignes.add(
        '| **${PrenomEngine.tranchesAge[t]}** | | | | | **$p1/10 au 1er, $p2/10 en 2 essais** |',
      );
    }
    // ignore: avoid_print
    print(
      'RESULTAT femmes : $premier/$total au 1er essai, $deux/$total en 2 essais, '
      '${(questions / total).toStringAsFixed(1)} questions (âge compris)',
    );
    // ignore: avoid_print
    print(lignes.join('\n'));
    expect(deux / total, greaterThanOrEqualTo(0.9));
  });
}
