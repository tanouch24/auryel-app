// Fiches des guides (01/11/2026) : chaque guide a ses sujets, son style,
// 3 questions et un exemple de réponse ; aucun chiffre ni avis inventé.
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/guide_profiles.dart';
import 'package:auryel/widgets/advisors_carousel.dart';

void main() {
  test('les 10 guides ont une fiche complète', () {
    for (final a in kAdvisors) {
      final p = guideProfileOf(a.guideKey);
      expect(p, isNotNull, reason: a.guideKey);
      expect(p!.themes, isNotEmpty, reason: a.guideKey);
      expect(p.style, isNotEmpty, reason: a.guideKey);
      expect(p.questions, hasLength(3), reason: a.guideKey);
      expect(p.sample.length, greaterThan(40), reason: a.guideKey);
    }
  });

  test('sujets : uniquement des thèmes connus (ou tarot)', () {
    final known = {for (final t in kConsultThemes) t.key, 'tarot'};
    for (final p in kGuideProfiles.values) {
      expect(known.containsAll(p.themes), isTrue);
    }
  });

  test('chaque thème de l’onglet Consulter a au moins un guide', () {
    for (final key in [
      'amour',
      'ex',
      'travail',
      'argent',
      'decision',
      'tarot',
    ]) {
      expect(
        kGuideProfiles.values.any((p) => p.themes.contains(key)),
        isTrue,
        reason: key,
      );
    }
  });

  test('aucun faux compteur, note ni « avis » dans les fiches', () {
    final bad = RegExp(r'\d+\s*(avis|consultations|clients|%)|★|/5');
    for (final p in kGuideProfiles.values) {
      for (final text in [p.style, p.sample, ...p.questions]) {
        expect(bad.hasMatch(text), isFalse, reason: text);
      }
    }
  });

  test(
    'thèmes : phrase en brouillon terminée par un espace (jamais envoyée)',
    () {
      for (final t in kConsultThemes) {
        expect(t.phrase.endsWith('… '), isTrue, reason: t.key);
      }
    },
  );
}
