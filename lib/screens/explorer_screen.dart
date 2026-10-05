import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../theme/auryel_theme.dart';
import 'tirage_screen.dart';

/// Hub structurel des expériences. Seul le Tarot est branché dans ce lot ;
/// les autres entrées signalent explicitement leur état sans simuler un
/// backend ou un parcours incomplet.
class ExplorerScreen extends StatelessWidget {
  const ExplorerScreen({super.key});

  static const _comingSoon = <String>[
    'Boule de cristal',
    'Marc de café',
    'Lecture de la main',
    'Rêves',
    'Compatibilité',
    'À quoi ressemble ton âme sœur ?',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('explorer-screen'),
      decoration: const BoxDecoration(
        gradient: AuryelColors.backgroundGradient,
      ),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
          children: [
            Text('Explorer', style: AuryelText.display(fontSize: 28)),
            const SizedBox(height: 6),
            Text(
              'Choisis une expérience pour commencer.',
              style: AuryelText.body(color: AuryelColors.textMuted),
            ),
            const SizedBox(height: 22),
            _ExperienceTile(
              key: const Key('explorer-tarot'),
              title: 'Tarot',
              subtitle: 'Tirage de 3 cartes',
              icon: PhosphorIconsRegular.cardsThree,
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const TirageScreen())),
            ),
            for (final title in _comingSoon)
              _ExperienceTile(
                title: title,
                subtitle: 'Bientôt disponible',
                icon: PhosphorIconsRegular.sparkle,
              ),
          ],
        ),
      ),
    );
  }
}

class _ExperienceTile extends StatelessWidget {
  const _ExperienceTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      leading: Icon(icon, color: AuryelColors.goldLight),
      title: Text(title, style: AuryelText.body(fontWeight: FontWeight.w600)),
      subtitle: Text(
        subtitle,
        style: AuryelText.body(fontSize: 12, color: AuryelColors.textMuted),
      ),
      trailing: Icon(
        onTap == null
            ? PhosphorIconsRegular.lock
            : PhosphorIconsRegular.arrowRight,
        size: 18,
        color: AuryelColors.textMuted,
      ),
      onTap: onTap,
    );
  }
}
