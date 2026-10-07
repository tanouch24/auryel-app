import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../analytics/first_party_analytics.dart';
import '../data/explorer_experience.dart';
import '../theme/auryel_theme.dart';
import 'crystal_ball_screen.dart';
import 'compatibility_screen.dart';
import 'dreams_screen.dart';
import 'photo_explorer_screen.dart';
import 'tirage_screen.dart';

/// Catalogue Explorer : seules les expériences réellement disponibles sont
/// routées vers leurs parcours dédiés; les autres restent annoncées comme
/// bientôt disponibles.
class ExplorerScreen extends StatefulWidget {
  const ExplorerScreen({super.key});

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log('explorer_opened');
    });
  }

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
            for (final experience in kExplorerExperiences)
              _ExperienceTile(
                key: experience.sourceType == 'tarot'
                    ? const Key('explorer-tarot')
                    : ValueKey('explorer-${experience.sourceType}'),
                title: experience.title,
                subtitle: experience.subtitle,
                icon: experience.isAvailable
                    ? PhosphorIconsRegular.cardsThree
                    : PhosphorIconsRegular.sparkle,
                onTap: experience.isAvailable
                    ? () {
                        FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
                          'explorer_experience_opened',
                          properties: {'source_type': experience.sourceType},
                        );
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => switch (experience.sourceType) {
                              'tarot' => const TirageScreen(
                                explorerGeneration: true,
                              ),
                              'crystal_ball' => const CrystalBallScreen(),
                              'dreams' => const DreamsScreen(),
                              'compatibility' => const CompatibilityScreen(),
                              'palm' => const PhotoExplorerScreen(
                                experienceType: 'palm',
                              ),
                              'coffee' => const PhotoExplorerScreen(
                                experienceType: 'coffee',
                              ),
                              _ => const TirageScreen(explorerGeneration: true),
                            },
                          ),
                        );
                      }
                    : null,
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
