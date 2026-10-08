import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

// Legacy mission widgets remain available to their dedicated flows, but are
// intentionally not mounted on Home.
// ignore_for_file: unused_element, unused_element_parameter, unused_shown_name

import '../api/wellbeing_api.dart' show kWellbeingMissions;
import '../api/rewards_api.dart' show RewardRule;
import '../data/content_repository.dart';
import '../data/daily_like_store.dart';
import '../data/daily_share_tracker.dart';
import '../data/daily_thought.dart';
import '../data/explorer_experience.dart';
import '../api/structured_explorer_api.dart';
import '../data/portrait_variant.dart';
import '../screens/splash_screen.dart';
import '../state/auryel_state.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../state/purchase_controller.dart';
import '../data/purchase.dart';
import '../state/rewards_controller.dart';
import '../state/wellbeing_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/advisors_carousel.dart' show AdvisorInfo, advisorByName;
import '../widgets/daily_message_sheet.dart';
import '../widgets/gold_button.dart';
import '../widgets/home_featured_experience.dart';
import '../widgets/main_nav_scope.dart';
import 'dashboard_screen.dart';
import 'premium_screen.dart';
import 'rewards_wallet_screen.dart';
import 'meditation_library_screen.dart';
import 'tirage_jeu_screen.dart';
import 'tirage_screen.dart';
import 'crystal_ball_screen.dart';
import 'dreams_screen.dart';
import 'compatibility_screen.dart';
import 'photo_explorer_screen.dart';

/// Reset DEBUG uniquement (geste caché — appui long sur l'icône profil,
/// visible seulement en `kDebugMode`).
Future<void> _debugResetOnboarding(BuildContext context) async {
  await AuryelStateScope.of(context).debugReset();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const SplashScreen()),
    (route) => false,
  );
}

/// Accueil centré sur le guide : portrait en arche, temps réel de consultation,
/// consultation, puis les expériences Explorer.
///
/// Direction « premium » (08/10/2026) : seule la couche visuelle a changé. Les
/// sources de données (guide choisi, variante de portrait, temps serveur) et
/// les actions (onglet Consultation, onglet Explorer) sont strictement les
/// mêmes qu'avant.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.thoughtRepository});

  /// Injecté par les tests ; en production la source est le pack local
  /// `assets/pensees/`.
  final DailyThoughtRepository? thoughtRepository;

  @override
  Widget build(BuildContext context) {
    final state = AuryelStateScope.of(context);
    // Défensif : après un changement de compte / une connexion sur un nouvel
    // appareil, le profil local peut être absent (pas encore de récupération
    // serveur au login). `advisorByName('')` retombe alors sur le conseiller
    // par défaut (Séléna = `guide=selena` côté backend) au lieu de crasher.
    final advisor = advisorByName(state.selectedAdvisor ?? '');
    final consultation = ConsultationScope.maybeReadOf(context);
    final variant = portraitVariantFor(
      advisor.guideKey,
      state.portraitVariantId,
    );

    return Container(
      decoration: const BoxDecoration(
        gradient: AuryelColors.backgroundGradient,
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: _NightSky()),
          SafeArea(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 14, 0, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _PrivateSpaceHeader(),
                    const SizedBox(height: 16),
                    _GuideHero(
                      advisor: advisor,
                      portraitAsset: variant?.assetPath ?? advisor.assetPath,
                    ),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: _HomeConsultationCta(advisor: advisor),
                    ),
                    const SizedBox(height: 12),
                    if (consultation == null)
                      _TimeAvailableBlock(consultation: null)
                    else
                      ListenableBuilder(
                        listenable: consultation,
                        builder: (context, _) =>
                            _TimeAvailableBlock(consultation: consultation),
                      ),
                    const SizedBox(height: 30),
                    const _ExplorerPreview(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fond : halo violet très doux en haut + quelques étoiles fixes.
class _NightSky extends StatelessWidget {
  const _NightSky();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.62),
                radius: 0.95,
                colors: [
                  AuryelColors.haloViolet.withValues(alpha: 0.42),
                  AuryelColors.haloViolet.withValues(alpha: 0.12),
                  Colors.transparent,
                ],
                stops: const [0, 0.5, 1],
              ),
            ),
          ),
        ),
        const Positioned.fill(child: CustomPaint(painter: _StarsPainter())),
      ],
    ),
  );
}

class _StarsPainter extends CustomPainter {
  const _StarsPainter();

