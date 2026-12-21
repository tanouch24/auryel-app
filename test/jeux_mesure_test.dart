import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/analytics/jeux_mesure.dart';

/// 17/11/2026 : avant le compte, le serveur refuse `onboarding_step` sans
/// `index` (1 à 99). Toutes les étapes des jeux doivent en avoir un.
void main() {
  test('chaque étape mesurée a un index valable et un nom court', () {
    for (final e in kEtapesJeux.entries) {
      expect(e.value, inInclusiveRange(1, 99), reason: e.key);
      expect('jeu_${e.key}'.length, lessThanOrEqualTo(40), reason: e.key);
    }
  });

  test('toutes les étapes écrites dans les jeux sont connues', () {
    final sources = [
      'lib/screens/onboarding/jeux/jeux_onboarding_screen.dart',
      'lib/screens/onboarding/jeux/parcours_amour_screen.dart',
    ].map((p) => File(p).readAsStringSync()).join('\n');
    final litteraux = RegExp(r"_mesurer?\((?:context, )?'([a-z_]+)'")
        .allMatches(sources)
        .map((m) => m.group(1)!)
        .toSet();
    expect(litteraux, isNotEmpty);
    for (final e in litteraux) {
      expect(kEtapesJeux.containsKey(e), isTrue, reason: e);
    }
    for (final e in [
      'prenom_debut',
      'carte_debut',
      'portrait_pret',
      'portrait_echec',
      'arrivee_amour',
      'theme_theme_avenir',
      'fin',
    ]) {
      expect(kEtapesJeux.containsKey(e), isTrue, reason: e);
    }
  });
}
