import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../theme/auryel_theme.dart';
import 'explorer_hero_video.dart';
import 'explorer_screen_controls.dart';

/// Section d'un résultat Explorer (style premium partagé par les six
/// expériences) : filet or fin, intitulé en capitales or espacées, texte
/// lisible. Le contenu est rendu tel que le serveur le fournit.
class ExplorerResultSection extends StatelessWidget {
  const ExplorerResultSection({
    super.key,
    required this.title,
    required this.text,
    this.emptyPlaceholder,
  });

  final String title;
  final String text;

  /// Texte affiché si [text] est vide (`null` = section masquée).
  final String? emptyPlaceholder;

  @override
  Widget build(BuildContext context) {
    final body = text.trim().isEmpty ? emptyPlaceholder : text.trim();
    if (body == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 1, color: AuryelColors.hairlineGold),
          const SizedBox(height: 14),
          Text(
            title.toUpperCase(),
            style: AuryelText.overline(color: AuryelColors.goldLight)
                .copyWith(fontSize: 10, letterSpacing: 2.2),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: AuryelText.bodyText(color: AuryelColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// En-tête immersif d'une expérience : la vidéo d'ambiance sur toute la
/// largeur, fondue dans le fond, avec le titre serif et la promesse posés
/// dessus. Le bouton retour est superposé (aucune barre d'app).
class ExplorerHero extends StatelessWidget {
  const ExplorerHero({
    super.key,
    required this.experienceType,
    required this.title,
    required this.subtitle,
    this.showVideo = true,
    this.height = 420,
  });

  final String experienceType;
  final String title;
  final String subtitle;

  /// `false` tant que la restauration d'un résultat n'est pas résolue (évite
  /// de lancer la vidéo pour rien) : l'image fixe s'affiche à la place.
  final bool showVideo;
  final double height;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 700;
    final h = compact ? height * 0.78 : height;
    return SizedBox(
      height: h,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/explorer/poster_$experienceType.jpg',
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                const ColoredBox(color: AuryelColors.surface),
          ),
          if (showVideo)
            ExplorerHeroVideo(
              experienceType: experienceType,
              height: h,
              decorated: false,
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.22, 0.6, 1],
                colors: [
                  Color(0x99120E17),
                  Color(0x00120E17),
                  Color(0x66120E17),
                  AuryelColors.backgroundDeep,
                ],
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: AuryelText.displaySerif(fontSize: 36, height: 1.05),
                ),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  style: AuryelText.quote(
                    fontSize: 18,
                    color: AuryelColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Positioned(
            top: 4,
            left: 6,
            child: SafeArea(child: ExplorerBackButton()),
          ),
        ],
      ),
    );
  }
}

/// Encart de conseils (verre dépoli, liseré fin) : une ligne par conseil.
class ExplorerTipCard extends StatelessWidget {
  const ExplorerTipCard({super.key, required this.title, required this.tips});

  final String title;
  final List<(IconData, String)> tips;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
    decoration: BoxDecoration(
      color: AuryelColors.glassSurface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AuryelColors.glassBorder),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: AuryelText.overline(color: AuryelColors.goldLight)
              .copyWith(fontSize: 10, letterSpacing: 2.2),
        ),
        const SizedBox(height: 12),
        for (final (icon, text) in tips)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PhosphorIcon(icon, size: 18, color: AuryelColors.goldLight),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: AuryelText.body(
                      fontSize: 14,
                      height: 1.4,
                      color: AuryelColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Note de confidentialité discrète avec cadenas.
class ExplorerPrivacyNote extends StatelessWidget {
  const ExplorerPrivacyNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.only(top: 1),
        child: PhosphorIcon(
          PhosphorIconsLight.lockSimple,
          size: 14,
          color: AuryelColors.textMuted,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: AuryelText.body(
            fontSize: 12,
            height: 1.4,
            color: AuryelColors.textMuted,
          ),
        ),
      ),
    ],
  );
}

/// En-tête d'un résultat : bandeau image de l'expérience fondu dans le fond,
/// intitulé or, titre serif et, si présente, la phrase clé en citation.
class ExplorerResultHeader extends StatelessWidget {
  const ExplorerResultHeader({
    super.key,
    required this.experienceType,
    required this.label,
    required this.title,
    this.quote,
  });

  final String experienceType;
  final String label;
  final String title;
  final String? quote;

  @override
  Widget build(BuildContext context) {
    final q = quote?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 230,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/images/explorer/share_$experienceType.jpg',
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Image.asset(
                  'assets/images/explorer/poster_$experienceType.jpg',
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const ColoredBox(color: AuryelColors.surface),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, 0.3, 1],
                    colors: [
                      Color(0x99120E17),
                      Color(0x33120E17),
                      AuryelColors.backgroundDeep,
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                bottom: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label.toUpperCase(),
                      style: AuryelText.overline(color: AuryelColors.goldLight)
                          .copyWith(fontSize: 10, letterSpacing: 2.6),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      style: AuryelText.displaySerif(
                        fontSize: 32,
                        height: 1.08,
                      ),
                    ),
                  ],
                ),
              ),
              const Positioned(
                top: 4,
                left: 6,
                child: SafeArea(child: ExplorerBackButton()),
              ),
            ],
          ),
        ),
        if (q.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '« $q »',
                  style: AuryelText.quote(
                    fontSize: 23,
                    color: AuryelColors.textCream,
                  ),
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),
      ],
    );
  }
}

/// Lien discret vers la dernière lecture enregistrée : l'expérience s'ouvre
/// toujours sur son entrée, l'ancien résultat reste à un geste.
class ExplorerLastReadingLink extends StatelessWidget {
  const ExplorerLastReadingLink({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton.icon(
      onPressed: onTap,
      icon: const PhosphorIcon(
        PhosphorIconsLight.clockCounterClockwise,
        size: 17,
        color: AuryelColors.goldLight,
      ),
      label: const Text('Revoir ma dernière lecture'),
    ),
  );
}