  // Positions relatives (x, y, rayon, opacité) — fixes, pas d'aléatoire.
  static const _stars = <List<double>>[
    [0.10, 0.06, 0.9, 0.55],
    [0.90, 0.05, 1.2, 0.7],
    [0.82, 0.17, 0.8, 0.45],
    [0.14, 0.24, 1.1, 0.5],
    [0.94, 0.31, 0.9, 0.55],
    [0.06, 0.40, 0.8, 0.4],
    [0.50, 0.03, 0.7, 0.45],
    [0.28, 0.13, 0.6, 0.35],
    [0.73, 0.10, 0.7, 0.45],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final s in _stars) {
      paint.color = AuryelColors.textCream.withValues(alpha: s[3]);
      canvas.drawCircle(
        Offset(s[0] * size.width, s[1] * size.height),
        s[2],
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PrivateSpaceHeader extends StatelessWidget {
  const _PrivateSpaceHeader();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        'AURYEL',
        style: AuryelText.displaySerif(
          fontSize: 17,
          weight: 600,
          letterSpacing: 6.5,
          color: AuryelColors.goldLight,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        'ESPACE PRIVÉ',
        style: AuryelText.overline(color: AuryelColors.textMuted)
            .copyWith(fontSize: 8.5, letterSpacing: 2.4),
      ),
    ],
  );
}

class _GuideHero extends StatelessWidget {
  const _GuideHero({required this.advisor, required this.portraitAsset});

  final AdvisorInfo advisor;
  final String portraitAsset;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const Key('home-guide-hero'),
      container: true,
      label: 'Guide personnel ${advisor.name}',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            _GuideArch(portraitAsset: portraitAsset),
            const SizedBox(height: 18),
            Text(
              'TON GUIDE PERSONNEL',
              style: AuryelText.overline(color: AuryelColors.textMuted)
                  .copyWith(fontSize: 9.5, letterSpacing: 3.2),
            ),
            const SizedBox(height: 6),
            Text(
              advisor.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AuryelText.guideName(),
            ),
            const SizedBox(height: 8),
            Text(
              _personaLine(advisor.guideKey),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AuryelText.quote(fontSize: 19),
            ),
            const SizedBox(height: 14),
            const _StarOrnament(),
          ],
        ),
      ),
    );
  }

  String _personaLine(String guideKey) {
    switch (guideKey) {
      case 'selena':
        return 'Une présence douce pour laisser venir ce qui compte.';
      case 'luna':
        return 'Une présence patiente pour avancer sans te brusquer.';
      case 'maia':
        return 'Une présence claire pour retrouver ton axe.';
      case 'thea':
        return 'Une présence vive pour remettre du mouvement.';
      case 'cassandre':
        return 'Une présence attentive pour regarder plus loin.';
      case 'myriam':
        return 'Une présence franche pour nommer l’essentiel.';
      case 'orion':
        return 'Une présence ouverte pour élargir ton regard.';
      case 'ezra':
        return 'Une présence posée pour relier les signes.';
      case 'kael':
        return 'Une présence solide pour passer à l’action.';
      case 'raphael':
        return 'Une présence lumineuse pour retrouver confiance.';
      default:
        return 'Une présence pour garder le fil de ton histoire.';
    }
  }
}

/// Portrait du guide dans une arche : liseré or + second liseré extérieur
/// fin + lueur violette.
class _GuideArch extends StatelessWidget {
  const _GuideArch({required this.portraitAsset});

  final String portraitAsset;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Bornée aussi par la hauteur d'écran : le CTA « Parler avec… » doit
        // rester visible sans défiler, y compris sur les petits téléphones.
        final screenH = MediaQuery.sizeOf(context).height;
        final width = [
          constraints.maxWidth * 0.6,
          screenH * 0.26,
          240.0,
        ].reduce((a, b) => a < b ? a : b).clamp(140.0, 240.0);
        final height = width * 1.2;
        const gap = 9.0;
        final outer = BorderRadius.only(
          topLeft: Radius.circular((width + gap * 2) / 2),
          topRight: Radius.circular((width + gap * 2) / 2),
          bottomLeft: const Radius.circular(24),
          bottomRight: const Radius.circular(24),
        );
        final inner = BorderRadius.only(
          topLeft: Radius.circular(width / 2),
          topRight: Radius.circular(width / 2),
          bottomLeft: const Radius.circular(16),
          bottomRight: const Radius.circular(16),
        );
        return Container(
          width: width + gap * 2,
          height: height + gap * 2,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: outer,
            border: Border.all(color: AuryelColors.hairlineGold),
          ),
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              borderRadius: inner,
              border: Border.all(color: AuryelColors.goldLight, width: 1.4),
              boxShadow: [
                BoxShadow(
                  color: AuryelColors.haloViolet.withValues(alpha: 0.55),
                  blurRadius: 60,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: inner,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: AuryelColors.surface),
                  Image.asset(
                    portraitAsset,
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -0.2),
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.62, 1],
                        colors: [Colors.transparent, Color(0x99120E17)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Séparateur : deux filets or et une petite étoile à quatre branches.
class _StarOrnament extends StatelessWidget {
  const _StarOrnament();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Container(height: 1, color: AuryelColors.hairlineGold)),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: PhosphorIcon(
          PhosphorIconsFill.sparkle,
          size: 13,
          color: AuryelColors.goldLight,
        ),
      ),
      Expanded(child: Container(height: 1, color: AuryelColors.hairlineGold)),
    ],
  );
}

class _HomeConsultationCta extends StatelessWidget {
  const _HomeConsultationCta({required this.advisor});

