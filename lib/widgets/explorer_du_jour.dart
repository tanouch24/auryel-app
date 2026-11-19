// Expérience du jour de l'Explorer (11/11/2026, décision de Nathanyel).
//
// - Une seule source : le serveur (`/api/app/explorer/daily-feature`), lue
//   par l'accueil ET l'Explorer (jamais de calcul local).
// - Gratuite pour tous, 1 lecture par jour. Hors abonnement, les 5 autres
//   expériences sont verrouillées : « Disponible avec Premium ».
// - Premium : inchangé (toutes ouvertes, 1 lecture par jour pour chacune).
// - Jamais d'offre en détresse (`_detresse_bloque_marketing`) : ni prix ni
//   bouton vers les Tarifs.

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../analytics/first_party_analytics.dart';
import '../data/explorer_du_jour_memo.dart';
import '../data/explorer_experience.dart';
import '../screens/compatibility_screen.dart';
import '../screens/crystal_ball_screen.dart';
import '../screens/dreams_screen.dart';
import '../screens/photo_explorer_screen.dart';
import '../screens/premium_screen.dart';
import '../screens/tirage_screen.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../state/purchase_controller.dart';
import '../theme/auryel_theme.dart';
import 'gold_button.dart';
import 'main_nav_scope.dart';
import '../config/app_mode.dart';
import 'tuiles_animees.dart';
import 'explorer_generation_transition.dart';

/// Ce que l'appli sait de l'expérience du jour pour ce compte.
class ExplorerDuJourEtat {
  const ExplorerDuJourEtat({
    required this.experienceType,
    this.isPremium = false,
    this.lectureFaite = false,
  });

  final String experienceType;
  final bool isPremium;

  /// Lecture du jour déjà faite (le compte gratuit attend demain).
  final bool lectureFaite;

  /// Hors abonnement, une autre expérience que celle du jour est fermée.
  bool estVerrouillee(String type) => !isPremium && type != experienceType;
}

class ExplorerDuJour {
  ExplorerDuJour._();

  /// Lit l'expérience du jour et l'état du compte. `null` si hors ligne ou
  /// sans compte : l'Explorer ne verrouille alors rien (le serveur décide).
  static Future<ExplorerDuJourEtat?> charger(AuthController? auth) async {
    final api = auth?.structuredExplorerApi;
    if (auth == null || api == null) return null;
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) return null;
      final feature = await api.dailyFeature(bearer: token);
      ExplorerDuJourMemo.typeDuJour = feature.experienceType;
      var premium = false;
      var faite = false;
      final rewards = auth.rewardsApi;
      if (rewards != null) {
        try {
          final s = await rewards.getExplorerGenerationStatus(
            bearer: token,
            experienceType: feature.experienceType,
          );
          premium = s.isPremium;
          faite = !s.canGenerate;
        } catch (_) {}
      }
      return ExplorerDuJourEtat(
        experienceType: feature.experienceType,
        isPremium: premium,
        lectureFaite: faite,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Titre affiché d'une expérience (« Marc de café »).
String titreExperience(String type) {
  if (type == 'avis_recherche') return 'Avis de recherche';
  for (final e in kExplorerExperiences) {
    if (e.sourceType == type) return e.title;
  }
  return pourIphone('Tarot', 'Réflexion');
}

/// Explication courte de l'expérience (suggestion du jour, 19/11/2026).
String explicationExperience(String type) => coachText(switch (type) {
  'tarot' => pourIphone(
    'Tire trois cartes : ton guide t’aide à éclairer ta situation.',
    'Tire trois cartes pour réfléchir à ta situation avec ton guide.',
  ),
  'dreams' =>
    'Raconte ton rêve : ton guide t’aide à comprendre ce qu’il dit de toi.',
  'compatibility' =>
    'Regarde ce qui se joue entre toi et une personne qui compte.',
  'crystal_ball' => 'Pose ta question et découvre la vision du jour.',
  'palm' => 'Photographie ta main : ton guide lit les lignes de ta paume.',
  'coffee' => 'Photographie ta tasse : ton guide lit les formes du marc.',
  'soulmate' => 'Découvre le portrait de la personne qui te correspond.',
  _ => 'Une expérience à découvrir avec ton guide.',
});

/// Écran d'une expérience Explorer.
Widget ecranExperience(String type) => switch (type) {
  'crystal_ball' => const CrystalBallScreen(),
  'dreams' => const DreamsScreen(),
  'compatibility' => const CompatibilityScreen(),
  'palm' => const PhotoExplorerScreen(experienceType: 'palm'),
  'coffee' => const PhotoExplorerScreen(experienceType: 'coffee'),
  _ => const TirageScreen(explorerGeneration: true),
};

/// « Disponible avec Premium · 2,99 € le premier mois » : le prix vient de
/// Google Play (jamais écrit en dur) ; sans prix connu, la phrase s'arrête.
String disponibleAvecPremium(BuildContext context) {
  final offre = PurchaseScope.maybeOf(context)?.offreMensuelle;
  if (offre?.prixPremierMois != null) {
    return 'Disponible avec Premium · ${offre!.prixPremierMois} le premier '
        'mois';
  }
  if (offre != null) {
    return 'Disponible avec Premium · ${offre.prixMensuel} par mois';
  }
  return 'Disponible avec Premium';
}

/// iPhone : expérience suggérée quand celle du serveur n'y existe pas.
String suggestionIphone(DateTime jour) {
  const types = ['tarot', 'dreams', 'compatibility'];
  final rang = DateTime(
    jour.year,
    jour.month,
    jour.day,
  ).difference(DateTime(jour.year)).inDays;
  return types[rang % types.length];
}

/// Expérience fermée hors abonnement (le serveur a répondu
/// `explorer_premium_required`). Sans prix : peut s'afficher en détresse.
String get kExplorerPremiumRequis => pourIphone(
  'Ce tirage est écrit par ton guide : il se débloque à l’unité ou avec '
      'Premium, depuis l’onglet Tirages.',
  'Cette expérience est écrite par ton coach : elle se débloque à l’unité '
      'ou avec Premium, depuis l’onglet Expériences.',
);

/// Lecture du jour déjà faite (`explorer_daily_quota_exhausted`).
String messageQuotaExplorer(BuildContext context) {
  final premium =
      ConsultationScope.maybeReadOf(context)?.quota?.isPremium ?? false;
  return premium
      ? 'Tu as déjà fait ta lecture du jour ici. Reviens demain.'
      : 'Reviens demain pour l’expérience du jour.';
}

bool _enDetresse(BuildContext context) =>
    ConsultationScope.maybeReadOf(context)?.distress ?? false;

/// Ouvre la page Tarifs (onglet, sinon page seule).
void ouvrirTarifsDepuisExplorer(BuildContext context, {required String from}) {
  FirstPartyAnalyticsScope.maybeReadOf(context)
      ?.log('explorer_premium_tap', properties: {'from': from});
  final nav = MainNavScope.maybeOf(context);
  if (nav != null) {
    nav.goToTab(kTabTarifs);
  } else {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const PremiumScreen()));
  }
}

