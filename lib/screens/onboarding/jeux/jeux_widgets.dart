// Briques visuelles des jeux d'accueil (prénom, nombre, carte) et du
// parcours « Je cherche l'amour » (17/11/2026) : mêmes écrans, mêmes boutons.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../data/tarot_deck.dart';
import '../../../theme/auryel_theme.dart';
import '../../../widgets/tarot_card_back.dart';

class JeuEcran extends StatelessWidget {
  const JeuEcran({
    super.key,
    required this.surTitre,
    required this.bas,
    this.titre,
    this.texte,
    this.image,
    this.centre,
    this.progression,
  });

  final String surTitre;
  final String? titre;
  final String? texte;
  final String? image;
  final Widget? centre;
  final Widget? progression;
  final Widget bas;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (progression != null) ...[progression!, const SizedBox(height: 18)],
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    surTitre,
                    textAlign: TextAlign.center,
                    style: AuryelText.overline(color: AuryelColors.gold),
                  ),
                  if (image != null) ...[
                    const SizedBox(height: 18),
                    Text(
                      image!,
                      textAlign: TextAlign.center,
                      style: jeuSerif(
                        fontSize: 21,
                        color: AuryelColors.goldLight,
                        height: 1.3,
                      ),
                    ),
                  ],
                  if (titre != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      titre!,
                      textAlign: TextAlign.center,
                      style: jeuSerif(fontSize: 30, height: 1.15),
                    ),
                  ],
                  if (centre != null) ...[const SizedBox(height: 26), centre!],
                  if (texte != null) ...[
                    const SizedBox(height: 18),
                    Text(
                      texte!,
                      textAlign: TextAlign.center,
                      style: AuryelText.body(
                        fontSize: 16,
                        height: 1.5,
                        color: AuryelColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      bas,
    ],
  );
}

class JeuChoix extends StatelessWidget {
  const JeuChoix({
    super.key,
    required this.label,
    required this.onTap,
    this.choisi = false,
  });
  final String label;
  final VoidCallback onTap;
  final bool choisi;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 54,
    width: double.infinity,
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        side: BorderSide(
          color: choisi ? AuryelColors.gold : AuryelColors.hairlineGold,
          width: choisi ? 1.6 : 1,
        ),
        backgroundColor: choisi
            ? AuryelColors.gold.withValues(alpha: 0.16)
            : AuryelColors.glassSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: AuryelText.body(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: choisi ? AuryelColors.goldLight : AuryelColors.textCream,
        ),
      ),
    ),
  );
}

class JeuPastille extends StatelessWidget {
  const JeuPastille({
    super.key,
    required this.label,
    required this.onTap,
    this.pleineLargeur = false,
  });
  final String label;
  final VoidCallback onTap;

  /// Dans une grille à colonnes égales : texte centré, 48 de haut au moins.
  final bool pleineLargeur;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(22),
    child: Container(
      constraints: pleineLargeur
          ? const BoxConstraints(minHeight: 48)
          : const BoxConstraints(),
      alignment: pleineLargeur ? Alignment.center : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: AuryelText.body(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AuryelColors.textCream,
        ),
      ),
    ),
  );
}

class JeuProgression extends StatelessWidget {
  const JeuProgression({super.key, required this.fait, required this.total});
  final int fait;
  final int total;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 1; i <= total; i++)
        Container(
          width: 22,
          height: 3,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: i <= fait ? AuryelColors.gold : AuryelColors.glassBorder,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ],
  );
}

class JeuReflexion extends StatelessWidget {
  const JeuReflexion({super.key, required this.texte});
  final String texte;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 17/11/2026 (relecture visuelle) : plus grand, trait plus épais.
        const SizedBox(
          width: 56,
          height: 56,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: AuryelColors.gold,
          ),
        ),
        const SizedBox(height: 26),
        Text(
          texte,
          textAlign: TextAlign.center,
          style: jeuSerif(fontSize: 24, color: AuryelColors.goldLight),
        ),
      ],
    ),
  );
}

class JeuGrille extends StatelessWidget {
  const JeuGrille({super.key, required this.nombres});
  final List<int> nombres;

  @override
  Widget build(BuildContext context) => GridView.count(
    crossAxisCount: 4,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    // 17/11/2026 (relecture visuelle) : cases plus hautes, chiffres plus
    // grands et plus clairs.
    mainAxisSpacing: 8,
    crossAxisSpacing: 8,
    childAspectRatio: 1.1,
    children: [
      for (final n in nombres)
        Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AuryelColors.glassSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AuryelColors.glassBorder),
          ),
          child: Text(
            '$n',
            style: jeuSerif(fontSize: 27, color: const Color(0xFFF2EAF6)),
          ),
        ),
    ],
  );
}

/// La carte apparaît de dos, puis se retourne.
class CarteRetournee extends StatefulWidget {
  const CarteRetournee({super.key, required this.carte});
  final TarotArcana carte;

  @override
  State<CarteRetournee> createState() => _CarteRetourneeState();
}

class _CarteRetourneeState extends State<CarteRetournee>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final a = _c.value * pi;
          final face = a > pi / 2;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateY(face ? a - pi : a),
            child: SizedBox(
              height: 288,
              child: face
                  ? Image.asset(widget.carte.assetPath, fit: BoxFit.contain)
                  : const TarotCardBack(),
            ),
          );
        },
      ),
      const SizedBox(height: 18),
      Text(
        widget.carte.name,
        key: const Key('jeux-carte-nom'),
        textAlign: TextAlign.center,
        style: jeuSerif(fontSize: 28, color: AuryelColors.goldLight),
      ),
    ],
  );
}

/// Police dorée avec des chiffres « droits » (1 et 11 lisibles, pas « I » / « II »).
TextStyle jeuSerif({
  double fontSize = 36,
  Color color = AuryelColors.textCream,
  double? height,
}) => AuryelText.displaySerif(
  fontSize: fontSize,
  color: color,
  height: height,
).copyWith(fontFeatures: const [FontFeature.liningFigures()]);

/// Fait apparaître [child] après [retard] (et le rend cliquable ensuite).
class JeuApparition extends StatefulWidget {
  const JeuApparition({super.key, required this.retard, required this.child});
  final Duration retard;
  final Widget child;

  @override
  State<JeuApparition> createState() => _ApparitionState();
}

class _ApparitionState extends State<JeuApparition> {
  bool _visible = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(widget.retard, () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: _visible ? 1 : 0,
    duration: const Duration(milliseconds: 450),
    child: IgnorePointer(ignoring: !_visible, child: widget.child),
  );
}
