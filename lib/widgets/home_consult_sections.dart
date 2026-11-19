import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../data/guide_profiles.dart';
import '../data/streak_sync.dart';
import '../screens/advisor_detail_screen.dart';
import '../screens/premium_screen.dart' show showRechargeSheet;
import '../state/auryel_state.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import 'advisors_carousel.dart';
import 'home_guide_card.dart' show openGuideChat;
import 'main_nav_scope.dart';
import '../config/app_mode.dart';

/// Accueil tourné vers la consultation (01/11/2026) : ce qui entoure la
/// carte du guide.
///
///  * [HomeTimePill] : temps disponible en haut à droite, toujours visible,
///    série de jours à côté ; le « + » ouvre la feuille « Ajouter du
///    temps » (jamais en détresse) ;
///  * [HomeThemeChips] : « Consulter sur… » Amour, Mon ex, Travail…, un
///    appui ouvre la discussion avec le sujet en brouillon ;
///  * [HomeGuidesStrip] : les autres guides, un appui ouvre leur fiche.

/// « + » de la pastille : feuille « Ajouter du temps » (heure, packs,
/// lien Premium) par-dessus l'écran ; jamais en détresse.
void openRecharge(BuildContext context) => showRechargeSheet(context);

class HomeTimePill extends StatelessWidget {
  const HomeTimePill({super.key, required this.consultation});

  final ConsultationController? consultation;

  /// Valeur courte affichée dans la pastille (« 18 min », « 3 h 20 min »).
  static String shortLabel(ConsultationController? c) {
    final t = c?.time;
    if (t == null) {
      if (c?.quota?.firstFreeAvailable == true) return '3 réponses offertes';
      return '…';
    }
    // Étape 5 (11/11/2026) : réponses du guide d'abord.
    if (t.repliesTotal > 0) {
      return ConsultationController.formatReplies(t.repliesTotal);
    }
    final quota = c?.quota;
    final premium = t.premiumRemainingSeconds;
    if (quota?.isPremium == true && premium > 0) {
      return ConsultationController.formatEnReponses(t.totalRemainingSeconds);
    }
    if (t.totalRemainingSeconds <= 0 && quota?.firstFreeAvailable == true) {
      return '3 réponses offertes';
    }
    // 12/11/2026 : plus rien -> en réponses, jamais « 0 min ».
    if (t.totalRemainingSeconds <= 0) {
      return ConsultationController.kAucuneReponse;
    }
    return ConsultationController.formatEnReponses(t.totalRemainingSeconds);
  }

