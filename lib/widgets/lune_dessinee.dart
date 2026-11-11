// 11/11/2026 : la phase de lune est dessinée (trait or) au lieu d'une
// émoticône, jugée « pas pro » par Nathanyel.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/auryel_theme.dart';

/// Lune dessinée selon [fraction] (0 = nouvelle lune, 0,5 = pleine lune).
class LuneDessinee extends StatelessWidget {
  const LuneDessinee({super.key, required this.fraction, this.taille = 22});

  final double fraction;
  final double taille;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: taille,
    child: CustomPaint(painter: _LunePainter(fraction % 1.0)),
  );
}

class _LunePainter extends CustomPainter {
  _LunePainter(this.f);

  final double f;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    final disque = Rect.fromCircle(center: c, radius: r);
    // Fond du disque (partie dans l'ombre) et contour or.
    canvas.drawCircle(
      c,
      r,
      Paint()..color = AuryelColors.gold.withValues(alpha: 0.10),
    );
    // Partie éclairée : un demi-disque (droite en croissance, gauche en
    // décroissance) refermé par le terminateur (demi-ellipse).
    final croissante = f < 0.5;
    final eclaire = (1 - math.cos(2 * math.pi * f)) / 2; // 0 -> 1 -> 0
    final rx = r * (1 - 2 * eclaire).abs();
    final ellipse = Rect.fromCenter(center: c, width: rx * 2, height: r * 2);
    final sens = eclaire < 0.5 ? -math.pi : math.pi;
    final chemin = Path()
      ..addArc(disque, croissante ? -math.pi / 2 : math.pi / 2, math.pi)
      ..arcTo(ellipse, croissante ? math.pi / 2 : -math.pi / 2, sens, false)
      ..close();
    if (eclaire > 0.02) {
      canvas.save();
      canvas.clipPath(Path()..addOval(disque));
      canvas.drawPath(chemin, Paint()..color = AuryelColors.goldLight);
      canvas.restore();
    }
    canvas.drawCircle(
      c,
      r - 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AuryelColors.gold.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(_LunePainter old) => old.f != f;
}
