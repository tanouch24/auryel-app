import 'package:flutter/material.dart';

import '../analytics/first_party_analytics.dart';
import '../data/explorer_experience.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/explorer_du_jour.dart';
import '../widgets/home_featured_experience.dart';
import '../widgets/premium_decor.dart';
import 'readings_screen.dart';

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

  /// Expérience du jour lue sur le serveur (11/11/2026) : source unique,
  /// la même que l'accueil. `null` tant qu'elle n'est pas connue.
  ExplorerDuJourEtat? _etat;
  bool _chargement = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log('explorer_opened');
      _charger();
    });
  }

  Future<void> _charger() async {
    final etat = await ExplorerDuJour.charger(AuthScope.maybeOf(context));
    if (!mounted) return;
    setState(() {
      _etat = etat;
      _chargement = false;
    });
  }

  bool get _premium =>
      (_etat?.isPremium ?? false) ||
      (ConsultationScope.maybeOf(context)?.quota?.isPremium ?? false);

  bool _verrouillee(String type) =>
      _etat != null && !_premium && type != _etat!.experienceType;

  Future<void> _open(ExplorerExperience experience) async {
    final type = experience.sourceType;
    final etat = _etat;
    if (etat != null && _verrouillee(type)) {
      await ouvrirExperienceVerrouillee(
        context,
        experienceType: type,
        typeDuJour: etat.experienceType,
      );
      return;
    }
    final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);
    analytics?.log(
      'explorer_experience_opened',
      properties: {'source_type': type},
    );
    if (etat != null && type == etat.experienceType) {
      analytics?.log(
        'explorer_daily_opened',
        properties: {'experience_type': type, 'from': 'explorer'},
      );
    }
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ecranExperience(type)));
    if (mounted) _charger(); // lecture du jour peut-être faite entre-temps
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
    // « Aujourd'hui » : l'expérience du jour du SERVEUR (la même que sur
    // l'accueil), gratuite pour tous ; un toucher l'ouvre directement.
    ExplorerExperience? featured;
    for (final e in experiences) {
      if (e.sourceType == _etat?.experienceType) featured = e;
    }
    final attendDemain =
        featured != null && !_premium && (_etat?.lectureFaite ?? false);
    final detresse = ConsultationScope.maybeOf(context)?.distress ?? false;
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
                      note: attendDemain
                          ? 'Reviens demain pour l’expérience du jour'
                          : null,
                      onTap: () => _open(featured!),
                    )
                  else if (_chargement)
                    SizedBox(height: heroH),
                  if (attendDemain && !detresse)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const Key('explorer-demain-premium'),
                        onPressed: () => ouvrirTarifsDepuisExplorer(
                          context,
                          from: 'daily_done',
                        ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.only(top: 6),
                        ),
                        child: Text(
                          'Toutes les expériences avec Premium',
                          style: AuryelText.body(
                            fontSize: 14,
                            color: AuryelColors.goldLight,
                          ),
                        ),
                      ),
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
                          duJour: e.sourceType == _etat?.experienceType,
                          verrouillee: _verrouillee(e.sourceType),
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
    this.duJour = false,
    this.verrouillee = false,
  });

  final String experienceType;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// Expérience du jour (pastille « Aujourd'hui »).
  final bool duJour;

  /// Compte gratuit : expérience fermée (cadenas discret).
  final bool verrouillee;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    return Semantics(
      button: true,
      label: verrouillee
          ? '$title. Disponible avec Premium'
          : duJour
          ? '$title. Expérience du jour'
          : '$title. $subtitle',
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
            if (verrouillee) const ColoredBox(color: Color(0x59120E17)),
            if (duJour)
              const Positioned(
                top: 8,
                left: 8,
                child: BadgeAujourdhui(compact: true),
              ),
            if (verrouillee)
              const Positioned(top: 8, right: 8, child: CadenasDiscret()),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: duJour
                      ? AuryelColors.gold.withValues(alpha: 0.75)
                      : AuryelColors.glassBorder,
                ),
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
