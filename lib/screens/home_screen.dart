import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

// Legacy mission widgets remain available to their dedicated flows, but are
// intentionally not mounted on Home.
// ignore_for_file: unused_element, unused_element_parameter, unused_shown_name

import '../api/wellbeing_api.dart' show kWellbeingMissions;
import '../api/rewards_api.dart' show RewardRule;
import '../config/ads_config.dart';
import '../data/content_repository.dart';
import '../data/daily_like_store.dart';
import '../data/daily_share_tracker.dart';
import '../data/daily_thought.dart';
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
import '../widgets/explorer_du_jour.dart';
import '../widgets/advisors_carousel.dart' show AdvisorInfo, advisorByName;
import '../widgets/daily_message_sheet.dart';
import '../widgets/gold_button.dart';
import '../widgets/home_consult_sections.dart';
import '../widgets/home_daily_tiles.dart';
import '../widgets/home_machine_tile.dart';
import '../widgets/home_guide_card.dart';
import '../widgets/home_sky_card.dart';
import '../widgets/home_widget_banner.dart';
import '../widgets/web_push_home_card.dart';
import '../widgets/premium_decor.dart';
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
import '../widgets/icones_gravees.dart';
import '../config/app_mode.dart';
import '../widgets/ton_compte.dart';
import '../widgets/motivation_du_jour.dart';

import '../data/heure_paris.dart';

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

/// Hauteur utile minimale (sous la barre d'état, au-dessus des onglets)
/// pour que l'accueil tienne sans défiler ; en dessous, la page défile.
const double kHomeFitMinHeight = 660;

