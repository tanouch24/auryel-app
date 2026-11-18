// Icônes « gravure dorée » d'Auryel (18/11/2026, style A choisi par
// Nathanyel) : trait doré fin avec de petits détails, façon vieilles cartes
// de tarot gravées, pour remplacer les icônes génériques (et l'étincelle
// « IA »). Dessinées en code (aucune image, aucune dépendance) : nettes à
// toutes les tailles, couleur au choix, version « active » plus marquée.

import 'dart:math' as math;

import 'package:flutter/material.dart';

enum IconeAuryel {
  accueil,
  tirages,
  monJour,
  consultation,
  tarifs,
  ciel,
  carteDuJour,
  ouiNon,
  pensee,
  etoile,
  lotus,
  couronne,
  coeur,
  profil,
  partager,
  flamme,
  cadenas,
  citation,
  carnet,
  mainCoeur,
}

class IconeGravee extends StatelessWidget {
  const IconeGravee(
    this.icone, {
    super.key,
    this.taille = 24,
    this.couleur,
    this.active = false,
  });

  final IconeAuryel icone;
  final double taille;
  final Color? couleur;

  /// Onglet sélectionné : trait plus marqué et léger fond doré.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = couleur ?? IconTheme.of(context).color ?? const Color(0xFFD6B46A);
    return Semantics(
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: taille,
        child: CustomPaint(
          painter: _Graveur(icone, c, active),
          isComplex: false,
        ),
      ),
    );
  }
}

class _Graveur extends CustomPainter {
  _Graveur(this.icone, this.couleur, this.active);

