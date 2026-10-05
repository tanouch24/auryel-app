import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/auryel_profile_signals.dart';
import 'package:auryel/data/guide_assignment.dart';
import 'package:auryel/data/portrait_variant.dart';
import 'package:auryel/widgets/advisors_carousel.dart';

void main() {
  const engine = GuideAssignmentEngine();

  test('same profile always produces the same guide and variant', () {
    const signals = AuryelProfileSignals(
      primaryNeed: 'comprendre',
      tonePreference: 'douceur',
    );
    final first = engine.assign(
      signals: signals,
      birthDate: DateTime(1990, 5, 17),
    );
    final second = engine.assign(
      signals: signals,
      birthDate: DateTime(1990, 5, 17),
    );
    expect(first.guideKey, second.guideKey);
    expect(first.portraitVariantId, second.portraitVariantId);
    expect(first.reason, contains('slot='));
  });

  test('all ten real guides are reachable without randomness', () {
    final reached = <String>{};
    for (var day = 1; day <= 31; day++) {
      for (final need in const [
        'comprendre',
        'decider',
        'avancer',
        'etre_ecoute',
      ]) {
        for (final tone in const ['douceur', 'franchise', 'equilibre']) {
          reached.add(
            engine
                .assign(
                  signals: AuryelProfileSignals(
                    primaryNeed: need,
                    tonePreference: tone,
                  ),
                  birthDate: DateTime(1990, 1, day),
                )
                .guideKey,
          );
        }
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