/// Accueil tourné vers la consultation (01/11/2026, après le 22/10) :
///
///  1. en-tête : AURYEL, série de jours et pastille de temps disponible
///     (le « + » ouvre les tarifs, jamais en détresse) ;
///  2. la carte du guide (portrait, statut vivant, DERNIER message du fil,
///     badge des non-lus, « Répondre à … ») — le seul bouton doré ;
///  3. « Consulter sur… » : Amour, Mon ex, Travail, Argent, Famille, Une
///     décision (brouillon dans le champ, jamais envoyé) ;
///  4. les autres guides (fiche, puis « Consulter ») ;
///  5. pastilles fines : ciel du jour + oui / non ;
///  6. la carte « Pensée du jour », phrase entière et partage en contour
///     (jamais en détresse), qui prend la place restante : tout tient sans
///     défiler ;
///  5. les bandeaux existants (web : notifications ; widget), sous l'écran.
///
/// L'offre à l'ouverture et la roue restent des fenêtres gérées par
/// [MainNavShell] (jamais en détresse) ; l'Explorer garde son onglet.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    this.thoughtRepository,
    this.skyLoader,
    this.dailyTiles,
    this.experienceDuJour,
  });

  /// Injecté par les tests ; en production la source est le pack local
  /// `assets/pensees/`.
  final DailyThoughtRepository? thoughtRepository;

  /// Injecté par les tests ; en production `GET /api/app/sky/today`.
  final SkyLoader? skyLoader;

  /// Injecté par les tests ; en production `GET /api/app/explorer/
  /// daily-feature` (expérience du jour).
  final Future<ExplorerDuJourEtat?> Function()? experienceDuJour;

  /// Pastilles de remplacement. `null` : ciel du jour, oui / non.
  /// La grande carte « Pensée du jour » est toujours ajoutée dessous.
  final List<Widget>? dailyTiles;

  @override
  Widget build(BuildContext context) {
    final state = AuryelStateScope.of(context);
    // Défensif : après un changement de compte / une connexion sur un nouvel
    // appareil, le profil local peut être absent (pas encore de récupération
    // serveur au login). `advisorByName('')` retombe alors sur le conseiller
    // par défaut (Séléna = `guide=selena` côté backend) au lieu de crasher.
    final advisor = advisorByName(state.selectedAdvisor ?? '');
    final variant = portraitVariantFor(
      advisor.guideKey,
      state.portraitVariantId,
    );

    return Container(
      decoration: const BoxDecoration(
        gradient: AuryelColors.backgroundGradient,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final prenom = state.firstName?.trim() ?? '';
                // 11/11/2026 (maquette écran 6, validée le 10/11) : bonjour,
                // UNE carte du guide et UN bouton principal, puis
                // « Aujourd'hui pour toi » et la pensée du jour. Plus de
                // pastille de temps ni de sujets ni de bande des guides.
                final firstScreen = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    Text(
                      // 02/12/2026 : « Bonjour Camille », plus en capitales.
                      prenom.isEmpty
                          ? 'Bonjour'
                          : 'Bonjour ${prenom[0].toUpperCase()}'
                                '${prenom.substring(1)}',
                      key: const Key('home-bonjour'),
                      style: AuryelText.overline(color: AuryelColors.gold),
                    ),
                    const SizedBox(height: 12),
                    HomeRetrouveGuide(
                      advisor: advisor,
                      portraitAsset: variant?.assetPath ?? advisor.assetPath,
                    ),
                    // 19/11/2026 (Nathanyel) : ce qu'il reste, dès
                    // l'Accueil.
                    const SizedBox(height: 14),
                    const TonCompteCarte(
                      prefixe: 'home-compte',
                      onglet: kTabHome,
                      compact: true,
                    ),
                    const SizedBox(height: 18),
                    // 21/12/2026 : la Salle du Tarot en grand, au-dessus
                    // des tuiles du jour (la petite tuile de la rangée est retirée).
                    const HomeMachineTile(grande: true),
                    const SizedBox(height: 22),
                    Text(
                      'AUJOURD’HUI POUR TOI',
                      style: AuryelText.overline(color: AuryelColors.gold),
                    ),
                    const SizedBox(height: 10),
                    HomeDailyTilesRow(
                      tiles:
                          dailyTiles ??
                          [
                            if (tirageVisible('horoscope'))
                              HomeSkyCard(loader: skyLoader, compact: true),
                            const HomeCardOfDayTile(),
                            if (tirageVisible('oui_non')) const HomeYesNoTile(),
                          ],
                    ),
                    const SizedBox(height: 12),
                    HomeThoughtCard(
                      repository: thoughtRepository,
                      compactShare: true,
                    ),
                    // 11/11/2026 : l'expérience du jour de l'Explorer
                    // (source unique : le serveur).
                    HomeExperienceDuJour(chargeur: experienceDuJour),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const Key('home-explorer-link'),
                        onPressed: () =>
                            MainNavScope.maybeOf(context)
                                ?.goToTab(kTabExplorer),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        child: Text(
                          'Voir toutes les expériences →',
                          style: AuryelText.body(
                            fontSize: 15,
                            color: AuryelColors.goldLight,
                          ),
                        ),
                      ),
                    ),
                    // 19/11/2026 (Nathanyel) : l'écran était trop vide en bas.
                    const SizedBox(height: 6),
                    const MotivationDuJour(),
                  ],
                );
                const pad = EdgeInsets.fromLTRB(20, 4, 20, 10);
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(padding: pad, child: firstScreen),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Web : « Reçois tes messages » (installation /
                            // push).
                            if (kIsWeb) const WebPushHomeCard(),
                            HomeWidgetBanner(guideName: advisor.name),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivateSpaceHeader extends StatelessWidget {
  const _PrivateSpaceHeader({required this.consultation});

  final ConsultationController? consultation;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(
        'AURYEL',
        style: AuryelText.displaySerif(
          fontSize: 16,
          weight: 600,
          letterSpacing: 6,
          color: AuryelColors.goldLight,
        ),
      ),
      const Spacer(),
      HomeTimePill(consultation: consultation),
    ],
  );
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
                      const IconeGravee(
                        IconeAuryel.profil,
                        taille: 20,
                        couleur: AuryelColors.goldLight,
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
                    const IconeGravee(
                      IconeAuryel.consultation,
                      taille: 16,
                      couleur: AuryelColors.goldLight,
                    ),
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
                  coachText('TON GUIDE'),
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
  // Non monté sur l'accueil depuis a4d0b8d ; gardé, mais protégé :
  // jamais d'offre en détresse, prix barré seulement face à un prix en euros.
  const _ConsultationOffers({required this.isPremium, this.distress = false});

  final bool isPremium;
  final bool distress;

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
            const IconeGravee(
              IconeAuryel.couronne,
              taille: 18,
              couleur: AuryelColors.goldLight,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                adsEnabled ? 'Premium actif · Sans publicité' : 'Premium actif',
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
    if (distress) return const SizedBox.shrink();
    final purchase = PurchaseScope.maybeOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _OfferCard(
          key: const Key('home-premium-offer'),
          title: 'Auryel Premium',
          detail: '100 réponses par mois',
          price: prixMensuelLabel(
            purchase?.offreMensuelle,
            purchase?.premiumProduct,
          ),
          footnote: adsEnabled ? 'Sans publicité' : null,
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
    this.strikePrice,
    this.badge,
  });

  final String title, detail, price, cta;
  final String? footnote;

  /// Offre exceptionnelle : ancien prix barré + petit badge (09/10/2026).
  final String? strikePrice;
  final String? badge;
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
                if (badge != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      badge!,
                      key: const Key('home-offer-badge'),
                      style: AuryelText.body(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.3,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                  ),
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
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (strikePrice != null)
                      Text(
                        strikePrice!,
                        style: AuryelText.body(
                          fontSize: 11.5,
                          color: AuryelColors.textMuted,
                        ).copyWith(decoration: TextDecoration.lineThrough),
                      ),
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
    final n = heureParis();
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
            child: IconeGravee(
              IconeAuryel.coeur,
              taille: 17,
              couleur: _liked ? AuryelColors.goldLight : AuryelColors.textMuted,
              active: _liked,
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

  static const Map<String, ({String label, IconeAuryel icon})> _labels = {
    'pensee': (label: 'Pensée du jour', icon: IconeAuryel.pensee),
    'tirage': (label: 'Carte du jour', icon: IconeAuryel.carteDuJour),
    'consultation': (label: 'Consultation', icon: IconeAuryel.consultation),
    'moment': (label: 'Prends ton temps', icon: IconeAuryel.lotus),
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
  final IconeAuryel icon;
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
                IconeGravee(icon, taille: 18, couleur: color),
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
