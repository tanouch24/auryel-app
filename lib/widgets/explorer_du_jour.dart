// Expérience du jour (11/11/2026, revue le 02/12/2026).
//
// - Une seule source : le serveur (`/api/app/explorer/daily-feature`), lue
//   par l'accueil ET l'onglet Expériences (jamais de calcul local).
// - Depuis le 02/12/2026, le serveur peut décrire la suggestion du jour
//   (`suggestion_v2` : type, offerte, titre, texte). La correspondance type
//   -> écran tient dans UNE table : [kSuggestionsDuJour]. Sans ce champ (ou
//   type inconnu), l'ancien comportement reste.
// - Une expérience payante qui n'est pas offerte : le serveur est interrogé
//   AVANT tout effort ; Premium ou tirage disponible -> ouverte, sinon la
//   fenêtre d'achat ([verifierAccesExperience]).
// - Jamais d'offre en détresse (`_detresse_bloque_marketing`) : ni prix ni
//   bouton vers les Tarifs.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../analytics/first_party_analytics.dart';
import '../api/api_client.dart' show ApiException;
import '../api/structured_explorer_api.dart' show SuggestionDuJour;
import '../data/explorer_du_jour_memo.dart';
import '../data/explorer_experience.dart';
import '../screens/carte_du_jour_screen.dart';
import '../screens/chiffre_mystere_screen.dart';
import '../screens/compat_signes_screen.dart';
import '../screens/compatibility_screen.dart';
import '../screens/crystal_ball_screen.dart';
import '../screens/dreams_screen.dart';
import '../screens/photo_explorer_screen.dart';
import '../screens/premium_screen.dart';
import '../screens/tirage_screen.dart';
import '../screens/yes_no_screen.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import 'achat_tirage.dart' show verifierAccesExperience, libelleTirageAUnite;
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
    this.suggestion,
  });

  final String experienceType;
  final bool isPremium;

  /// Le serveur refuse une nouvelle lecture pour l'instant : Premium dont la
  /// lecture du jour est faite, ou compte gratuit sans tirage disponible.
  final bool lectureFaite;

  /// `suggestion_v2` du serveur, gardée seulement si son type est connu de
  /// [kSuggestionsDuJour].
  final SuggestionDuJour? suggestion;

  /// L'expérience décrite par `suggestion_v2`, ou `null` (ancien serveur).
  ExperienceSuggeree? get experienceSuggeree =>
      suggestion == null ? null : kSuggestionsDuJour[suggestion!.type];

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
      // 03/12/2026 : la carte du jour et le Oui/Non ont déjà leur tuile sur
      // l'Accueil ; on ne les repropose pas en suggestion (doublon).
      final brute =
          feature.suggestion != null &&
              kDejaSurAccueil.contains(feature.suggestion!.type)
          ? null
          : feature.suggestion;
      final suggeree = brute == null ? null : kSuggestionsDuJour[brute.type];
      final suggestion = suggeree == null ? null : brute;
      final typeStatut = suggeree?.experienceType ?? feature.experienceType;
      ExplorerDuJourMemo.typeDuJour = typeStatut;
      var premium = false;
      var faite = false;
      final rewards = auth.rewardsApi;
      if (rewards != null) {
        try {
          final s = await rewards.getExplorerGenerationStatus(
            bearer: token,
            experienceType: typeStatut,
          );
          premium = s.isPremium;
          faite = !s.canGenerate;
        } catch (_) {}
      }
      return ExplorerDuJourEtat(
        experienceType: feature.experienceType,
        isPremium: premium,
        lectureFaite: faite,
        suggestion: suggestion,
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

/// Une expérience que la suggestion du jour (`suggestion_v2`) peut ouvrir.
class ExperienceSuggeree {
  const ExperienceSuggeree.gratuite({
    required String this.titreFixe,
    required String this.explicationFixe,
    required String this.image,
    required Widget Function() this.ecranFixe,
  }) : experienceType = null;

  const ExperienceSuggeree.guide(String type)
    : experienceType = type,
      image = null,
      titreFixe = null,
      explicationFixe = null,
      ecranFixe = null;

  /// Type Explorer côté serveur d'une expérience écrite par le guide
  /// (payante hors Premium) ; `null` pour une expérience toujours gratuite.
  final String? experienceType;

  /// Vignette d'une expérience gratuite (les payantes ont leur vidéo).
  final String? image;
  final String? titreFixe;
  final String? explicationFixe;
  final Widget Function()? ecranFixe;

  bool get payante => experienceType != null;
  String get titre => titreFixe ?? titreExperience(experienceType!);
  String get explication =>
      explicationFixe ?? explicationExperience(experienceType!);
  Widget ecran() => ecranFixe?.call() ?? ecranExperience(experienceType!);
}

/// Expériences déjà en tuile sur l'Accueil : jamais en suggestion du jour.
const Set<String> kDejaSurAccueil = {'carte_du_jour', 'oui_non'};

/// LA table de correspondance `suggestion_v2.type` -> expérience de l'appli.
/// Un type absent de cette table garde l'ancien comportement.
final Map<String, ExperienceSuggeree> kSuggestionsDuJour = {
  'carte_du_jour': ExperienceSuggeree.gratuite(
    titreFixe: 'Carte du jour',
    explicationFixe: 'Tire ta carte et découvre son message pour aujourd’hui.',
    image: 'assets/images/tarot/l_etoile.png',
    ecranFixe: () => const CarteDuJourScreen(),
  ),
  'oui_non': ExperienceSuggeree.gratuite(
    titreFixe: 'Oui / Non',
    explicationFixe: 'Pose une question fermée : ton guide te répond.',
    image: 'assets/images/tarot_card_back.webp',
    ecranFixe: () => const YesNoScreen(),
  ),
  'chiffre_mystere': ExperienceSuggeree.gratuite(
    titreFixe: 'Chiffre mystère',
    explicationFixe: 'Pense à un chiffre : je tente de le deviner.',
    image: 'assets/images/tarot/la_roue_de_fortune.png',
    ecranFixe: () => const ChiffreMystereScreen(),
  ),
  'signes_couple': ExperienceSuggeree.gratuite(
    titreFixe: 'Signes du couple',
    explicationFixe: 'Ton signe et le sien : ce qui vous rapproche.',
    // Même image que la tuile de l'onglet Expériences (03/12/2026) : la
    // fumée reste à « Compatibilité ».
    image: 'assets/images/tarot/le_monde.png',
    ecranFixe: () => const CompatSignesScreen(),
  ),
  'tarot': const ExperienceSuggeree.guide('tarot'),
  'boule': const ExperienceSuggeree.guide('crystal_ball'),
  'reves': const ExperienceSuggeree.guide('dreams'),
  'compatibilite': const ExperienceSuggeree.guide('compatibility'),
  'main': const ExperienceSuggeree.guide('palm'),
  'cafe': const ExperienceSuggeree.guide('coffee'),
};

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
String get kExplorerPremiumRequis =>
    'Cette expérience est écrite par ton guide : elle se débloque à l’unité '
    'ou avec Premium, depuis l’onglet Expériences.';

/// Le serveur n'a pas pu écrire la lecture (erreur 5xx ou
/// `explorer_generation_failed`) : rien n'a été décompté, ce qui a été saisi
/// est conservé.
const String kLectureNonEcrite =
    'Ton guide n’a pas pu écrire cette lecture. Rien n’a été utilisé : '
    'réessaie dans un instant.';

/// Pas de réseau : la demande n'est pas partie.
const String kConnexionImpossible =
    'Connexion impossible. Vérifie ton réseau : ce que tu as écrit est '
    'conservé.';

/// Lecture du jour déjà faite (`explorer_daily_quota_exhausted`, renvoyé
/// aux comptes Premium : chaque expérience une fois par jour).
/// Deux envois en même temps le jour où l'expérience est offerte : le
/// serveur répond `409 explorer_offer_already_used` (02/12/2026).
const String kOffreDejaUtilisee =
    'L’expérience offerte aujourd’hui vient d’être utilisée par une autre '
    'demande. Ce que tu as saisi est gardé : patiente un instant, puis '
    'réessaie.';

/// Vrai si [error] est le refus « offre du jour déjà utilisée ».
bool estOffreDejaUtilisee(Object error) =>
    error is ApiException && error.code == 'explorer_offer_already_used';

String messageQuotaExplorer(BuildContext context) =>
    'Tu as déjà fait cette lecture aujourd’hui. Elle revient demain.';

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
    final suggeree = etat.experienceSuggeree;
    final type = suggeree?.experienceType ?? etat.experienceType;
    FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
      'explorer_daily_opened',
      properties: {
        'experience_type': etat.suggestion?.type ?? etat.experienceType,
        'from': 'home',
      },
    );
    // Gratuite, ou payante offerte aujourd'hui : ouverture directe. Sinon le
    // serveur est interrogé avant tout effort (achat proposé si besoin).
    final directe =
        (suggeree != null && !suggeree.payante) ||
        (etat.suggestion?.offerte ?? false);
    if (!directe) {
      final ok = await verifierAccesExperience(context, experienceType: type);
      if (!ok || !mounted) {
        if (mounted) unawaited(_charger());
        return;
      }
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => suggeree?.ecran() ?? ecranExperience(type),
      ),
    );
    if (!mounted) return;
    unawaited(ConsultationScope.maybeOf(context)?.refresh());
    unawaited(_charger());
  }

  /// Ligne d'état sous la suggestion. Jamais « Reviens demain » pour un
  /// compte gratuit : il peut toujours la faire à l'unité.
  String _texteEtat(ExplorerDuJourEtat etat, {required bool premium}) {
    final suggeree = etat.experienceSuggeree;
    if (suggeree != null && !suggeree.payante) return 'Gratuite, chaque jour.';
    if (etat.suggestion?.offerte ?? false) return 'Offerte aujourd’hui.';
    if (premium) {
      return etat.lectureFaite
          ? 'Déjà faite aujourd’hui. Elle revient demain.'
          : 'Ta lecture t’attend.';
    }
    // Ancien serveur : l'expérience du jour, encore ouverte à ce compte.
    if (suggeree == null && !etat.lectureFaite) {
      return 'Ta lecture du jour est offerte.';
    }
    final credits =
        ConsultationScope.maybeOf(context)?.time?.tirageCredits ?? 0;
    if (credits > 0) return 'Avec un de tes tirages.';
    if (_enDetresse(context)) return 'À découvrir.';
    return '${libelleTirageAUnite(context)} ou avec Premium';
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
    final suggeree = etat.experienceSuggeree;
    final texte = remplacee
        ? 'À découvrir aujourd’hui'
        : _texteEtat(etat, premium: premium);
    final radius = BorderRadius.circular(20);
    final typeVisuel = suggeree?.experienceType ?? etat.experienceType;
    final video = suggeree != null && !suggeree.payante
        ? null
        : explorerVideoAssetFor(typeVisuel);
    final image = suggeree?.image ?? 'assets/images/explorer/$typeVisuel.jpg';
    final titre =
        etat.suggestion?.titre ??
        suggeree?.titre ??
        titreExperience(typeVisuel);
    final explication =
        etat.suggestion?.texte ??
        suggeree?.explication ??
        explicationExperience(typeVisuel);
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
                          child: video != null
                              ? VideoBoucle(asset: video)
                              : Image.asset(
                                  image,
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
                            // C40 : rétrécit sur petit écran, jamais coupé.
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                titre,
                                maxLines: 1,
                                style: AuryelText.displaySerif(fontSize: 21),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              explication,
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
                              maxLines: 3,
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
