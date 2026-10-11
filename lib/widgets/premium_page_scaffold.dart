import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../theme/auryel_theme.dart';
import 'premium_decor.dart';

/// Page intérieure « premium » Auryel : fond nuit étoilé, barre transparente
/// avec retour Phosphor et titre discret. Le contenu est placé sous la barre
/// (SafeArea), sans fond Material par défaut.
class PremiumPageScaffold extends StatelessWidget {
  const PremiumPageScaffold({
    super.key,
    required this.body,
    this.title,
    this.actions,
    this.bottom,
  });

  final Widget body;
  final String? title;
  final List<Widget>? actions;

  /// Élément fixé en bas (ex. bandeau), hors zone défilante.
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.maybeOf(context)?.canPop() ?? false;
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        leading: canPop
            ? IconButton(
                tooltip: 'Retour',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const PhosphorIcon(
                  PhosphorIconsRegular.arrowLeft,
                  size: 21,
                  color: AuryelColors.textSecondary,
                ),
              )
            : null,
        title: title == null
            ? null
            : Text(
                title!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AuryelText.body(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.textCream,
                  letterSpacing: 0.2,
                ),
              ),
        actions: actions,
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            bottom: bottom == null,
            child: bottom == null
                ? body
                : Column(
                    children: [
                      Expanded(child: body),
                      bottom!,
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// En-tête éditorial : surtitre or espacé + titre Cormorant.
class PremiumPageHeading extends StatelessWidget {
  const PremiumPageHeading({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.textAlign = TextAlign.start,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final cross = textAlign == TextAlign.center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;
    return Column(
      crossAxisAlignment: cross,
      children: [
        Text(
          eyebrow.toUpperCase(),
          textAlign: textAlign,
          style: AuryelText.overline(color: AuryelColors.goldLight)
              .copyWith(fontSize: 10, letterSpacing: 2.6),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          textAlign: textAlign,
          style: AuryelText.displaySerif(fontSize: 30, height: 1.08),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            textAlign: textAlign,
            style: AuryelText.body(
              fontSize: 14,
              height: 1.45,
              color: AuryelColors.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

/// Indicateur de chargement aux couleurs Auryel.
class PremiumLoader extends StatelessWidget {
  const PremiumLoader({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: AuryelColors.goldLight,
          ),
        ),
        if (label != null) ...[
          const SizedBox(height: 14),
          Text(
            label!,
            textAlign: TextAlign.center,
            style: AuryelText.body(
              fontSize: 13.5,
              color: AuryelColors.textMuted,
            ),
          ),
        ],
      ],
    ),
  );
}

/// Carte « verre » discrète (fond blanc 4 %, liseré 8 %).
class PremiumGlassCard extends StatelessWidget {
  const PremiumGlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return Padding(
      padding: margin,
      child: Material(
        color: AuryelColors.glassSurface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: AuryelColors.glassBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