  final AdvisorInfo advisor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(28);
    return SizedBox(
      height: 56,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          key: const Key('home-guide-consultation-cta'),
          borderRadius: radius,
          onTap: () => MainNavScope.maybeOf(context)?.goToTab(kTabConsultation),
          child: Ink(
            decoration: BoxDecoration(
              gradient: AuryelColors.goldMetalGradient,
              borderRadius: radius,
              border: Border.all(
                color: const Color(0x66FFF3D6), // reflet clair du « métal »
              ),
              boxShadow: [
                BoxShadow(
                  color: AuryelColors.gold.withValues(alpha: 0.28),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Center(
              child: Text(
                'Parler avec ${advisor.name}',
                style: AuryelText.button().copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Explorer : en-tête (ouvre l'onglet Explorer, comme avant) + cartes
/// défilantes des expériences disponibles. Chaque carte mène aussi à l'onglet
/// Explorer : aucune nouvelle route, aucune logique de quota/pub contournée.
class _ExplorerPreview extends StatelessWidget {
  const _ExplorerPreview();

  void _openExplorer(BuildContext context) =>
      MainNavScope.maybeOf(context)?.goToTab(kTabExplorer);

  /// Vignette = une image extraite de la vidéo d'ambiance de l'expérience
  /// (`assets/videos/explorer/`) : mêmes visuels que l'écran Explorer.
  static String _thumbFor(String sourceType) =>
      'assets/images/explorer/$sourceType.jpg';

  /// Ordre d'affichage sur l'accueil : les expériences photo d'abord (cœur du
  /// marketing), puis la compatibilité. Une expérience inconnue passe en fin.
  static const _homeOrder = <String>[
    'palm',
    'coffee',
    'compatibility',
    'tarot',
    'crystal_ball',
    'dreams',
  ];

  static int _rank(String sourceType) {
    final i = _homeOrder.indexOf(sourceType);
    return i < 0 ? _homeOrder.length : i;
  }

  @override
  Widget build(BuildContext context) {
    final available = kExplorerExperiences.where((e) => e.isAvailable).toList()
      ..sort((a, b) => _rank(a.sourceType) - _rank(b.sourceType));
    if (available.isEmpty) return const SizedBox.shrink();
    // « À la une » tourne chaque jour parmi les expériences disponibles
    // (même choix pour toutes ce jour-là) ; les autres restent en vignettes.
    final now = DateTime.now();
    final dayIndex = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(2026)).inDays;
    final featured = available[dayIndex % available.length];
    final experiences = available
        .where((e) => e.sourceType != featured.sourceType)
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: 'Explorer les expériences Auryel',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const Key('home-explorer-preview'),
              onTap: () => _openExplorer(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 18, 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'EXPLORER',
                            style: AuryelText.overline(
                              color: AuryelColors.textMuted,
                            ).copyWith(fontSize: 9.5, letterSpacing: 3.2),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Découvre ce qu’Auryel peut révéler autrement.',
                            style: AuryelText.quote(
                              fontSize: 17,
                              color: AuryelColors.textCream,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    const SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: PhosphorIcon(
                          PhosphorIconsRegular.arrowRight,
                          size: 19,
                          color: AuryelColors.goldLight,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: HomeFeaturedExperience(
            key: ValueKey('home-featured-${featured.sourceType}'),
            experienceType: featured.sourceType,
            title: featured.title,
            subtitle: featured.subtitle,
            onTap: () => _openExplorer(context),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 150,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            itemCount: experiences.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final e = experiences[i];
              return _ExplorerCard(
                key: ValueKey('home-explorer-card-${e.sourceType}'),
                title: e.title,
                imageAsset: _thumbFor(e.sourceType),
                onTap: () => _openExplorer(context),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ExplorerCard extends StatelessWidget {
  const _ExplorerCard({
    super.key,
    required this.title,
    required this.imageAsset,
    required this.onTap,
  });

  final String title;
  final String imageAsset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return Semantics(
      button: true,
      label: title,
      excludeSemantics: true,
      child: SizedBox(
        width: 112,
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: AuryelColors.surface),
              Image.asset(
                imageAsset,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.35, 1],
                    colors: [Colors.transparent, Color(0xE6120E17)],
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AuryelText.body(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    color: AuryelColors.textCream,
                  ),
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
      ),
    );
  }
}

class _DailyTirageCard extends StatefulWidget {
  const _DailyTirageCard();

  @override
  State<_DailyTirageCard> createState() => _DailyTirageCardState();
}

class _DailyTirageCardState extends State<_DailyTirageCard>
    with WidgetsBindingObserver {
  DailyExplorerFeature? _feature;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final auth = AuthScope.maybeOf(context);
    if (auth == null) {
      if (mounted) {
        setState(() {
          _feature = DailyExplorerFeature(
            experienceType: 'tarot',
            serverDay: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          );
          _loading = false;
        });
      }
      return;
    }
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) {
        if (mounted) {
          setState(() {
            _feature = DailyExplorerFeature(
              experienceType: 'tarot',
              serverDay: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
            );
            _loading = false;
          });
        }
        return;
      }
      final api = auth.structuredExplorerApi;
      if (api == null) {
        if (mounted) {
          setState(() {
            _feature = DailyExplorerFeature(
              experienceType: 'tarot',
              serverDay: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
            );
            _loading = false;
          });
        }
        return;
      }
      final response = await api.dailyFeature(bearer: token);
      if (!mounted) return;
      setState(() {
        _feature = response;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openDailyExperience() async {
    final type = _feature?.experienceType;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => switch (type) {
          'crystal_ball' => const CrystalBallScreen(),
          'dreams' => const DreamsScreen(),
          'compatibility' => const CompatibilityScreen(),
          'palm' => const PhotoExplorerScreen(experienceType: 'palm'),
          'coffee' => const PhotoExplorerScreen(experienceType: 'coffee'),
          _ => const TirageScreen(explorerGeneration: true),
        },
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final feature = _feature;
    final title = switch (feature?.experienceType) {
      'crystal_ball' => 'Boule de cristal',
      'dreams' => 'Rêves',
      'compatibility' => 'Compatibilité',
      'palm' => 'Lecture de la main',
      'coffee' => 'Marc de café',
      _ => 'Tarot',
    };
    return Container(
      key: const Key('home-daily-tirage-card'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AuryelColors.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.warmBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Tirage du jour', style: AuryelText.display(fontSize: 18)),
          const SizedBox(height: 4),
          if (_loading)
            const LinearProgressIndicator(minHeight: 2)
          else ...[
            Text(title, style: AuryelText.display(fontSize: 22)),
            const SizedBox(height: 4),
            Text(
              'Une expérience choisie pour aujourd’hui, à ouvrir quand tu le souhaites.',
              style: AuryelText.body(color: AuryelColors.textSecondary),
            ),
            const SizedBox(height: 8),
            _CompactCta(
              key: const Key('home-daily-tirage-cta'),
              label: title == 'Tarot' ? 'Tirer ma carte' : 'Ouvrir $title',
              onTap: feature == null ? null : _openDailyExperience,
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// CORRECTIF PRODUIT — « Mon compte » + pilule Étoiles, dans le flux normal
// de l'Accueil (ligne dédiée juste au-dessus du wordmark AURYEL, jamais un
// overlay `Positioned` par-dessus lui : c'est ce qui provoquait le
// chevauchement observé sur Samsung Galaxy A07/A075F). Le logo reste centré
// sans dépendre de la largeur des pilules.
// ---------------------------------------------------------------------------

class _AccountAndStarsRow extends StatelessWidget {
  const _AccountAndStarsRow();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        GestureDetector(
          onLongPress: kDebugMode ? () => _debugResetOnboarding(context) : null,
          // CORRECTIF UX FINAL — « Mon compte » quitte la barre du bas
          // (nav V2) : ce bouton devient le SEUL accès au Dashboard depuis
          // l'Accueil. Nettement plus visible qu'une simple icône profil
          // (icône + texte, zone tactile confortable, rendu premium
          // reconnaissable comme une action de navigation, pas un détail
          // discret).
          child: Semantics(
            button: true,
            label: 'Mon compte',
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                key: const Key('home-my-account-button'),
                borderRadius: BorderRadius.circular(999),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const DashboardScreen()),
                ),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: AuryelColors.surface.withValues(alpha: 0.75),
                    border: Border.all(
                      color: AuryelColors.goldLight.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const PhosphorIcon(
                        PhosphorIconsFill.userCircle,
                        size: 20,
                        color: AuryelColors.goldLight,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'Mon compte',
                        style: AuryelText.body(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AuryelColors.textCream,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const _FreeConsultationPill(),
      ],
    );
  }
}

// GROS CHANTIER AURYEL (Prompt 2/5, revu au correctif produit) — pilule
// « ⭐ solde ». Le SERVEUR reste l'unique source de vérité : [RewardsScope]
// est l'instance PARTAGÉE (câblée dans main()) — jamais un solde recalculé
// ici.
//
// CORRECTIF PRODUIT — auparavant masquée tant que le wallet n'avait jamais
// chargé (« jamais un faux 0 »). Décision produit revue : la pilule reste
// TOUJOURS visible dès qu'un [RewardsScope] existe (pour que l'utilisatrice
// comprenne d'emblée que les Étoiles existent) — un neutre « … » remplace le
// montant tant que le solde réel n'est pas connu (chargement ou erreur),
// jamais un montant inventé. Solde réellement à 0 -> affiche « 0 », jamais
// masqué. Sans [RewardsScope] du tout (tests hérités qui ne montent que
// `HomeScreen` sans le câbler) : masquée, seul cas où aucune donnée n'existe.
class _FreeConsultationPill extends StatelessWidget {
  const _FreeConsultationPill();

  /// `340` en dessous de 100 000 (jamais coupé) ; compacté seulement à une
  /// très grande valeur, en gardant 1 décimale (`"1.2M"`) — jamais une simple
  /// troncature qui perdrait toute précision.
  @override
  Widget build(BuildContext context) {
    final rewards = RewardsScope.maybeOf(context);
    if (rewards == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: rewards,
      builder: (context, _) {
        final questionLabel = rewards.wallet == null
            ? 'Consultation gratuite'
            : '${rewards.questionsAvailable} question${rewards.questionsAvailable <= 1 ? '' : 's'} gratuite${rewards.questionsAvailable <= 1 ? '' : 's'}';
        final ctaLabel =
            rewards.wallet == null || rewards.questionsAvailable == 0
            ? 'Obtenir des questions →'
            : 'Ouvrir la consultation →';
        return Semantics(
          button: true,
          label: 'Consultation gratuite, $questionLabel, $ctaLabel',
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              key: const Key('home-stars-pill'),
              borderRadius: BorderRadius.circular(999),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RewardsWalletScreen()),
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 6, 11, 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: AuryelColors.surface.withValues(alpha: 0.75),
                  border: Border.all(
                    color: AuryelColors.goldLight.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('💬', style: TextStyle(fontSize: 14)),
                    const SizedBox(width: 6),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          questionLabel,
                          key: const Key('home-free-consultation-pill-value'),
                          style: AuryelText.body(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AuryelColors.textCream,
                          ),
                        ),
                        Text(
                          ctaLabel,
                          style: AuryelText.body(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AuryelColors.goldLight,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------

class _HomeAdvisorCard extends StatelessWidget {
  const _HomeAdvisorCard({required this.advisor});

  final AdvisorInfo advisor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AuryelColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuryelColors.warmBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: AuryelColors.goldGradient,
            ),
            child: ClipOval(
              child: Image.asset(advisor.assetPath, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TON CONSEILLER',
                  style: AuryelText.body(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AuryelColors.gold,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  advisor.name,
                  style: AuryelText.display(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  advisor.specialty,
                  style: AuryelText.body(
                    fontSize: 11.5,
                    color: AuryelColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const PhosphorIcon(
            PhosphorIconsRegular.arrowRight,
            size: 17,
            color: AuryelColors.goldLight,
          ),
        ],
      ),
    );
  }
}

class _ConsultationOffers extends StatelessWidget {
  const _ConsultationOffers({required this.isPremium});

  final bool isPremium;

  void _openPremium(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const PremiumScreen()));

  @override
  Widget build(BuildContext context) {
    if (isPremium) {
      return Container(
        key: const Key('home-premium-active'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: AuryelColors.surface.withValues(alpha: 0.62),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AuryelColors.warmBorder),
        ),
        child: Row(
          children: [
            const PhosphorIcon(
              PhosphorIconsRegular.crown,
              size: 18,
              color: AuryelColors.goldLight,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Premium actif · Sans publicité',
                style: AuryelText.body(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.textCream,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final purchase = PurchaseScope.maybeOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _OfferCard(
          key: const Key('home-premium-offer'),
          title: 'Auryel Premium',
          detail: '4 h de consultation par mois',
          price: premiumPriceLabel(purchase?.premiumProduct),
          footnote: 'Sans publicité',
          primary: true,
          cta: 'Découvrir Premium',
          onTap: () => _openPremium(context),
        ),
      ],
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    super.key,
    required this.title,
    required this.detail,
    required this.price,
    required this.cta,
    required this.onTap,
    this.footnote,
    this.primary = false,
  });

  final String title, detail, price, cta;
  final String? footnote;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      decoration: BoxDecoration(
        gradient: primary
            ? LinearGradient(
                colors: [
                  AuryelColors.gold.withValues(alpha: 0.24),
                  AuryelColors.surface.withValues(alpha: 0.9),
                ],
              )
            : null,
        color: primary ? null : AuryelColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: primary
              ? AuryelColors.goldLight.withValues(alpha: 0.7)
              : AuryelColors.warmBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: AuryelText.display(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: AuryelText.body(
                    fontSize: 12,
                    color: AuryelColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  children: [
                    Text(
                      price,
                      style: AuryelText.body(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                    if (footnote != null)
                      Text(
                        footnote!,
                        overflow: TextOverflow.ellipsis,
                        style: AuryelText.body(
                          fontSize: 11,
                          color: AuryelColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 132,
            child: _CompactCta(label: cta, onTap: onTap),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _Ornament extends StatelessWidget {
  const _Ornament();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 20,
          height: 1,
          color: AuryelColors.gold.withValues(alpha: 0.4),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Transform.rotate(
            angle: 0.785398,
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                gradient: AuryelColors.goldGradient,
                borderRadius: BorderRadius.circular(1.5),
              ),
            ),
          ),
        ),
        Container(
          width: 20,
          height: 1,
          color: AuryelColors.gold.withValues(alpha: 0.4),
        ),
      ],
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    height: 1,
    color: AuryelColors.warmBorder.withValues(alpha: 0.6),
  );
}

// ===========================================================================
// 1 — PENSÉE DU JOUR  (comportement inchangé — spacings légèrement compactés)
// ===========================================================================

class _DailyThoughtZone extends StatefulWidget {
  const _DailyThoughtZone({this.repository});

  final DailyThoughtRepository? repository;

  @override
  State<_DailyThoughtZone> createState() => _DailyThoughtZoneState();
}

class _DailyThoughtZoneState extends State<_DailyThoughtZone>
    with WidgetsBindingObserver {
  late final DailyThoughtRepository _repo =
      widget.repository ?? DailyThoughtRepository();
  final DailyShareTracker _tracker = DailyShareTracker();

  /// Source distante (serveur -> cache -> embarqué). `null` = pas de
  /// [ContentScope] dans l'arbre (tests hérités) -> on lit [_repo] embarqué.
  ContentRepository? _content;
  bool _bootstrapped = false;

  DailyThought? _thought;
  DateTime? _loadedDay;

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _content ??= ContentScope.maybeOf(context);
    if (!_bootstrapped) {
      _bootstrapped = true;
      _refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<DailyThought> _loadThought() => _content != null
      ? _content!.thoughtFor(DateTime.now())
      : _repo.thoughtFor(DateTime.now());

  Future<void> _refresh() async {
    if (_thought != null && _loadedDay == _today) return;
    try {
      final t = await _loadThought();
      if (!mounted) return;
      setState(() {
        _thought = t;
        _loadedDay = _today;
      });
    } catch (_) {
      /* garde la pensée précédente, jamais d'écran vide */
    }
  }

  void _openPreview() {
    final t = _thought;
    if (t == null) return;
    showDailyThoughtSheet(context, thought: t, tracker: _tracker);
  }

  @override
  Widget build(BuildContext context) {
    if (_loadedDay != null && _loadedDay != _today) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    }

    final split = _thought?.splitAccent();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: AuryelText.body(
              fontSize: 18,
              fontWeight: FontWeight.w400,
              color: AuryelColors.textSecondary,
              height: 1.32,
            ),
            children: [
              if (split != null && split.lead.isNotEmpty)
                TextSpan(text: '${split.lead} '),
              TextSpan(
                text: split?.accent ?? '',
                style: AuryelText.body(
                  fontSize: 18,
                  fontWeight: FontWeight.w400,
                  color: AuryelColors.goldLight,
                  height: 1.32,
                ).copyWith(fontStyle: FontStyle.italic),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _ShareRewardBlock(onShare: _openPreview),
      ],
    );
  }
}

/// Bloc partage de la pensée du jour : bénéfice explicite + VRAI bouton
/// « Partager maintenant » (plus d'encadré ambigu ni de « Cliquez ici »). Le
/// compteur de jours reste sous le bouton, en secondaire. La logique de
/// récompense (30 jours = 1 h) est INCHANGÉE : `onShare` ouvre l'aperçu
/// partageable exactement comme avant.
/// Montant réel d'une règle Étoiles depuis le wallet partagé, `null` si
/// [RewardsScope] est absent, pas encore chargé, ou si la règle n'existe pas
/// (jamais inventé côté Flutter).
int? _ruleStarsAmount(BuildContext context, String ruleKey) {
  final rules = RewardsScope.maybeOf(context)?.rules;
  if (rules == null) return null;
  for (final RewardRule r in rules) {
    if (r.ruleKey == ruleKey) return r.starsAmount;
  }
  return null;
}

/// CORRECTIF PRODUIT — l'ancienne promesse (« 30 jours de partage = 1 h de
/// consultation ») reste un VRAI mécanisme serveur, INCHANGÉ (pas touché
/// ici), mais n'est plus mise en avant : elle coexistait avec les Étoiles et
/// brouillait le message. Le partage crédite RÉELLEMENT des Étoiles
/// (`share_completed`, `POST /api/app/rewards/daily-share`) : on affiche ce
/// gain réel quand la règle est connue, sinon un CTA neutre sans aucun
/// montant inventé. Le compteur « X / 30 jours » disparaît avec la promesse
/// qu'il servait.
class _ShareRewardBlock extends StatelessWidget {
  const _ShareRewardBlock({required this.onShare});

  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    const headline = 'Partage cette pensée avec tes proches';
    final block = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          headline,
          textAlign: TextAlign.center,
          style: AuryelText.body(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AuryelColors.textSecondary,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 5),
        AuryelGoldButton(label: 'Partager maintenant', onTap: onShare),
      ],
    );
    if (MediaQuery.disableAnimationsOf(context)) return block;
    return block.animate().fadeIn(duration: 320.ms);
  }
}

class _DailyLikeButton extends StatefulWidget {
  const _DailyLikeButton();

  @override
  State<_DailyLikeButton> createState() => _DailyLikeButtonState();
}

class _DailyLikeButtonState extends State<_DailyLikeButton> {
  final DailyLikeStore _store = DailyLikeStore();
  bool _liked = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await _store.isLikedToday();
      if (mounted) setState(() => _liked = v);
    } catch (_) {
      /* défaut : non aimé */
    }
  }

  Future<void> _toggle() async {
    if (_busy) return;
    _busy = true;
    setState(() => _liked = !_liked);
    try {
      final persisted = await _store.toggleToday();
      if (mounted && persisted != _liked) setState(() => _liked = persisted);
    } catch (_) {
      /* on garde l'état optimiste */
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: _liked ? 'Retirer des favoris' : 'Ajouter aux favoris',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _toggle,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: PhosphorIcon(
              _liked ? PhosphorIconsFill.heart : PhosphorIconsRegular.heart,
              size: 17,
              color: _liked ? AuryelColors.goldLight : AuryelColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// 2 — TES MISSIONS DU JOUR
// ===========================================================================

/// AUDIT ACCUEIL/PARCOURS — les 4 missions quotidiennes RÉELLES, dans le même
/// ordre et avec le MÊME identifiant que le serveur (`kWellbeingMissions` :
/// pensee / tirage / consultation / moment). Accueil affiche EXACTEMENT ce
/// que « Mon parcours bien-être » affiche : les deux lisent
/// `WellbeingController.progress.today` sur la MÊME instance partagée
/// (voir [WellbeingScope], `main.dart`). Il n'existe plus de tracker local
/// séparé pour ce bloc — plus jamais deux vérités différentes.
class _MissionsSection extends StatefulWidget {
  const _MissionsSection({this.repository});

  final DailyThoughtRepository? repository;

  @override
  State<_MissionsSection> createState() => _MissionsSectionState();
}

class _MissionsSectionState extends State<_MissionsSection>
    with WidgetsBindingObserver {
  late final DailyThoughtRepository _repo =
      widget.repository ?? DailyThoughtRepository();
  // Sert UNIQUEMENT au CTA « Pensée du jour » (ouvre la feuille, qui gère
  // elle-même la récompense de partage 30 jours — un système SÉPARÉ, non
  // lié à cette mission quotidienne). N'alimente plus aucun état « terminé ».
  final DailyShareTracker _shareTracker = DailyShareTracker();

  ContentRepository? _content;
  WellbeingController? _wellbeing;
  bool _ownsWellbeing = false;
  bool _bootstrapped = false;

  DailyThought? _thought;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _content ??= ContentScope.maybeOf(context);
    if (!_bootstrapped) {
      _bootstrapped = true;
      // AUDIT ACCUEIL/PARCOURS — priorité à l'instance PARTAGÉE (créée dans
      // main(), écoutée aussi par « Mon parcours bien-être ») : Accueil et
      // Parcours affichent alors TOUJOURS le même état. Repli sur un
      // contrôleur local UNIQUEMENT si aucun scope n'est câblé (tests
      // hérités qui ne montent que HomeScreen).
      final shared = WellbeingScope.maybeOf(context);
      if (shared != null) {
        _wellbeing = shared;
      } else {
        final auth = AuthScope.maybeOf(context);
        final api = auth?.wellbeingApi;
        if (auth != null && api != null) {
          _wellbeing = WellbeingController(
            api: api,
            tokenProvider: auth.currentToken,
          );
          _ownsWellbeing = true;
        }
      }
      _wellbeing?.addListener(_onWellbeingChange);
      _refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _wellbeing?.removeListener(_onWellbeingChange);
    if (_ownsWellbeing) _wellbeing?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _onWellbeingChange() {
    if (mounted) setState(() {});
  }

  Future<DailyThought> _loadThought() => _content != null
      ? _content!.thoughtFor(DateTime.now())
      : _repo.thoughtFor(DateTime.now());

  Future<void> _refresh() async {
    try {
      _thought ??= await _loadThought();
    } catch (_) {
      /* le CTA « Pensée du jour » reste ouvrable dès que le contenu arrive */
    }
    await _wellbeing?.refresh();
    if (!mounted) return;
    setState(() {});
  }

  void _goTab(int index, {VoidCallback? fallback}) {
    final scope = MainNavScope.maybeOf(context);
    if (scope != null) {
      scope.goToTab(index);
    } else {
      fallback?.call();
    }
  }

  Future<void> _onMissionTap(String missionId) async {
    switch (missionId) {
      case 'pensee':
        // Ouvre la feuille « Pensée du jour ». C'est CET appel qui enregistre
        // la mission côté serveur (`showDailyThoughtSheet` -> POST
        // /api/app/wellbeing/mission { pensee }), une fois consultée.
        final t = _thought;
        if (t == null) return;
        await showDailyThoughtSheet(
          context,
          thought: t,
          tracker: _shareTracker,
        );
      case 'tirage':
        // L’ancien hub reste accessible depuis l’espace Étoiles ; cet ancien
        // appel de compatibilité ne doit plus être utilisé par la Home.
        _goTab(
          kTabTirage,
          fallback: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const TirageJeuScreen())),
        );
      case 'consultation':
        // Ouvre l'onglet central CONSULTATION -> LISTE des discussions.
        // N'ouvre JAMAIS directement un ChatScreen basé sur `selectedAdvisor`
        // (J6-F2 §12). Ne coche PAS la mission (elle se coche côté serveur
        // sur une activité de consultation réelle).
        _goTab(kTabConsultation);
      case 'moment':
        await openVideoMeditationLibrary(context);
    }
    if (mounted) await _refresh();
  }

  static const Map<String, ({String label, IconData icon})> _labels = {
    'pensee': (label: 'Pensée du jour', icon: PhosphorIconsRegular.sparkle),
    'tirage': (label: 'Carte du jour', icon: PhosphorIconsRegular.cardsThree),
    'consultation': (
      label: 'Consultation',
      icon: PhosphorIconsRegular.chatCircle,
    ),
    'moment': (
      label: 'Prends ton temps',
      icon: PhosphorIconsRegular.flowerLotus,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final wellbeing = _wellbeing;
    final total = kWellbeingMissions.length; // 4
    final completed = wellbeing == null
        ? 0
        : kWellbeingMissions.where(wellbeing.isMissionDone).length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'TES MISSIONS DU JOUR',
              style: AuryelText.body(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: AuryelColors.gold,
                letterSpacing: 2,
              ),
            ),
            const Spacer(),
            Text(
              '$completed/$total',
              style: AuryelText.body(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : completed / total,
            minHeight: 3,
            backgroundColor: AuryelColors.warmBorder,
            valueColor: const AlwaysStoppedAnimation(AuryelColors.goldLight),
          ),
        ),
        const SizedBox(height: 6),
        for (final id in kWellbeingMissions)
          _MissionRow(
            label: _labels[id]!.label,
            icon: _labels[id]!.icon,
            done: wellbeing?.isMissionDone(id) ?? false,
            onTap: () => _onMissionTap(id),
          ),
        if (completed == total) ...[
          const SizedBox(height: 6),
          Text(
            'Journée Auryel complétée',
            textAlign: TextAlign.center,
            style: AuryelText.body(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ],
    );
  }
}

class _MissionRow extends StatelessWidget {
  const _MissionRow({
    required this.label,
    required this.icon,
    required this.done,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final animDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final color = done ? AuryelColors.goldLight : AuryelColors.textSecondary;

    return Semantics(
      button: true,
      checked: done,
      label: '$label${done ? ', accomplie' : ''}',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
            child: Row(
              children: [
                AnimatedSwitcher(
                  duration: animDuration,
                  transitionBuilder: (child, anim) =>
                      ScaleTransition(scale: anim, child: child),
                  child: done
                      ? const PhosphorIcon(
                          PhosphorIconsFill.checkCircle,
                          key: ValueKey('done'),
                          size: 20,
                          color: AuryelColors.goldLight,
                        )
                      : PhosphorIcon(
                          PhosphorIconsRegular.circle,
                          key: const ValueKey('todo'),
                          size: 20,
                          color: AuryelColors.textMuted,
                        ),
                ),
                const SizedBox(width: 12),
                PhosphorIcon(icon, size: 15, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: AuryelText.body(
                      fontSize: 13,
                      fontWeight: done ? FontWeight.w600 : FontWeight.w400,
                      color: color,
                    ),
                  ),
                ),
                if (!done)
                  PhosphorIcon(
                    PhosphorIconsRegular.caretRight,
                    size: 13,
                    color: AuryelColors.textMuted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// 3 — TEMPS DISPONIBLE (bloc compact)
// ===========================================================================

class _TimeAvailableBlock extends StatelessWidget {
  const _TimeAvailableBlock({required this.consultation});

  final ConsultationController? consultation;

  String _serverTimeLabel(ConsultationController? c) {
    if (c == null) return 'Chargement du temps disponible';
    final t = c.time;
    final quota = c.quota;
    if (t == null) {
      if (quota?.firstFreeAvailable == true) return 'Temps offert disponible';
      if (quota == null) return 'Chargement du temps disponible';
      return '0 min disponibles';
    }

    final premium = t.premiumRemainingSeconds;
    if (quota?.isPremium == true && premium > 0) {
      return '${ConsultationController.formatTotalTime(premium)} Premium restantes';
    }
    final firstFree = t.firstFreeRemainingSeconds;
    if (firstFree > 0 && quota?.isPremium != true) {
      return '${ConsultationController.formatTotalTime(firstFree)} offertes restantes';
    }
    if (t.totalRemainingSeconds > 0) {
      return '${ConsultationController.formatTotalTime(t.totalRemainingSeconds)} disponibles';
    }
    if (quota?.firstFreeAvailable == true) return 'Temps offert disponible';
    return '0 min disponibles';
  }

  @override
  Widget build(BuildContext context) {
    final c = consultation;
    final value = _serverTimeLabel(c);

    // Discret, sous le CTA : même libellé serveur qu'avant, une seule ligne.
    return Padding(
      key: const Key('home-time-card'),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 7,
        runSpacing: 2,
        children: [
          const PhosphorIcon(
            PhosphorIconsLight.hourglass,
            size: 14,
            color: AuryelColors.goldLight,
          ),
          Text(
            'TEMPS DISPONIBLE',
            style: AuryelText.body(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: AuryelColors.gold,
              letterSpacing: 1.5,
            ),
          ),
          Text(
            value,
            key: const Key('home-consultation-time-value'),
            style: AuryelText.body(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AuryelColors.textCream,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactCta extends StatelessWidget {
  const _CompactCta({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: SizedBox(
        width: double.infinity,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                gradient: AuryelColors.goldGradient,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AuryelText.body(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AuryelColors.backgroundDeep,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
