import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../theme/auryel_theme.dart';
import 'gold_button.dart';
import 'premium_decor.dart';

// Briques du quiz de découverte et des activations (22/10/2026) : coquille
// avec barre de progression, page de question, grandes cartes de choix,
// apparition en cascade. Couleurs : jetons `AuryelColors` uniquement.

/// Coquille : fond nuit étoilé, en-tête (retour + barre de progression) et
/// contenu. [progress] entre 0 et 1, `null` = pas de barre.
class QuizShell extends StatelessWidget {
  const QuizShell({super.key, required this.child, this.progress, this.onBack});

  final Widget child;
  final double? progress;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      resizeToAvoidBottomInset: true,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: AuryelColors.backgroundGradient,
        ),
        child: Stack(
          children: [
            const Positioned.fill(child: NightSkyBackground()),
            SafeArea(
              child: Column(
                children: [
                  SizedBox(
                    height: 52,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 56,
                          child: onBack == null
                              ? null
                              : IconButton(
                                  key: const Key('quiz-back'),
                                  tooltip: 'Retour',
                                  onPressed: onBack,
                                  icon: const PhosphorIcon(
                                    PhosphorIconsLight.arrowLeft,
                                    size: 21,
                                    color: AuryelColors.textMuted,
                                  ),
                                ),
                        ),
                        Expanded(
                          child: progress == null
                              ? const SizedBox.shrink()
                              : QuizProgressBar(value: progress!),
                        ),
                        const SizedBox(width: 56),
                      ],
                    ),
                  ),
                  Expanded(child: child),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Barre fine or, animée à chaque étape.
class QuizProgressBar extends StatelessWidget {
  const QuizProgressBar({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Progression',
      value: '${(value.clamp(0, 1) * 100).round()} %',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          height: 4,
          child: Stack(
            children: [
              const Positioned.fill(
                child: ColoredBox(color: AuryelColors.glassBorder),
              ),
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: value.clamp(0, 1)),
                  duration: const Duration(milliseconds: 520),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: v,
                      heightFactor: 1,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: AuryelColors.goldMetalGradient,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Page d'une question : titre serif, sous-titre, contenu défilant, puis
/// bouton or et lien secondaire fixés en bas.
class QuizPage extends StatelessWidget {
  const QuizPage({
    super.key,
    this.overline,
    this.title,
    this.subtitle,
    required this.child,
    this.ctaLabel,
    this.ctaKey,
    this.onCta,
    this.ctaEnabled = true,
    this.secondaryLabel,
    this.secondaryKey,
    this.onSecondary,
    this.centered = false,
    this.footer,
  });

  /// Bloc fixé au-dessus du bouton (cases à cocher de l'accord…).
  final Widget? footer;

  final String? overline;
  final String? title;
  final String? subtitle;
  final Widget child;
  final String? ctaLabel;
  final Key? ctaKey;
  final VoidCallback? onCta;
  final bool ctaEnabled;
  final String? secondaryLabel;
  final Key? secondaryKey;
  final VoidCallback? onSecondary;

  /// Contenu centré verticalement (révélations, activations).
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final align = centered ? TextAlign.center : TextAlign.start;
    final cross = centered
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.stretch;
    final heading = <Widget>[
      if (overline != null) ...[
        Text(
          overline!,
          textAlign: align,
          style: AuryelText.overline(color: AuryelColors.goldLight)
              .copyWith(letterSpacing: 2.6),
        ),
        const SizedBox(height: 10),
      ],
      if (title != null)
        Text(
          title!,
          textAlign: align,
          style: AuryelText.displaySerif(fontSize: 33, height: 1.1),
        ),
      if (subtitle != null) ...[
        const SizedBox(height: 10),
        Text(
          subtitle!,
          textAlign: align,
          style: AuryelText.quote(
            fontSize: 18.5,
            color: AuryelColors.textSecondary,
          ),
        ),
      ],
      if (title != null || subtitle != null) const SizedBox(height: 26),
    ];
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: centered ? constraints.maxHeight - 24 : 0,
                ),
                child: Column(
                  mainAxisAlignment: centered
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  crossAxisAlignment: cross,
                  children: [...heading, child],
                ),
              ),
            ),
          ),
        ),
        if (ctaLabel != null || secondaryLabel != null || footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (footer != null) ...[footer!, const SizedBox(height: 14)],
                if (ctaLabel != null)
                  AuryelGoldButton(
                    key: ctaKey,
                    label: ctaLabel!,
                    enabled: ctaEnabled,
                    onTap: onCta ?? () {},
                  ),
                if (secondaryLabel != null)
                  Padding(
                    padding: EdgeInsets.only(top: ctaLabel == null ? 0 : 4),
                    child: TextButton(
                      key: secondaryKey,
                      onPressed: onSecondary,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(120, 44),
                      ),
                      child: Text(
                        secondaryLabel!,
                        style: AuryelText.body(
                          fontSize: 14.5,
                          color: AuryelColors.textMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Grande carte de choix (liste) : icône dans un cercle, libellé, pastille.
class QuizChoiceCard extends StatelessWidget {
  const QuizChoiceCard({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.hint,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: AnimatedScale(
        scale: selected ? 1.02 : 1,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              constraints: const BoxConstraints(minHeight: 70),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: selected
                    ? AuryelColors.gold.withValues(alpha: 0.12)
                    : AuryelColors.glassSurface,
                borderRadius: radius,
                border: Border.all(
                  color: selected
                      ? AuryelColors.goldLight
                      : AuryelColors.glassBorder,
                  width: selected ? 1.4 : 1,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AuryelColors.gold.withValues(alpha: 0.18),
                          blurRadius: 22,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  _IconMedal(icon: icon, selected: selected, size: 44),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: AuryelText.body(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w600,
                            color: AuryelColors.textCream,
                          ),
                        ),
                        if (hint != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            hint!,
                            style: AuryelText.body(
                              fontSize: 12.5,
                              color: AuryelColors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _Tick(selected: selected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grande tuile carrée (grille des thèmes) : icône en haut, libellé dessous.
class QuizTile extends StatelessWidget {
  const QuizTile({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.wide = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  /// Tuile pleine largeur : icône et libellé côte à côte.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(24);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: AnimatedScale(
        scale: selected ? 1.03 : 1,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: selected
                      ? [
                          AuryelColors.gold.withValues(alpha: 0.20),
                          AuryelColors.gold.withValues(alpha: 0.06),
                        ]
                      : [
                          AuryelColors.haloViolet.withValues(alpha: 0.22),
                          AuryelColors.glassSurface,
                        ],
                ),
                borderRadius: radius,
                border: Border.all(
                  color: selected
                      ? AuryelColors.goldLight
                      : AuryelColors.glassBorder,
                  width: selected ? 1.4 : 1,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AuryelColors.gold.withValues(alpha: 0.2),
                          blurRadius: 24,
                        ),
                      ]
                    : null,
              ),
              child: Flex(
                direction: wide ? Axis.horizontal : Axis.vertical,
                crossAxisAlignment: wide
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                mainAxisAlignment: wide
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.spaceBetween,
                children: [
                  _IconMedal(icon: icon, selected: selected, size: 46),
                  if (wide) const SizedBox(width: 16),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.displaySerif(
                        fontSize: 25,
                        weight: 600,
                        color: selected
                            ? AuryelColors.goldLight
                            : AuryelColors.textCream,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IconMedal extends StatelessWidget {
  const _IconMedal({
    required this.icon,
    required this.selected,
    required this.size,
  });

  final IconData icon;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: selected ? AuryelColors.goldMetalGradient : null,
        color: selected ? null : AuryelColors.glassSurface,
        border: Border.all(
          color: selected ? AuryelColors.goldLight : AuryelColors.hairlineGold,
        ),
      ),
      child: Center(
        child: PhosphorIcon(
          icon,
          size: size * 0.48,
          color: selected
              ? AuryelColors.backgroundDeep
              : AuryelColors.goldLight,
        ),
      ),
    );
  }
}

class _Tick extends StatelessWidget {
  const _Tick({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AuryelColors.goldLight : Colors.transparent,
        border: Border.all(
          color: selected ? AuryelColors.goldLight : AuryelColors.glassBorder,
          width: 1.4,
        ),
      ),
      child: selected
          ? const Center(
              child: PhosphorIcon(
                PhosphorIconsBold.check,
                size: 12,
                color: AuryelColors.backgroundDeep,
              ),
            )
          : null,
    );
  }
}

/// Apparition en cascade (fondu + légère montée). Animation finie : les
/// tests peuvent attendre la fin (`pumpAndSettle`).
class QuizEntrance extends StatefulWidget {
  const QuizEntrance({super.key, this.index = 0, required this.child});

  final int index;
  final Widget child;

  @override
  State<QuizEntrance> createState() => _QuizEntranceState();
}

class _QuizEntranceState extends State<QuizEntrance>
    with SingleTickerProviderStateMixin {
  static const _stepMs = 70;
  static const _runMs = 420;
  late final AnimationController _c;
  late final Animation<double> _t;

  @override
  void initState() {
    super.initState();
    final delay = (widget.index * _stepMs).clamp(0, 600);
    final total = delay + _runMs;
    _c = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    )..forward();
    _t = CurvedAnimation(
      parent: _c,
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _t.value,
        child: Transform.translate(
          offset: Offset(0, (1 - _t.value) * 18),
          child: child,
        ),
      ),
    );
  }
}

/// Médaillon rond lumineux (icône d'activation, signe, cadeau…).
class QuizMedallion extends StatelessWidget {
  const QuizMedallion({super.key, required this.child, this.size = 132});

  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 1.5,
      height: size * 1.5,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 1.5,
            height: size * 1.5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  AuryelColors.haloViolet.withValues(alpha: 0.75),
                  AuryelColors.haloViolet.withValues(alpha: 0),
                ],
              ),
            ),
          ),
          Container(
            width: size * 1.18,
            height: size * 1.18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AuryelColors.hairlineGold.withValues(alpha: 0.5),
              ),
            ),
          ),
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AuryelColors.backgroundMid,
              border: Border.all(color: AuryelColors.hairlineGold, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: AuryelColors.gold.withValues(alpha: 0.16),
                  blurRadius: 30,
                ),
              ],
            ),
            child: Center(child: child),
          ),
        ],
      ),
    );
  }
}
