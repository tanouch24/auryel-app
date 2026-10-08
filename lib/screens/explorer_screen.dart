import 'package:flutter/material.dart';

import '../analytics/first_party_analytics.dart';
import '../data/explorer_experience.dart';
import '../theme/auryel_theme.dart';
import '../widgets/premium_decor.dart';
import 'crystal_ball_screen.dart';
import 'compatibility_screen.dart';
import 'dreams_screen.dart';
import 'photo_explorer_screen.dart';
import 'tirage_screen.dart';

/// Catalogue Explorer : grille premium de cartes images (une image extraite
/// de la vidéo de chaque expérience). Seules les expériences réellement
/// disponibles sont affichées et routées ; les expériences « bientôt
/// disponibles » sont masquées au lancement (plan produit du 08/10/2026).
class ExplorerScreen extends StatefulWidget {
  const ExplorerScreen({super.key});

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen> {
  /// Ordre d'affichage : expériences photo d'abord (cœur du marketing).
  static const _order = <String>[
    'palm',
    'coffee',
    'compatibility',
    'tarot',
    'crystal_ball',
    'dreams',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log('explorer_opened');
    });
  }

  void _open(ExplorerExperience experience) {
    FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
      'explorer_experience_opened',
      properties: {'source_type': experience.sourceType},
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => switch (experience.sourceType) {
          'tarot' => const TirageScreen(explorerGeneration: true),
          'crystal_ball' => const CrystalBallScreen(),
          'dreams' => const DreamsScreen(),
          'compatibility' => const CompatibilityScreen(),
          'palm' => const PhotoExplorerScreen(experienceType: 'palm'),
          'coffee' => const PhotoExplorerScreen(experienceType: 'coffee'),
          _ => const TirageScreen(explorerGeneration: true),
        },
      ),
    );
  }

  int _rank(String type) {
    final i = _order.indexOf(type);
    return i < 0 ? _order.length : i;
  }

  @override
  Widget build(BuildContext context) {
    final experiences =
        kExplorerExperiences.where((e) => e.isAvailable).toList()
          ..sort((a, b) => _rank(a.sourceType) - _rank(b.sourceType));
    return Container(
      key: const Key('explorer-screen'),
      decoration: const BoxDecoration(
        gradient: AuryelColors.backgroundGradient,
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            bottom: false,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Explorer',
                          style: AuryelText.displaySerif(fontSize: 40),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Choisis une expérience pour commencer.',
                          style: AuryelText.quote(fontSize: 18),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          childAspectRatio: 0.72,
                        ),
                    delegate: SliverChildBuilderDelegate(
                      childCount: experiences.length,
                      (context, i) {
                        final e = experiences[i];
                        return _ExperienceTile(
                          key: e.sourceType == 'tarot'
                              ? const Key('explorer-tarot')
                              : ValueKey('explorer-${e.sourceType}'),
                          experienceType: e.sourceType,
                          title: e.title,
                          subtitle: e.subtitle,
                          onTap: () => _open(e),
                        );
                      },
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
}

class _ExperienceTile extends StatelessWidget {
  const _ExperienceTile({
    super.key,
    required this.experienceType,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String experienceType;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    return Semantics(
      button: true,
      label: '$title. $subtitle',
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AuryelColors.surface),
            Image.asset(
              'assets/images/explorer/$experienceType.jpg',
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.3, 1],
                  colors: [Colors.transparent, Color(0xF2120E17)],
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AuryelText.displaySerif(fontSize: 22, height: 1.05),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AuryelText.body(
                      fontSize: 12,
                      height: 1.3,
                      color: AuryelColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: AuryelColors.glassBorder),
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(onTap: onTap, borderRadius: radius),
            ),
          ],
        ),
      ),
    );
  }
}
