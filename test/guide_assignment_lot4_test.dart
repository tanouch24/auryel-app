import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/guide_assignment.dart';
import 'package:auryel/data/portrait_variant.dart';
import 'package:auryel/widgets/advisors_carousel.dart';

void main() {
  const engine = GuideAssignmentEngine();

  test('même prénom et même date : toujours le même guide', () {
    final first = engine.assign(
      birthDate: DateTime(1990, 5, 17),
      firstName: 'Nina',
    );
    final second = engine.assign(
      birthDate: DateTime(1990, 5, 17),
      firstName: ' nina ',
    );
    expect(first.guideKey, second.guideKey);
    expect(first.portraitVariantId, second.portraitVariantId);
    expect(first.reason, contains('slot='));
  });

  test('les dix guides sont atteignables, sans hasard ni questionnaire', () {
    final reached = <String>{};
    for (var month = 1; month <= 12; month++) {
      for (var day = 1; day <= 28; day++) {
        reached.add(
          engine.assign(birthDate: DateTime(1990, month, day)).guideKey,
        );
      }
    }
    expect(reached, {for (final advisor in kAdvisors) advisor.guideKey});
  });

  test('portrait variant belongs to its guide and does not change persona', () {
    for (final advisor in kAdvisors) {
      final variant = portraitVariantFor(advisor.guideKey, null)!;
      expect(variant.guideKey, advisor.guideKey);
      expect(variant.id, '${advisor.guideKey}_01');
    }
    expect(portraitVariantFor('selena', 'luna_01')!.guideKey, 'selena');
  });
}
