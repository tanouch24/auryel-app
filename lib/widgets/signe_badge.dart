import 'package:flutter/material.dart';

import '../data/discovery_quiz.dart' show kZodiacGlyphs;
import '../screens/onboarding/discovery_quiz_screen.dart'
    show kSymbolFontFallback;
import '../theme/auryel_theme.dart';

/// Visuel du signe (03/12/2026) : le symbole doré dans un médaillon rond,
/// à côté de l'horoscope. Rien n'est affiché si le signe est inconnu.
class SigneBadge extends StatelessWidget {
  const SigneBadge({super.key, required this.sign, this.size = 44});

  final String? sign;
  final double size;

  static String? glyphe(String? sign) {
    if (sign == null) return null;
    final s = sign.trim();
    for (final e in kZodiacGlyphs.entries) {
      if (e.key.toLowerCase() == s.toLowerCase()) return e.value;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final g = glyphe(sign);
    if (g == null) return const SizedBox.shrink();
    return Container(
      key: const Key('signe-badge'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AuryelColors.backgroundMid,
        border: Border.all(color: AuryelColors.hairlineGold, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AuryelColors.gold.withValues(alpha: 0.18),
            blurRadius: 16,
          ),
        ],
      ),
      alignment: Alignment.center,
      // Police AuryelZodiaque embarquée (via kSymbolFontFallback) : symbole
      // doré partout. Sans elle, Android l'affiche en émoji violet.
      child: Text(
        g,
        style: AuryelText.displaySerif(
          fontSize: size * 0.5,
          color: AuryelColors.goldLight,
          height: 1.1,
        ).copyWith(fontFamilyFallback: kSymbolFontFallback),
      ),
    );
  }
}
