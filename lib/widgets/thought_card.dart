import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../data/daily_thought.dart';
import '../theme/auryel_theme.dart';
import '../config/app_mode.dart';

/// Fiche « Pensée du jour » dessinée dans l'app (09/10/2026), à la place des
/// visuels WEBP figés. Même rendu à l'écran et dans l'image partagée
/// (9:16, exportée en 1080 × 1920 par [capturePng]). Aucune date affichée.
class ThoughtCard extends StatelessWidget {
  const ThoughtCard({super.key, required this.thought, this.boundaryKey});

  final DailyThought thought;

  /// Clé du [RepaintBoundary] capturé pour le partage.
  final GlobalKey? boundaryKey;

  static const double aspectRatio = 1080 / 1920;
  static const double _designWidth = 1080;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: boundaryKey,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: _designWidth,
            height: _designWidth / aspectRatio,
            child: _CardBody(thought: thought),
          ),
        ),
      ),
    );
  }

  /// PNG 1080 px de large, ou `null` (le partage retombe alors sur le texte).
  static Future<Uint8List?> capturePng(GlobalKey key) async {
    try {
      final obj = key.currentContext?.findRenderObject();
      if (obj is! RenderRepaintBoundary) return null;
      final logicalWidth = obj.size.width;
      if (logicalWidth <= 0) return null;
      final ratio = (_designWidth / logicalWidth).clamp(1.0, 6.0);
      final ui.Image image = await obj
          .toImage(pixelRatio: ratio)
          .timeout(const Duration(seconds: 2));
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        return bytes?.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } catch (_) {
      return null;
    }
  }
}

class _CardBody extends StatelessWidget {
  const _CardBody({required this.thought});

  final DailyThought thought;

  @override
  Widget build(BuildContext context) {
    final phrase = thought.phrase;
    final phraseSize = phrase.length > 90
        ? 70.0
        : phrase.length > 60
        ? 80.0
        : 92.0;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1B1238), Color(0xFF130D24), Color(0xFF0D0916)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Halo doré discret derrière la phrase.
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.18),
                  radius: 0.75,
                  colors: [Color(0x332A1F5C), Color(0x00000000)],
                ),
              ),
            ),
          ),
          const Positioned.fill(child: CustomPaint(painter: _StarsPainter())),
          Padding(
            padding: const EdgeInsets.fromLTRB(110, 170, 110, 150),
            child: Column(
              children: [
                Text(
                  'AURYEL',
                  style: AuryelText.displaySerif(
                    fontSize: 54,
                    weight: 600,
                    letterSpacing: 26,
                    color: AuryelColors.goldLight,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'PENSÉE DU JOUR',
                  style: AuryelText.body(
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 9,
                    color: AuryelColors.textMuted,
                  ),
                ),
                const Spacer(flex: 3),
                const _Ornament(),
                const SizedBox(height: 70),
                Text(
                  phrase,
                  textAlign: TextAlign.center,
                  style: AuryelText.displaySerif(
                    fontSize: phraseSize,
                    weight: 500,
                    height: 1.18,
                    color: AuryelColors.textCream,
                  ),
                ),
                const SizedBox(height: 70),
                Container(
                  width: 160,
                  height: 2,
                  color: AuryelColors.gold.withValues(alpha: 0.7),
                ),
                const SizedBox(height: 60),
                Text(
                  thought.interpretation,
                  textAlign: TextAlign.center,
                  style: AuryelText.quote(
                    fontSize: 44,
                    color: AuryelColors.textSecondary.withValues(alpha: 0.86),
                  ).copyWith(height: 1.42),
                ),
                const Spacer(flex: 4),
                Text(
                  'Partage-la à quelqu’un qui en a besoin.',
                  textAlign: TextAlign.center,
                  style: AuryelText.quote(
                    fontSize: 36,
                    color: AuryelColors.goldLight,
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  pourIphone('auryelvoyance.com', 'AURYEL'),
                  style: AuryelText.body(
                    fontSize: 26,
                    letterSpacing: 3,
                    color: AuryelColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Ornament extends StatelessWidget {
  const _Ornament();

  @override
  Widget build(BuildContext context) {
    Widget line() => Container(
      width: 120,
      height: 2,
      color: AuryelColors.gold.withValues(alpha: 0.55),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        line(),
        const SizedBox(width: 26),
        Transform.rotate(
          angle: math.pi / 4,
          child: Container(width: 22, height: 22, color: AuryelColors.gold),
        ),
        const SizedBox(width: 26),
        line(),
      ],
    );
  }
}

/// Ciel étoilé déterministe (même rendu à chaque capture).
class _StarsPainter extends CustomPainter {
  const _StarsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(7);
    final paint = Paint();
    for (var i = 0; i < 90; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      final r = 1.2 + random.nextDouble() * 2.6;
      paint.color = Colors.white.withValues(
        alpha: 0.18 + random.nextDouble() * 0.45,
      );
      canvas.drawCircle(Offset(x, y), r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
