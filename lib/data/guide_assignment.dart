import 'auryel_profile_signals.dart';
import 'portrait_variant.dart';
import '../widgets/advisors_carousel.dart';

class GuideAssignmentResult {
  const GuideAssignmentResult({
    required this.guideKey,
    required this.portraitVariantId,
    required this.reason,
  });

  final String guideKey;
  final String portraitVariantId;
  final String reason;
}

/// Attribution courte, stable et explicable. Aucun hasard, LLM ou score
/// psychologique : le registre des dix guides reste la source de vérité.
class GuideAssignmentEngine {
  const GuideAssignmentEngine();

  GuideAssignmentResult assign({
    required AuryelProfileSignals signals,
    required DateTime birthDate,
  }) {
    const needs = <String, int>{
      'comprendre': 0,
      'decider': 1,
      'avancer': 2,
      'etre_ecoute': 3,
    };
    const tones = <String, int>{'douceur': 0, 'franchise': 1, 'equilibre': 2};
    final needIndex = needs[signals.primaryNeed] ?? 0;
    final toneIndex = tones[signals.tonePreference] ?? 0;
    final slot =
        (needIndex * 3 + toneIndex * 2 + birthDate.day) % kAdvisors.length;
    final advisor = kAdvisors[slot];
    final variant = portraitVariantFor(advisor.guideKey, null)!;
    return GuideAssignmentResult(
      guideKey: advisor.guideKey,
      portraitVariantId: variant.id,
      reason:
          'need=${signals.primaryNeed};tone=${signals.tonePreference};'
          'birth_day=${birthDate.day};slot=$slot',
    );
  }
}