  final IconeAuryel icone;
  final Color couleur;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    // Tout est dessiné dans une grille de 48 × 48.
    final k = 48 / size.width;
    canvas.scale(size.width / 48, size.height / 48);
    // Épaisseurs en unités de grille, jamais plus fines qu'à l'écran
    // (trait principal ≥ 1,5 px, détails ≥ 0,8 px) pour rester lisibles
    // en petit (barre d'onglets).
    final trait = Paint()
      ..color = couleur
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(active ? 2.4 : 1.9, (active ? 2.0 : 1.5) * k)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fin = Paint()
      ..color = couleur.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, 0.8 * k)
      ..strokeCap = StrokeCap.round;
    final efface = Paint()..blendMode = BlendMode.clear;
    final teinte = Paint()
      ..color = couleur.withValues(alpha: active ? 0.38 : 0)
      ..style = PaintingStyle.fill;
    final plein = Paint()
      ..color = couleur
      ..style = PaintingStyle.fill;

    void forme(Path p) {
      if (active) canvas.drawPath(p, teinte);
      canvas.drawPath(p, trait);
    }

    switch (icone) {
      case IconeAuryel.accueil:
        // Maison au toit pointu, porte en arche, petite étoile au fronton.
        final murs = Path()
          ..moveTo(12, 21)
          ..lineTo(12, 41)
          ..lineTo(36, 41)
          ..lineTo(36, 21);
        final toit = Path()
          ..moveTo(7, 23)
          ..lineTo(24, 8)
          ..lineTo(41, 23);
        final porte = Path()
          ..moveTo(20, 41)
          ..lineTo(20, 32)
          ..arcToPoint(const Offset(28, 32), radius: const Radius.circular(4))
          ..lineTo(28, 41);
        forme(
          Path()
            ..moveTo(12, 21)
            ..lineTo(24, 10.5)
            ..lineTo(36, 21)
            ..lineTo(36, 41)
            ..lineTo(12, 41)
            ..close(),
        );
        canvas.drawPath(murs, trait);
        canvas.drawPath(toit, trait);
        canvas.drawPath(porte, fin);
        canvas.drawLine(const Offset(15, 22), const Offset(24, 14), fin);
        _etoile(canvas, const Offset(24, 19), 2.6, plein);
      case IconeAuryel.tirages:
        // Trois cartes en éventail, cadres intérieurs fins ; chaque carte
        // cache celle de dessous (calque + effacement).
        canvas.saveLayer(const Rect.fromLTWH(-8, -8, 64, 64), Paint());
        for (final angle in [-0.42, 0.42, 0.0]) {
          canvas.save();
          canvas.translate(24, 40);
          canvas.rotate(angle);
          final carte = RRect.fromLTRBR(
            -8,
            -32,
            8,
            -6,
            const Radius.circular(2.2),
          );
          canvas.drawRRect(carte, efface);
          if (active) canvas.drawRRect(carte, teinte);
          canvas.drawRRect(carte, trait);
          canvas.drawRRect(
            RRect.fromLTRBR(-5.5, -29.5, 5.5, -8.5, const Radius.circular(1.4)),
            fin,
          );
          canvas.restore();
        }
        _etoile(canvas, const Offset(24, 21), 3.4, plein);
        canvas.restore();
      case IconeAuryel.monJour:
        // Soleil gravé : disque, cercle intérieur, rayons longs et courts.
        forme(
          Path()
            ..addOval(Rect.fromCircle(center: const Offset(24, 24), radius: 8)),
        );
        canvas.drawCircle(const Offset(24, 24), 4.5, fin);
        for (var i = 0; i < 12; i++) {
          final a = i * math.pi / 6;
          final long = i.isEven;
          final d0 = 11.5, d1 = long ? 21.0 : 16.5;
          canvas.drawLine(
            Offset(24 + d0 * math.cos(a), 24 + d0 * math.sin(a)),
            Offset(24 + d1 * math.cos(a), 24 + d1 * math.sin(a)),
            long ? trait : fin,
          );
        }
      case IconeAuryel.consultation:
        // Bulle de parole avec un croissant de lune gravé à l'intérieur.
        final bulle = Path()
          ..moveTo(10, 9)
          ..lineTo(38, 9)
          ..arcToPoint(const Offset(43, 14), radius: const Radius.circular(5))
          ..lineTo(43, 29)
          ..arcToPoint(const Offset(38, 34), radius: const Radius.circular(5))
          ..lineTo(21, 34)
          ..lineTo(12, 41)
          ..lineTo(13, 34)
          ..lineTo(10, 34)
          ..arcToPoint(const Offset(5, 29), radius: const Radius.circular(5))
          ..lineTo(5, 14)
          ..arcToPoint(const Offset(10, 9), radius: const Radius.circular(5))
          ..close();
        forme(bulle);
        _croissant(canvas, const Offset(25, 21.5), 7.5, fin);
        _etoile(canvas, const Offset(31, 17), 1.6, plein);
      case IconeAuryel.tarifs:
        // Étiquette ancienne : pointe, œillet, filet intérieur.
        final etiquette = Path()
          ..moveTo(26, 6)
          ..lineTo(42, 6)
          ..lineTo(42, 22)
          ..lineTo(22, 42)
          ..lineTo(6, 26)
          ..close();
        forme(etiquette);
        canvas.drawPath(
          Path()
            ..moveTo(27.5, 9.5)
            ..lineTo(38.5, 9.5)
            ..lineTo(38.5, 20.5)
            ..lineTo(22, 37)
            ..lineTo(11, 26)
            ..close(),
          fin,
        );
        canvas.drawCircle(const Offset(34, 14), 2.4, trait);
      case IconeAuryel.ciel:
        // Croissant de lune hachuré et petite étoile.
        final lune = Path()
          ..moveTo(28, 7)
          ..arcToPoint(
            const Offset(28, 41),
            radius: const Radius.circular(17),
            largeArc: true,
            clockwise: false,
          )
          ..arcToPoint(const Offset(28, 7), radius: const Radius.circular(22))
          ..close();
        forme(lune);
        canvas.drawLine(const Offset(13, 19), const Offset(9.5, 21), fin);
        canvas.drawLine(const Offset(12, 26), const Offset(8, 27), fin);
        canvas.drawLine(const Offset(13.5, 33), const Offset(10, 35.5), fin);
        _etoile(canvas, const Offset(37, 15), 3.4, plein);
      case IconeAuryel.carteDuJour:
        // Une carte de tarot, cadre intérieur, étoile à 5 branches.
        final carte = RRect.fromLTRBR(13, 6, 35, 42, const Radius.circular(3));
        if (active) canvas.drawRRect(carte, teinte);
        canvas.drawRRect(carte, trait);
        canvas.drawRRect(
          RRect.fromLTRBR(16.5, 9.5, 31.5, 38.5, const Radius.circular(2)),
          fin,
        );
        _etoile5(canvas, const Offset(24, 23), 6.5, trait);
      case IconeAuryel.ouiNon:
        // Deux cartes inclinées : un cercle (oui), une croix (non).
        canvas.saveLayer(const Rect.fromLTWH(-8, -8, 64, 64), Paint());
        for (final (angle, dx) in [(-0.2, -7.0), (0.2, 7.0)]) {
          canvas.save();
          canvas.translate(24 + dx, 24);
          canvas.rotate(angle);
          final carte = RRect.fromLTRBR(
            -8,
            -14,
            8,
            14,
            const Radius.circular(2.2),
          );
          canvas.drawRRect(carte, efface);
          if (active) canvas.drawRRect(carte, teinte);
          canvas.drawRRect(carte, trait);
          if (dx < 0) {
            canvas.drawCircle(Offset.zero, 3.6, fin);
          } else {
            canvas.drawLine(const Offset(-3, -3), const Offset(3, 3), fin);
            canvas.drawLine(const Offset(3, -3), const Offset(-3, 3), fin);
          }
          canvas.restore();
        }
        canvas.restore();
      case IconeAuryel.pensee:
        // Plume d'écriture : tige, barbes fines, petite goutte d'encre.
        final plume = Path()
          ..moveTo(12, 38)
          ..cubicTo(14, 24, 24, 11, 39, 7)
          ..cubicTo(36, 20, 27, 31, 14, 36);
        forme(plume);
        canvas.drawLine(const Offset(12, 38), const Offset(31, 16), fin);
        for (final t in [0.35, 0.5, 0.65]) {
          final x = 12 + (31 - 12) * t, y = 38 + (16 - 38) * t;
          canvas.drawLine(Offset(x, y), Offset(x + 3.5, y + 1.5), fin);
        }
        canvas.drawLine(const Offset(12, 38), const Offset(9, 42), trait);
        canvas.drawCircle(const Offset(8, 43.5), 1.2, plein);
      case IconeAuryel.etoile:
        // Étoile à 5 branches gravée (remplace l'étincelle). En très petit
        // (séparateurs, puces), une étoile pleine reste nette.
        if (size.width < 16) {
          _etoile5(canvas, const Offset(24, 25), 20, plein);
          break;
        }
        _etoile5(
          canvas,
          const Offset(24, 25),
          17,
          trait,
          teinte: active ? teinte : null,
        );
        _etoile5(canvas, const Offset(24, 25), 9, fin);
      case IconeAuryel.couronne:
        // Couronne à trois pointes, perles aux sommets, bandeau gravé.
        final c = Path()
          ..moveTo(9, 36)
          ..lineTo(6, 15)
          ..lineTo(16, 24)
          ..lineTo(24, 10)
          ..lineTo(32, 24)
          ..lineTo(42, 15)
          ..lineTo(39, 36)
          ..close();
        forme(c);
        canvas.drawLine(const Offset(9, 41), const Offset(39, 41), trait);
        canvas.drawLine(
          const Offset(10.5, 31.5),
          const Offset(37.5, 31.5),
          fin,
        );
        for (final o in const [Offset(6, 13), Offset(24, 8), Offset(42, 13)]) {
          canvas.drawCircle(o, 2.2, plein);
        }
        _etoile(canvas, const Offset(24, 25), 2.6, plein);
      case IconeAuryel.coeur:
        // Cœur gravé ; « actif » (aimé) : plein.
        final h = Path()
          ..moveTo(24, 40)
          ..cubicTo(14, 33, 6, 26, 6, 18)
          ..cubicTo(6, 12, 10.5, 8, 15.5, 8)
          ..cubicTo(19.5, 8, 22.5, 10.5, 24, 14)
          ..cubicTo(25.5, 10.5, 28.5, 8, 32.5, 8)
          ..cubicTo(37.5, 8, 42, 12, 42, 18)
          ..cubicTo(42, 26, 34, 33, 24, 40)
          ..close();
        if (active) canvas.drawPath(h, plein);
        canvas.drawPath(h, trait);
        if (!active) {
          canvas.drawPath(
            Path()
              ..moveTo(11, 18)
              ..cubicTo(11, 14.5, 13, 12.5, 16, 12.5),
            fin,
          );
        }
      case IconeAuryel.profil:
        // Médaillon : cercle, tête, épaules, filet intérieur.
        forme(
          Path()..addOval(
            Rect.fromCircle(center: const Offset(24, 24), radius: 18),
          ),
        );
        canvas.drawCircle(const Offset(24, 24), 15, fin);
        canvas.drawCircle(const Offset(24, 19.5), 5.5, trait);
        canvas.drawPath(
          Path()
            ..moveTo(13.5, 36)
            ..cubicTo(15.5, 29.5, 19.5, 27.5, 24, 27.5)
            ..cubicTo(28.5, 27.5, 32.5, 29.5, 34.5, 36),
          trait,
        );
      case IconeAuryel.partager:
        // Coffret ouvert et flèche qui s'envole.
        forme(
          Path()
            ..moveTo(17, 20)
            ..lineTo(11, 20)
            ..lineTo(11, 41)
            ..lineTo(37, 41)
            ..lineTo(37, 20)
            ..lineTo(31, 20),
        );
        canvas.drawLine(
          const Offset(14.5, 37.5),
          const Offset(33.5, 37.5),
          fin,
        );
        canvas.drawLine(const Offset(24, 30), const Offset(24, 6), trait);
        canvas.drawPath(
          Path()
            ..moveTo(17, 13)
            ..lineTo(24, 6)
            ..lineTo(31, 13),
          trait,
        );
      case IconeAuryel.flamme:
        // Flamme et sa flamme intérieure ; « active » : pleine.
        final f = Path()
          ..moveTo(24, 42)
          ..cubicTo(15, 42, 10, 35.5, 10, 28.5)
          ..cubicTo(10, 20, 17, 16, 18, 7)
          ..cubicTo(23, 11, 25, 15, 25, 20)
          ..cubicTo(27.5, 18.5, 29, 16, 29.5, 13.5)
          ..cubicTo(35, 18, 38, 23.5, 38, 28.5)
          ..cubicTo(38, 35.5, 33, 42, 24, 42)
          ..close();
        canvas.saveLayer(const Rect.fromLTWH(-8, -8, 64, 64), Paint());
        if (active) canvas.drawPath(f, plein);
        canvas.drawPath(f, trait);
        final interieur = Path()
          ..moveTo(24, 38)
          ..cubicTo(20, 38, 18, 35, 18, 32)
          ..cubicTo(18, 28, 21.5, 26.5, 23, 22.5)
          ..cubicTo(27, 26, 30, 29, 30, 32)
          ..cubicTo(30, 35, 28, 38, 24, 38)
          ..close();
        canvas.drawPath(
          interieur,
          active ? (Paint()..blendMode = BlendMode.dstOut) : fin,
        );
        canvas.restore();
      case IconeAuryel.cadenas:
        // Cadenas : anse, corps, trou de serrure.
        canvas.drawPath(
          Path()
            ..moveTo(16, 22)
            ..lineTo(16, 16)
            ..arcToPoint(const Offset(32, 16), radius: const Radius.circular(8))
            ..lineTo(32, 22),
          trait,
        );
        forme(
          Path()..addRRect(
            RRect.fromLTRBR(10, 22, 38, 42, const Radius.circular(3.5)),
          ),
        );
        canvas.drawCircle(const Offset(24, 30), 2.6, plein);
        canvas.drawLine(const Offset(24, 31), const Offset(24, 36.5), trait);
      case IconeAuryel.citation:
        // Guillemets ouvrants (deux gouttes pleines).
        for (final dx in const [0.0, 17.0]) {
          final g = Path()
            ..addOval(Rect.fromCircle(center: Offset(14 + dx, 27), radius: 6.5))
            ..moveTo(8 + dx, 26)
            ..cubicTo(8 + dx, 18, 12 + dx, 13, 19 + dx, 11)
            ..lineTo(19.5 + dx, 14)
            ..cubicTo(15 + dx, 16, 13 + dx, 19, 13 + dx, 22)
            ..close();
          canvas.drawPath(g, plein);
        }
      case IconeAuryel.carnet:
        // Carnet relié : couverture, reliure, lignes, signet.
        forme(
          Path()..addRRect(
            RRect.fromLTRBR(11, 6, 38, 42, const Radius.circular(3)),
          ),
        );
        canvas.drawLine(const Offset(16, 6), const Offset(16, 42), trait);
        for (final y in const [16.0, 22.0, 28.0]) {
          canvas.drawLine(Offset(21, y), Offset(33, y), fin);
        }
        canvas.drawPath(
          Path()
            ..moveTo(29, 6)
            ..lineTo(29, 13)
            ..lineTo(31.5, 11)
            ..lineTo(34, 13)
            ..lineTo(34, 6),
          fin,
        );
      case IconeAuryel.mainCoeur:
        // Main ouverte qui porte un petit cœur.
        final coeur = Path()
          ..moveTo(24, 24)
          ..cubicTo(19, 20.5, 16, 17.5, 16, 14)
          ..cubicTo(16, 11, 18, 9, 20.5, 9)
          ..cubicTo(22, 9, 23.3, 10, 24, 11.5)
          ..cubicTo(24.7, 10, 26, 9, 27.5, 9)
          ..cubicTo(30, 9, 32, 11, 32, 14)
          ..cubicTo(32, 17.5, 29, 20.5, 24, 24)
          ..close();
        canvas.drawPath(coeur, active ? plein : trait);
        final main = Path()
          ..moveTo(6, 30)
          ..lineTo(13, 30)
          ..cubicTo(17, 30, 19, 33, 23, 33)
          ..lineTo(29, 33)
          ..moveTo(18, 36.5)
          ..lineTo(30, 36.5)
          ..cubicTo(33, 36.5, 37, 31, 42, 28)
          ..moveTo(6, 30)
          ..lineTo(6, 41)
          ..lineTo(13, 41)
          ..cubicTo(19, 43, 27, 43, 31, 41)
          ..lineTo(42, 34);
        canvas.drawPath(main, trait);
      case IconeAuryel.lotus:
        // Lotus : pétale central, deux pétales latéraux, ligne d'eau.
        final centre = Path()
          ..moveTo(24, 36)
          ..cubicTo(17, 29, 18, 17, 24, 9)
          ..cubicTo(30, 17, 31, 29, 24, 36)
          ..close();
        final gauche = Path()
          ..moveTo(24, 36)
          ..cubicTo(14, 36, 7, 28, 6, 19)
          ..cubicTo(13, 20, 19, 25, 22, 31);
        final droite = Path()
          ..moveTo(24, 36)
          ..cubicTo(34, 36, 41, 28, 42, 19)
          ..cubicTo(35, 20, 29, 25, 26, 31);
        forme(gauche);
        forme(droite);
        forme(centre);
        canvas.drawLine(const Offset(24, 15), const Offset(24, 31), fin);
        canvas.drawLine(const Offset(9, 41), const Offset(39, 41), trait);
        canvas.drawLine(const Offset(15, 44.5), const Offset(33, 44.5), fin);
    }
  }

  /// Petite étoile à 4 branches très fines (ornement de fronton).
  void _etoile(Canvas canvas, Offset c, double r, Paint p) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r * 0.28, c.dy - r * 0.28)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx + r * 0.28, c.dy + r * 0.28)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r * 0.28, c.dy + r * 0.28)
      ..lineTo(c.dx - r, c.dy)
      ..lineTo(c.dx - r * 0.28, c.dy - r * 0.28)
      ..close();
    canvas.drawPath(path, p);
  }

  void _etoile5(Canvas canvas, Offset c, double r, Paint p, {Paint? teinte}) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final rayon = i.isEven ? r : r * 0.42;
      final a = -math.pi / 2 + i * math.pi / 5;
      final pt = Offset(c.dx + rayon * math.cos(a), c.dy + rayon * math.sin(a));
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    path.close();
    if (teinte != null) canvas.drawPath(path, teinte);
    canvas.drawPath(path, p);
  }

  void _croissant(Canvas canvas, Offset c, double r, Paint p) {
    final path = Path()
      ..moveTo(c.dx + r * 0.3, c.dy - r)
      ..arcToPoint(
        Offset(c.dx + r * 0.3, c.dy + r),
        radius: Radius.circular(r),
        largeArc: true,
        clockwise: false,
      )
      ..arcToPoint(
        Offset(c.dx + r * 0.3, c.dy - r),
        radius: Radius.circular(r * 0.78),
        largeArc: true,
      );
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_Graveur old) =>
      old.icone != icone || old.couleur != couleur || old.active != active;
}
