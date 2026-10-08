import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../theme/auryel_theme.dart';

// Décor « premium » partagé (accueil, révélation du guide, partage) : fond
// nuit étoilé, portrait du guide en arche, séparateur étoilé.

/// Fond : halo violet très doux en haut + quelques étoiles fixes.
class NightSkyBackground extends StatelessWidget {
  const NightSkyBackground({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.62),
                radius: 0.95,
                colors: [
                  AuryelColors.haloViolet.withValues(alpha: 0.42),
                  AuryelColors.haloViolet.withValues(alpha: 0.12),
                  Colors.transparent,
                ],
                stops: const [0, 0.5, 1],
              ),
            ),
          ),
        ),
        const Positioned.fill(child: CustomPaint(painter: _StarsPainter())),
      ],
    ),
  );
}

class _StarsPainter extends CustomPainter {
  const _StarsPainter();

  // Positions relatives (x, y, rayon, opacité) — fixes, pas d'aléatoire.
  static const _stars = <List<double>>[
    [0.10, 0.06, 0.9, 0.55],
    [0.90, 0.05, 1.2, 0.7],
    [0.82, 0.17, 0.8, 0.45],
    [0.14, 0.24, 1.1, 0.5],
    [0.94, 0.31, 0.9, 0.55],
    [0.06, 0.40, 0.8, 0.4],
    [0.50, 0.03, 0.7, 0.45],
    [0.28, 0.13, 0.6, 0.35],
    [0.73, 0.10, 0.7, 0.45],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final s in _stars) {
      paint.color = AuryelColors.textCream.withValues(alpha: s[3]);
      canvas.drawCircle(
        Offset(s[0] * size.width, s[1] * size.height),
        s[2],
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Portrait du guide dans une arche : liseré or + second liseré extérieur
/// fin + lueur violette.
class GuideArch extends StatelessWidget {
  const GuideArch({
    super.key,
    required this.portraitAsset,
    this.maxWidth = 240,
  });

  final String portraitAsset;

  /// Largeur maximale du portrait (hors liseré extérieur).
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    // Taille tirée de l'écran (pas de LayoutBuilder : l'arche doit pouvoir
    // vivre sous un IntrinsicHeight). Bornée aussi par la hauteur : le CTA
    // doit rester visible sans défiler, y compris sur les petits téléphones.
    return Builder(
      builder: (context) {
        final screen = MediaQuery.sizeOf(context);
        final width =
            [(screen.width - 48) * 0.6, screen.height * 0.26, maxWidth]
                .reduce((a, b) => a < b ? a : b)
                .clamp(maxWidth < 120.0 ? maxWidth : 120.0, maxWidth);
        final height = width * 1.2;
        const gap = 9.0;
        final outer = BorderRadius.only(
          topLeft: Radius.circular((width + gap * 2) / 2),
          topRight: Radius.circular((width + gap * 2) / 2),
          bottomLeft: const Radius.circular(24),
          bottomRight: const Radius.circular(24),
        );
        final inner = BorderRadius.only(
          topLeft: Radius.circular(width / 2),
          topRight: Radius.circular(width / 2),
          bottomLeft: const Radius.circular(16),
          bottomRight: const Radius.circular(16),
        );
        return Container(
          width: width + gap * 2,
          height: height + gap * 2,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: outer,
            border: Border.all(color: AuryelColors.hairlineGold),
          ),
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              borderRadius: inner,
              border: Border.all(color: AuryelColors.goldLight, width: 1.4),
              boxShadow: [
                BoxShadow(
                  color: AuryelColors.haloViolet.withValues(alpha: 0.55),
                  blurRadius: 60,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: inner,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: AuryelColors.surface),
                  Image.asset(
                    portraitAsset,
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -0.2),
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.62, 1],
                        colors: [Colors.transparent, Color(0x99120E17)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Séparateur : deux filets or et une petite étoile à quatre branches.
class StarOrnament extends StatelessWidget {
  const StarOrnament({super.key});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Container(height: 1, color: AuryelColors.hairlineGold)),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: PhosphorIcon(
          PhosphorIconsFill.sparkle,
          size: 13,
          color: AuryelColors.goldLight,
        ),
      ),
      Expanded(child: Container(height: 1, color: AuryelColors.hairlineGold)),
    ],
  );
}
