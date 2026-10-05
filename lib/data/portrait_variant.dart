import '../widgets/advisors_carousel.dart';

/// Apparence visuelle d'un guide. Cette identité ne change ni la persona,
/// ni la voix, ni la mémoire des consultations.
class PortraitVariant {
  const PortraitVariant({
    required this.id,
    required this.guideKey,
    required this.assetPath,
  });

  final String id;
  final String guideKey;
  final String assetPath;
}

/// Registre extensible. Les variantes actuellement disponibles réutilisent
/// les portraits existants ; aucune image artificielle n'est créée ici.
final Map<String, List<PortraitVariant>> portraitVariantsByGuide = {
  for (final advisor in kAdvisors)
    advisor.guideKey: [
      PortraitVariant(
        id: '${advisor.guideKey}_01',
        guideKey: advisor.guideKey,
        assetPath: advisor.assetPath,
      ),
    ],
};

PortraitVariant? portraitVariantFor(String guideKey, String? variantId) {
  final variants = portraitVariantsByGuide[guideKey];
  if (variants == null || variants.isEmpty) return null;
  for (final variant in variants) {
    if (variant.id == variantId) return variant;
  }
  return variants.first;
}

String? defaultPortraitVariantId(String guideKey) {
  final variants = portraitVariantsByGuide[guideKey];
  return variants == null || variants.isEmpty ? null : variants.first.id;
}
