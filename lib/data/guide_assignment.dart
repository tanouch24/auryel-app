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

  /// Attribution DÉTERMINISTE à partir du prénom et de la date de naissance
  /// (08/10/2026 : plus de questionnaire « besoin / ton »).
  GuideAssignmentResult assign({
    required DateTime birthDate,
    String? firstName,
  }) {
    final name = (firstName ?? '').trim().toLowerCase();
    final nameSeed = name.codeUnits.fold<int>(0, (sum, c) => sum + c);
    final slot =
        (birthDate.day + birthDate.month * 3 + nameSeed) % kAdvisors.length;
    final advisor = kAdvisors[slot];
    final variant = portraitVariantFor(advisor.guideKey, null)!;
    return GuideAssignmentResult(
      guideKey: advisor.guideKey,
      portraitVariantId: variant.id,
      reason:
          'birth=${birthDate.month}-${birthDate.day};'
          'name_seed=$nameSeed;slot=$slot',
    );
  }
}
