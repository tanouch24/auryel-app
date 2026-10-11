import 'package:flutter/material.dart';

import '../analytics/first_party_analytics.dart';
import '../data/explorer_experience.dart';
import '../theme/auryel_theme.dart';
import '../widgets/home_featured_experience.dart';
import '../widgets/premium_decor.dart';
import 'crystal_ball_screen.dart';
import 'compatibility_screen.dart';
import 'dreams_screen.dart';
import 'photo_explorer_screen.dart';
import 'readings_screen.dart';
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
    // « À la une » : une expérience mise en avant chaque jour (même choix
    // pour toutes), en vidéo ; un toucher l'ouvre directement.
    final now = DateTime.now();
    final dayIndex = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(2026)).inDays;
    final featured = experiences.isEmpty
        ? null
        : experiences[dayIndex % experiences.length];
    final screenH = MediaQuery.sizeOf(context).height;
    final heroH = (screenH * 0.24).clamp(150.0, 220.0);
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
            // Tout tient sur un téléphone standard ; défilement de secours
            // sur les très petits écrans.
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Explorer',
                    style: AuryelText.displaySerif(fontSize: 34),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Choisis une expérience pour commencer.',
                    style: AuryelText.quote(fontSize: 16),
                  ),
                  const SizedBox(height: 14),
                  if (featured != null)
                    HomeFeaturedExperience(
                      key: ValueKey('explorer-featured-${featured.sourceType}'),
                      experienceType: featured.sourceType,
                      title: featured.title,
                      subtitle: featured.subtitle,
                      height: heroH,
                      onTap: () => _open(featured),
                    ),
                  const SizedBox(height: 14),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.72,
                    children: [
                      for (final e in experiences)
                        _ExperienceTile(
                          key: e.sourceType == 'tarot'
                              ? const Key('explorer-tarot')
                              : ValueKey('explorer-${e.sourceType}'),
                          experienceType: e.sourceType,
                          title: e.title,
                          subtitle: e.subtitle,
                          onTap: () => _open(e),
                        ),
                    ],
                  ),
                  // Lectures approfondies à l'unité (masquées en détresse).
                  const SizedBox(height: 14),
                  const ReadingsEntryCard(),
                ],
              ),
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
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Un mot seul (« Compatibilité ») ne doit jamais être coupé
                  // en deux lignes : il rétrécit pour tenir sur une ligne.
                  if (title.contains(' '))
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.displaySerif(
                        fontSize: 15.5,
                        height: 1.05,
                      ),
                    )
                  else
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        maxLines: 1,
                        softWrap: false,
                        style: AuryelText.displaySerif(
                          fontSize: 15.5,
                          height: 1.05,
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AuryelText.body(
                      fontSize: 10.5,
                      height: 1.25,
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
