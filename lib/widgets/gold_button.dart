import 'package:flutter/material.dart';

import '../theme/auryel_theme.dart';

/// Bouton or plein partagé par les écrans d'onboarding — action premium,
/// bien visible. (Widget nouveau, indépendant des boutons déjà en place
/// dans `advisor_detail_screen.dart` pour ne
/// rien risquer sur l'existant.)
class AuryelGoldButton extends StatelessWidget {
  const AuryelGoldButton({
    super.key,
    required this.label,
    required this.onTap,
    this.enabled = true,
    this.height = 56,
  });

  final String label;
  final VoidCallback onTap;
  final bool enabled;

  /// Hauteur du bouton (56 par défaut ; plus fin sur l'accueil).
  final double height;

  @override
  Widget build(BuildContext context) {
    // Style « métal » de la direction premium (08/10/2026) : pilule,
    // dégradé vertical clair -> or, reflet fin, ombre douce.
    final radius = BorderRadius.circular(28);
    // L'ombre est peinte HORS du Material : dans l'Ink, elle était coupée
    // au rectangle du bouton et dessinait un rectangle sombre à angles droits.
    return SizedBox(
      width: double.infinity,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: AuryelColors.gold.withValues(alpha: 0.22),
                    blurRadius: 24,
                    offset: const Offset(0, 9),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              gradient: enabled ? AuryelColors.goldMetalGradient : null,
              color: enabled ? null : AuryelColors.surfaceLight,
              borderRadius: radius,
              border: Border.all(
                color: enabled
                    ? const Color(0x66FFF3D6)
                    : AuryelColors.warmBorder,
              ),
            ),
            child: InkWell(
              borderRadius: radius,
              onTap: enabled ? onTap : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: AuryelText.body(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: enabled
                          ? AuryelColors.backgroundDeep
                          : AuryelColors.textMuted,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