  @override
  Widget build(BuildContext context) {
    final c = consultation;
    final distress = c?.distress ?? false;
    final label = shortLabel(c);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<StreakView>(
          valueListenable: StreakSync.instance.view,
          builder: (context, streak, _) {
            if (streak.current <= 0) return const SizedBox.shrink();
            final lit = streak.activeToday;
            return Padding(
              key: const Key('home-streak'),
              padding: const EdgeInsets.only(right: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PhosphorIcon(
                    lit ? PhosphorIconsFill.flame : PhosphorIconsRegular.flame,
                    size: 14,
                    color: lit
                        ? AuryelColors.goldLight
                        : AuryelColors.textMuted,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${streak.current}',
                    style: AuryelText.body(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AuryelColors.textSecondary,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        Semantics(
          button: !distress,
          label: 'Ce qu’il te reste : $label',
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              key: const Key('home-time-pill'),
              borderRadius: BorderRadius.circular(999),
              onTap: distress ? null : () => openRecharge(context),
              child: Ink(
                padding: EdgeInsets.fromLTRB(10, 5, distress ? 11 : 5, 5),
                decoration: BoxDecoration(
                  color: AuryelColors.gold.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AuryelColors.hairlineGold),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const PhosphorIcon(
                      PhosphorIconsLight.hourglass,
                      size: 14,
                      color: AuryelColors.goldLight,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      key: const Key('home-consultation-time-value'),
                      maxLines: 1,
                      style: AuryelText.body(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                    if (!distress) ...[
                      const SizedBox(width: 6),
                      Container(
                        key: const Key('home-time-recharge'),
                        width: 18,
                        height: 18,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AuryelColors.goldMetalGradient,
                        ),
                        alignment: Alignment.center,
                        child: const PhosphorIcon(
                          PhosphorIconsBold.plus,
                          size: 11,
                          color: AuryelColors.backgroundDeep,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Petit titre de section de l'accueil (« CONSULTER SUR… », « TES GUIDES »).
class HomeSectionTitle extends StatelessWidget {
  const HomeSectionTitle({super.key, required this.label, this.action});

  final String label;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AuryelText.overline(color: AuryelColors.gold)
              .copyWith(fontSize: 9.5, letterSpacing: 2.4),
        ),
      ),
      ?action,
    ],
  );
}

class HomeThemeChips extends StatelessWidget {
  const HomeThemeChips({super.key, required this.advisor});

  /// Guide attitré : c'est avec lui que s'ouvre la discussion.
  final AdvisorInfo advisor;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('home-theme-chips'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const HomeSectionTitle(label: 'CONSULTER SUR…'),
        const SizedBox(height: 7),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: kConsultThemes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 7),
            itemBuilder: (context, i) {
              final theme = kConsultThemes[i];
              return ConsultThemeChip(
                key: Key('home-theme-${theme.key}'),
                theme: theme,
                onTap: () => openGuideChat(
                  context,
                  advisor: advisor,
                  initialMessage: theme.phrase,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Puce d'un thème de consultation (accueil, fiche guide).
class ConsultThemeChip extends StatelessWidget {
  const ConsultThemeChip({
    super.key,
    required this.theme,
    required this.onTap,
    this.selected = false,
  });

  final ConsultTheme theme;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? AuryelColors.gold.withValues(alpha: 0.22)
                : AuryelColors.glassSurface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? AuryelColors.goldLight.withValues(alpha: 0.8)
                  : AuryelColors.hairlineGold,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PhosphorIcon(theme.icon, size: 14, color: AuryelColors.goldLight),
              const SizedBox(width: 6),
              Text(
                theme.label,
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
    );
  }
}

class HomeGuidesStrip extends StatelessWidget {
  const HomeGuidesStrip({super.key, required this.current});

  /// Guide attitré : il est déjà en grand au-dessus, on ne le répète pas.
  final AdvisorInfo current;

  @override
  Widget build(BuildContext context) {
    final others = [
      for (final a in kAdvisors)
        if (a.guideKey != current.guideKey) a,
    ];
    final nav = MainNavScope.maybeOf(context);
    return Column(
      key: const Key('home-guides-strip'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeSectionTitle(
          label: coachText('TES AUTRES GUIDES'),
          action: nav == null
              ? null
              : GestureDetector(
                  key: const Key('home-guides-see-all'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => nav.goToTab(kTabConsultation),
                  child: Text(
                    'Tout voir ›',
                    style: AuryelText.body(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AuryelColors.goldLight,
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 86,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: others.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, i) => _GuideBubble(advisor: others[i]),
          ),
        ),
      ],
    );
  }
}

/// Spécialité courte pour les petites étiquettes (« AMOUR & RUPTURE » ->
/// « Amour & rupture »).
String shortSpecialty(String specialty) {
  final lower = specialty.toLowerCase();
  if (lower.isEmpty) return lower;
  return lower[0].toUpperCase() + lower.substring(1);
}

/// Ouvre la fiche d'un guide (consulter sans changer de guide attitré).
void openAdvisorProfile(BuildContext context, AdvisorInfo advisor) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AdvisorDetailScreen(
        advisor: advisor,
        selectedAdvisorName: AuryelStateScope.of(context).selectedAdvisor,
      ),
    ),
  );
}

class _GuideBubble extends StatelessWidget {
  const _GuideBubble({required this.advisor});

  final AdvisorInfo advisor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${advisor.name}, ${shortSpecialty(advisor.specialty)}',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: Key('home-guide-${advisor.guideKey}'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => openAdvisorProfile(context, advisor),
          child: SizedBox(
            width: 70,
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      padding: const EdgeInsets.all(1.6),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AuryelColors.goldGradient,
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          advisor.assetPath,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const ColoredBox(color: AuryelColors.surface),
                        ),
                      ),
                    ),
                    // Point vert : un guide répond tout de suite, jour et nuit.
                    Positioned(
                      right: 1,
                      bottom: 1,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AuryelColors.available,
                          border: Border.all(
                            color: AuryelColors.backgroundDeep,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  advisor.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AuryelText.guideName(fontSize: 15),
                ),
                Text(
                  shortSpecialty(advisor.specialty),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AuryelText.body(
                    fontSize: 9,
                    color: AuryelColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Temps de bienvenue encore à utiliser (compte gratuit, jamais en
/// détresse) : les 20 minutes offertes, ouvertes ou pas encore.
bool hasWelcomeTime(ConsultationController? c) {
  final quota = c?.quota;
  if (c == null || quota == null || quota.isPremium || c.distress) {
    return false;
  }
  return quota.firstFreeAvailable ||
      (c.time?.firstFreeRemainingSeconds ?? 0) > 0;
}

/// Bandeau « offre de bienvenue » (01/11/2026) : dit clairement que les
/// premières minutes sont offertes, avec le guide de son choix. Montré
/// seulement à un compte gratuit qui a encore ce temps, jamais en détresse.
class WelcomeTimeBanner extends StatelessWidget {
  const WelcomeTimeBanner({super.key, required this.consultation});

  final ConsultationController? consultation;

  @override
  Widget build(BuildContext context) {
    final c = consultation;
    if (!hasWelcomeTime(c)) return const SizedBox.shrink();
    final seconds = c!.time?.firstFreeRemainingSeconds ?? 0;
    final label = seconds > 0
        ? '${ConsultationController.formatEnReponses(seconds)} offertes'
        : '3 réponses offertes';
    return Container(
      key: const Key('welcome-time-banner'),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [
            AuryelColors.gold.withValues(alpha: 0.20),
            AuryelColors.gold.withValues(alpha: 0.06),
          ],
        ),
        border: Border.all(
          color: AuryelColors.goldLight.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          const PhosphorIcon(
            PhosphorIconsFill.gift,
            size: 20,
            color: AuryelColors.goldLight,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label ',
                    style: AuryelText.body(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AuryelColors.goldLight,
                    ),
                  ),
                  TextSpan(
                    text: coachText(
                      'avec le guide de ton choix, sans carte bancaire.',
                    ),
                    style: AuryelText.body(
                      fontSize: 13,
                      color: AuryelColors.textCream,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