/// Fenêtre d'une expérience verrouillée (compte gratuit).
Future<void> ouvrirExperienceVerrouillee(
  BuildContext context, {
  required String experienceType,
  required String typeDuJour,
}) {
  FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
    'explorer_locked_tapped',
    properties: {'experience_type': experienceType},
  );
  final detresse = _enDetresse(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => Container(
      key: const Key('explorer-verrou-sheet'),
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      decoration: const BoxDecoration(
        color: AuryelColors.backgroundMid,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AuryelColors.hairlineGold)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AuryelColors.hairlineGold,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Center(
              child: PhosphorIcon(
                PhosphorIconsLight.lockSimple,
                size: 26,
                color: AuryelColors.goldLight,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              titreExperience(experienceType),
              textAlign: TextAlign.center,
              style: AuryelText.displaySerif(fontSize: 28),
            ),
            const SizedBox(height: 8),
            Text(
              detresse
                  ? 'Cette expérience fait partie de Premium.'
                  : disponibleAvecPremium(sheetContext),
              key: const Key('explorer-verrou-texte'),
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Aujourd’hui, l’expérience offerte est : '
              '${titreExperience(typeDuJour).toLowerCase()}.',
              textAlign: TextAlign.center,
              style: AuryelText.bodySecondary(),
            ),
            if (!detresse) ...[
              const SizedBox(height: 20),
              AuryelGoldButton(
                key: const Key('explorer-verrou-tarifs'),
                label: 'Voir les tarifs',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  ouvrirTarifsDepuisExplorer(context, from: 'locked');
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Pastille sobre « Aujourd'hui » (sans émoticône).
class BadgeAujourdhui extends StatelessWidget {
  const BadgeAujourdhui({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('explorer-badge-aujourdhui'),
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 7 : 9,
      vertical: compact ? 2 : 3,
    ),
    decoration: BoxDecoration(
      color: AuryelColors.backgroundDeep.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: AuryelColors.gold.withValues(alpha: 0.7)),
    ),
    child: Text(
      'AUJOURD’HUI',
      style: AuryelText.overline(color: AuryelColors.goldLight)
          .copyWith(fontSize: compact ? 8.5 : 9.5, letterSpacing: 1.8),
    ),
  );
}

/// Petit cadenas posé sur une vignette verrouillée.
class CadenasDiscret extends StatelessWidget {
  const CadenasDiscret({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 28,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: AuryelColors.backgroundDeep.withValues(alpha: 0.72),
      border: Border.all(color: AuryelColors.hairlineGold),
    ),
    child: const PhosphorIcon(
      PhosphorIconsLight.lockSimple,
      size: 14,
      color: AuryelColors.goldLight,
    ),
  );
}

/// Accueil (11/11/2026) : l'expérience du jour, la même que dans l'Explorer.
/// Rien ne s'affiche tant que le serveur ne l'a pas donnée.
class HomeExperienceDuJour extends StatefulWidget {
  const HomeExperienceDuJour({super.key, this.chargeur});

  /// Injecté par les tests.
  final Future<ExplorerDuJourEtat?> Function()? chargeur;

  @override
  State<HomeExperienceDuJour> createState() => _HomeExperienceDuJourState();
}

class _HomeExperienceDuJourState extends State<HomeExperienceDuJour> {
  ExplorerDuJourEtat? _etat;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  Future<void> _charger() async {
    if (!mounted) return;
    final etat =
        await (widget.chargeur?.call() ??
            ExplorerDuJour.charger(AuthScope.maybeOf(context)));
    if (mounted) setState(() => _etat = etat);
  }

  Future<void> _ouvrir(ExplorerDuJourEtat etat) async {
    FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
      'explorer_daily_opened',
      properties: {'experience_type': etat.experienceType, 'from': 'home'},
    );
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ecranExperience(etat.experienceType),
      ),
    );
    _charger();
  }

  @override
  Widget build(BuildContext context) {
    final serveur = _etat;
    if (serveur == null) return const SizedBox.shrink();
    // iPhone : jamais un divertissement laissé à Android (19/11/2026) ; on
    // suggère alors une expérience gardée sur iPhone, ouverte depuis
    // l'onglet Expériences.
    final remplacee = !tirageVisible(serveur.experienceType);
    final etat = remplacee
        ? ExplorerDuJourEtat(
            experienceType: suggestionIphone(DateTime.now()),
            isPremium: serveur.isPremium,
            lectureFaite: true,
          )
        : serveur;
    final premium =
        etat.isPremium ||
        (ConsultationScope.maybeOf(context)?.quota?.isPremium ?? false);
    final texte = premium
        ? 'Ta lecture t’attend.'
        : remplacee
        ? 'À découvrir aujourd’hui'
        : etat.lectureFaite
        ? 'Reviens demain pour l’expérience du jour.'
        : 'Ta lecture du jour est offerte.';
    final radius = BorderRadius.circular(20);
    final titre = titreExperience(etat.experienceType);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 19/11/2026 (Nathanyel) : « la suggestion du jour », pour tous.
          Text(
            'TA SUGGESTION DU JOUR',
            key: const Key('home-suggestion-titre'),
            style: AuryelText.overline(color: AuryelColors.goldLight)
                .copyWith(fontSize: 10.5, letterSpacing: 2.4),
          ),
          const SizedBox(height: 8),
          Semantics(
            button: true,
            label: 'Suggestion du jour : $titre. $texte',
            excludeSemantics: true,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const Key('home-experience-du-jour'),
                borderRadius: radius,
                onTap: () => remplacee
                    ? MainNavScope.maybeOf(context)?.goToTab(kTabExplorer)
                    : _ouvrir(etat),
                child: Ink(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AuryelColors.glassSurface,
                    borderRadius: radius,
                    border: Border.all(color: AuryelColors.hairlineGold),
                  ),
                  child: Row(
                    children: [
                      // Carré animé : la vidéo de l'expérience en boucle.
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          width: 96,
                          height: 96,
                          child:
                              explorerVideoAssetFor(etat.experienceType) != null
                              ? VideoBoucle(
                                  asset: explorerVideoAssetFor(
                                    etat.experienceType,
                                  )!,
                                )
                              : Image.asset(
                                  'assets/images/explorer/${etat.experienceType}.jpg',
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const ColoredBox(
                                    color: AuryelColors.surface,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              titre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AuryelText.displaySerif(fontSize: 21),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              explicationExperience(etat.experienceType),
                              key: const Key('home-suggestion-explication'),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: AuryelText.body(
                                fontSize: 12.5,
                                height: 1.3,
                                color: AuryelColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              texte,
                              key: const Key('home-experience-du-jour-texte'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AuryelText.body(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AuryelColors.goldLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const PhosphorIcon(
                        PhosphorIconsLight.caretRight,
                        size: 16,
                        color: AuryelColors.goldLight,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
