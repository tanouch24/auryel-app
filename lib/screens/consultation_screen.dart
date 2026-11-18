import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/api_client.dart';
import '../data/advisor_audio.dart';
import '../data/consultation.dart';
import '../data/portrait_variant.dart';
import '../analytics/first_party_analytics.dart';
import '../state/auryel_state.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../state/unread_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/advisors_carousel.dart'
    show AdvisorInfo, advisorByGuideKey, advisorByNameOrNull, kAdvisors;
import '../data/guide_profiles.dart';
import '../widgets/home_consult_sections.dart';
import '../widgets/home_guide_card.dart' show openGuideChat;
import '../widgets/main_nav_scope.dart';
import '../widgets/premium_decor.dart';
import '../widgets/premium_page_scaffold.dart' show PremiumPageHeading;
import 'adult_gate.dart';
import 'chat_screen.dart';
import 'journal_screen.dart';
import 'onboarding/email_auth_screen.dart';
import '../widgets/icones_gravees.dart';
import '../config/app_mode.dart';

/// Onglet central « CONSULTATION » — annuaire des guides (01/11/2026,
/// remplace J6-F2 « fil du guide personnel uniquement »).
///
/// Discussions en cours en haut, puis les 10 guides filtrables par thème,
/// chacun avec « Consulter ». Consulter un autre guide ne change pas le
/// guide attitré (ça reste une action volontaire de sa fiche ou du Profil).
///
///  - au chargement (et à chaque retour sur l'onglet / retour du chat) :
///    `ConsultationController.refreshConsultations()` ;
///  - liste vide -> CTA d'ouverture avec le guide attribué ;
///  - liste non vide -> uniquement le fil du guide attribué ;
///  - tap sur une carte -> `ChatScreen(consultationId, advisor)` EXACTS. Aucun
///    repli silencieux : conseiller inconnu -> erreur utilisateur contrôlée ;
///  - le temps disponible vient du serveur (`ConsultationController`), aucun
///    recalcul local.
class ConsultationScreen extends StatefulWidget {
  const ConsultationScreen({
    super.key,
    this.audioOverride,
    this.pendingContext,
    this.notificationAdvisorId,
    this.initialAdvisorId,
    this.initialPortraitVariantId,
    this.onboardingEntry = false,
    this.onFirstConsultationExitToHome,
    this.playIntroAudio = true,
    this.showBack = false,
  });

  /// Transmis au sélecteur de conseillers (aucun canal plateforme en test).
  final AdvisorAudio? audioOverride;
  final String? pendingContext;
  final ValueNotifier<String?>? notificationAdvisorId;
  final String? initialAdvisorId;
  final String? initialPortraitVariantId;
  final bool onboardingEntry;
  final VoidCallback? onFirstConsultationExitToHome;
  final bool playIntroAudio;

  /// Ouvert par-dessus un autre écran (Bien-être, Mes proches, Oui/Non) :
  /// affiche un retour. Jamais dans l'onglet Consultation.
  final bool showBack;

  @override
  State<ConsultationScreen> createState() => _ConsultationScreenState();
}

class _ConsultationScreenState extends State<ConsultationScreen> {
  bool _refreshedOnce = false;
  int? _lastTabIndex;
  bool _busy = false;
  bool _openingNotification = false;
  bool _initialOpening = false;
  bool _initialOpened = false;

  @override
  void initState() {
    super.initState();
    widget.notificationAdvisorId?.addListener(_openNotificationAdvisor);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _openNotificationAdvisor(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _openInitialGuide());
  }

  @override
  void dispose() {
    widget.notificationAdvisorId?.removeListener(_openNotificationAdvisor);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // `IndexedStack` garde l'onglet monté : on rafraîchit la LISTE chaque fois
    // qu'il (re)devient visible — l'aperçu / l'activité reflètent le dernier
    // état sans rouvrir aucun chat.
    final idx = MainNavScope.maybeOf(context)?.currentIndex;
    if (idx != null && idx != _lastTabIndex) {
      final wasElsewhere = _lastTabIndex != null && _lastTabIndex != idx;
      _lastTabIndex = idx;
      if (idx == kTabConsultation && (wasElsewhere || !_refreshedOnce)) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
      }
    }
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    _refreshedOnce = true;
    await ConsultationScope.maybeReadOf(context)?.refreshConsultations();
  }

  AdvisorInfo? _preferredAdvisor(BuildContext context) {
    final initial = widget.initialAdvisorId;
    if (initial != null && initial.isNotEmpty) {
      return advisorByGuideKey(initial);
    }
    final element = context
        .getElementForInheritedWidgetOfExactType<AuryelStateScope>();
    final state = element?.widget is AuryelStateScope
        ? (element!.widget as AuryelStateScope).notifier
        : null;
    return advisorByNameOrNull(state?.selectedAdvisor);
  }

  Future<void> _openInitialGuide() async {
    if (!mounted || _initialOpening || _initialOpened) return;
    final advisorId = widget.initialAdvisorId;
    if (!widget.onboardingEntry || advisorId == null || advisorId.isEmpty) {
      return;
    }
    final advisor = advisorByGuideKey(advisorId);
    final controller = _controller;
    if (advisor == null || controller == null) return;
    _initialOpening = true;
    setState(() => _busy = true);
    try {
      // POST /open ne consomme aucun temps ; le premier POST /message reste
      // l'unique autorité serveur pour démarrer first_free.
      final dto = await controller.openAdvisor(advisorId);
      if (!mounted) return;
      _initialOpened = true;
      setState(() => _busy = false);
      unawaited(
        FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
          'first_consultation_opened',
          properties: {'advisor_id': advisorId},
          idempotencyKey: 'first_consultation_opened:${dto.id}',
        ),
      );
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            consultationId: dto.id,
            advisor: advisor,
            portraitVariantId: widget.initialPortraitVariantId,
            onboardingIntro: true,
            playIntroAudio: widget.playIntroAudio,
            onFirstConsultationExitToHome: widget.onFirstConsultationExitToHome,
            onIntroReady: _completeOnboarding,
          ),
        ),
      );
      await _refresh();
    } on ApiUnauthorizedException {
      if (!mounted) return;
      setState(() => _busy = false);
      await AuthScope.of(context).invalidateSession();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
        (route) => false,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        _snack('Connexion impossible — réessaie.');
      }
    } finally {
      _initialOpening = false;
    }
  }

  void _completeOnboarding() {
    final state = AuryelStateScope.of(context);
    final auth = AuthScope.maybeOf(context);
    unawaited(state.completeOnboarding(userId: auth?.account?.userId));
  }

  Future<void> _openNotificationAdvisor() async {
    if (!mounted || _openingNotification) return;
    final advisorId = widget.notificationAdvisorId?.value;
    if (advisorId == null || advisorId.isEmpty) return;
    _openingNotification = true;
    try {
      await _refresh();
      if (!mounted) return;
      ConsultationSummaryDto? summary;
      for (final item
          in _controller?.consultations ?? const <ConsultationSummaryDto>[]) {
        if (item.advisorId == advisorId) {
          summary = item;
          break;
        }
      }
      widget.notificationAdvisorId?.value = null;
      if (summary != null) {
        await _openThread(summary, markReadOnOpen: true);
      }
    } finally {
      _openingNotification = false;
    }
  }

  ConsultationController? get _controller =>
      ConsultationScope.maybeReadOf(context);

  Future<void> _openThread(
    ConsultationSummaryDto summary, {
    String? initialMessage,
    bool markReadOnOpen = true,
  }) async {
    final advisor = advisorByGuideKey(summary.advisorId);
    if (advisor == null) {
      // Aucun repli vers Séléna / kAdvisors.first : on n'ouvre pas un mauvais
      // conseiller. Erreur utilisateur contrôlée.
      _snack('Cette consultation est momentanément indisponible.');
      return;
    }
    if (markReadOnOpen) {
      unawaited(UnreadScope.maybeReadOf(context)?.markRead('consultation'));
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          consultationId: summary.id,
          advisor: advisor,
          portraitVariantId: portraitVariantFor(advisor.guideKey, null)?.id,
          initialMessage: initialMessage,
        ),
      ),
    );
    // Retour du chat -> on revient sur la LISTE et on rafraîchit l'aperçu.
    await _refresh();
  }

  Future<void> _openPreferredConsultation() async {
    if (_busy) return;
    final controller = _controller;
    final advisor = _preferredAdvisor(context);
    if (controller == null || advisor == null) {
      _snack(coachText('Ton guide n’est pas encore disponible.'));
      return;
    }
    final existing = <String, ConsultationSummaryDto>{
      for (final c in controller.consultations) c.advisorId: c,
    };

    final known = existing[advisor.guideKey];
    if (known != null) {
      await _openThread(known, initialMessage: widget.pendingContext);
      return;
    }

    // Le seul POST /open possible ici concerne le guide déjà attribué.
    setState(() => _busy = true);
    try {
      final dto = await controller.openAdvisor(advisor.guideKey);
      if (!mounted) return;
      setState(() => _busy = false);
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            consultationId: dto.id,
            advisor: advisor,
            portraitVariantId: portraitVariantFor(advisor.guideKey, null)?.id,
            initialMessage: widget.pendingContext,
          ),
        ),
      );
      await _refresh();
    } on ApiUnauthorizedException {
      if (!mounted) return;
      setState(() => _busy = false);
      await AuthScope.of(context).invalidateSession();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
        (route) => false,
      );
    } on ApiForbiddenException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      final code = e.code ?? e.body['error']?.toString();
      // Mineur déclaré : message du serveur déjà affiché, rien d'autre.
      if (code == kMinorDeclaredCode) return;
      if (code == 'age_verification_required' || code == 'adult_required') {
        // 403 âge : jamais « réessaie ». On réutilise AdultGate (autorité
        // serveur forcée) qui route vers `needsDob` ou l'écran bloqué.
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const AdultGate(forceServerCheck: true),
          ),
          (route) => false,
        );
      } else {
        _snack('Connexion impossible — réessaie.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('Connexion impossible — réessaie.');
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    // Style premium : fond nuit étoilé commun (accueil, Explorer, Bien-être).
    return Material(
      color: AuryelColors.backgroundDeep,
      child: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            bottom: false,
            child: controller == null
                ? _Body(
                    controller: null,
                    onStart: _openPreferredConsultation,
                    preferredAdvisor: _preferredAdvisor(context),
                    onOpen: _openThread,
                    busy: _busy,
                    showBack: widget.showBack,
                    unreadAdvisorIds:
                        UnreadScope.maybeOf(context)?.consultationAdvisorIds ??
                        const <String>{},
                  )
                : ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) => _Body(
                      controller: controller,
                      onStart: _openPreferredConsultation,
                      preferredAdvisor: _preferredAdvisor(context),
                      onOpen: _openThread,
                      busy: _busy,
                      showBack: widget.showBack,
                      unreadAdvisorIds:
                          UnreadScope.maybeOf(context)
                              ?.consultationAdvisorIds ??
                          const <String>{},
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _Body extends StatelessWidget {
  const _Body({
    required this.controller,
    required this.onStart,
    required this.preferredAdvisor,
    required this.onOpen,
    required this.busy,
    required this.unreadAdvisorIds,
    this.showBack = false,
  });

  final ConsultationController? controller;
  final VoidCallback onStart;
  final AdvisorInfo? preferredAdvisor;
  final ValueChanged<ConsultationSummaryDto> onOpen;
  final bool busy;
  final Set<String> unreadAdvisorIds;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    // Toutes les discussions en cours (un fil par guide), dans l'ordre du
    // serveur.
    // (Un fil d'un guide inconnu n'est jamais présenté.)
    final consultations = [
      for (final item in c?.consultations ?? const <ConsultationSummaryDto>[])
        if (advisorByGuideKey(item.advisorId) != null) item,
    ];
    final loading = (c?.consultationsLoading ?? false) && consultations.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showBack)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 8, top: 4),
              child: IconButton(
                key: const Key('consultation-back-button'),
                tooltip: 'Retour',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const PhosphorIcon(
                  PhosphorIconsRegular.arrowLeft,
                  size: 21,
                  color: AuryelColors.textSecondary,
                ),
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(24, showBack ? 4 : 18, 20, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Expanded(
                child: PremiumPageHeading(
                  eyebrow: 'Auryel',
                  title: 'Consulter',
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: HomeTimePill(consultation: c),
              ),
            ],
          ),
        ),
        Expanded(
          child: _GuideDirectory(
            consultations: consultations,
            loading: loading,
            preferredAdvisor: preferredAdvisor,
            onOpen: onOpen,
            onStartPreferred: busy ? null : onStart,
            unreadAdvisorIds: unreadAdvisorIds,
          ),
        ),
      ],
    );
  }
}

/// Annuaire des guides (01/11/2026) : discussions en cours en haut, puis
/// les 10 guides filtrables par thème. Chaque ligne a son bouton
/// « Consulter » ; un appui sur la ligne ouvre la fiche du guide. Aucun
/// compteur ni avis : le point vert dit seulement qu'un guide répond tout
/// de suite, ce qui est vrai jour et nuit.
class _GuideDirectory extends StatefulWidget {
  const _GuideDirectory({
    required this.consultations,
    required this.loading,
    required this.preferredAdvisor,
    required this.onOpen,
    required this.onStartPreferred,
    required this.unreadAdvisorIds,
  });

  final List<ConsultationSummaryDto> consultations;
  final bool loading;
  final AdvisorInfo? preferredAdvisor;
  final ValueChanged<ConsultationSummaryDto> onOpen;
  final VoidCallback? onStartPreferred;
  final Set<String> unreadAdvisorIds;

  @override
  State<_GuideDirectory> createState() => _GuideDirectoryState();
}

class _GuideDirectoryState extends State<_GuideDirectory> {
  /// `null` : tous les guides.
  String? _filter;

  static const _filters = [
    'amour',
    'ex',
    'travail',
    'argent',
    'decision',
    'tarot',
  ];

  @override
  Widget build(BuildContext context) {
    final preferred = widget.preferredAdvisor;
    final guides =
        <AdvisorInfo>[
          // Le guide attitré d'abord, puis l'ordre habituel.
          ?preferred,
          for (final a in kAdvisors)
            if (a.guideKey != preferred?.guideKey) a,
        ].where((a) {
          final f = _filter;
          if (f == null) return true;
          return guideProfileOf(a.guideKey)?.themes.contains(f) ?? false;
        }).toList();

    return ListView(
      key: const Key('consultation-directory'),
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
      children: [
        // Offre de bienvenue (compte gratuit, jamais en détresse).
        if (hasWelcomeTime(ConsultationScope.maybeOf(context))) ...[
          WelcomeTimeBanner(consultation: ConsultationScope.maybeOf(context)),
          const SizedBox(height: 14),
        ],
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            children: [
              _FilterChip(
                key: const Key('consultation-filter-all'),
                label: 'Tous',
                selected: _filter == null,
                onTap: () => setState(() => _filter = null),
              ),
              for (final f in _filters) ...[
                const SizedBox(width: 7),
                _FilterChip(
                  key: Key('consultation-filter-$f'),
                  label: consultThemeLabel(f),
                  selected: _filter == f,
                  onTap: () =>
                      setState(() => _filter = _filter == f ? null : f),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('consultation-journal-link'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              foregroundColor: AuryelColors.goldLight,
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const JournalScreen()),
            ),
            icon: const IconeGravee(
              IconeAuryel.carnet,
              taille: 16,
              couleur: AuryelColors.goldLight,
            ),
            label: Text(
              'Mon journal des séances ›',
              style: AuryelText.body(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        if (widget.loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AuryelColors.gold,
                ),
              ),
            ),
          )
        else if (widget.consultations.isNotEmpty) ...[
          const HomeSectionTitle(label: 'EN COURS'),
          const SizedBox(height: 8),
          for (final summary in widget.consultations)
            _ConsultationCard(
              summary: summary,
              advisor: advisorByGuideKey(summary.advisorId),
              onTap: () => widget.onOpen(summary),
              unread: widget.unreadAdvisorIds.contains(summary.advisorId),
            ),
          const SizedBox(height: 10),
        ],
        HomeSectionTitle(
          label: _filter == null
              ? coachText('TOUS LES GUIDES')
              : coachText(
                  'GUIDES · ${consultThemeLabel(_filter!).toUpperCase()}',
                ),
        ),
        const SizedBox(height: 4),
        for (final advisor in guides)
          _GuideRow(
            advisor: advisor,
            isPreferred: advisor.guideKey == preferred?.guideKey,
            onConsult:
                advisor.guideKey == preferred?.guideKey &&
                    widget.onStartPreferred != null
                ? widget.onStartPreferred!
                : () => openGuideChat(context, advisor: advisor),
          ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: 'Filtrer : $label',
    excludeSemantics: true,
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            gradient: selected ? AuryelColors.goldMetalGradient : null,
            color: selected ? null : AuryelColors.glassSurface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? AuryelColors.goldLight
                  : AuryelColors.hairlineGold,
            ),
          ),
          child: Text(
            label,
            style: AuryelText.body(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: selected
                  ? AuryelColors.backgroundDeep
                  : AuryelColors.textCream,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Ligne d'un guide : portrait, prénom, point « répond tout de suite »,
/// spécialité et style, bouton « Consulter ». La ligne ouvre la fiche.
class _GuideRow extends StatelessWidget {
  const _GuideRow({
    required this.advisor,
    required this.isPreferred,
    required this.onConsult,
  });

  final AdvisorInfo advisor;
  final bool isPreferred;
  final VoidCallback onConsult;

  @override
  Widget build(BuildContext context) {
    final profile = guideProfileOf(advisor.guideKey);
    final subtitle = [
      shortSpecialty(advisor.specialty),
      ?profile?.style.toLowerCase(),
    ].join(' · ');
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('consultation-guide-${advisor.guideKey}'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => openAdvisorProfile(context, advisor),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AuryelColors.glassBorder)),
          ),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 52,
                    height: 52,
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
                  Positioned(
                    right: 1,
                    bottom: 1,
                    child: Container(
                      width: 12,
                      height: 12,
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
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            advisor.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AuryelText.guideName(fontSize: 21),
                          ),
                        ),
                        if (isPreferred) ...[
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              coachText('TON GUIDE'),
                              maxLines: 1,
                              overflow: TextOverflow.fade,
                              softWrap: false,
                              style: AuryelText.overline(
                                color: AuryelColors.gold,
                              ).copyWith(fontSize: 8.5, letterSpacing: 1.6),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.body(
                        fontSize: 12,
                        color: AuryelColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  key: Key('consultation-consult-${advisor.guideKey}'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: onConsult,
                  child: Ink(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      gradient: isPreferred
                          ? AuryelColors.goldMetalGradient
                          : null,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AuryelColors.gold.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Text(
                      'Consulter',
                      style: AuryelText.body(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isPreferred
                            ? AuryelColors.backgroundDeep
                            : AuryelColors.goldLight,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConsultationCard extends StatelessWidget {
  const _ConsultationCard({
    required this.summary,
    required this.advisor,
    required this.onTap,
    required this.unread,
  });

  final ConsultationSummaryDto summary;
  final AdvisorInfo? advisor;
  final VoidCallback onTap;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final name = advisor?.name ?? coachText('Guide');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        label: 'Reprendre la consultation avec $name',
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
              decoration: BoxDecoration(
                // Carte « verre » à liseré doré.
                color: AuryelColors.glassSurface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AuryelColors.hairlineGold),
                boxShadow: [
                  BoxShadow(
                    color: AuryelColors.haloViolet.withValues(alpha: 0.28),
                    blurRadius: 28,
                    spreadRadius: -6,
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AuryelColors.goldGradient,
                    ),
                    child: ClipOval(
                      child: advisor == null
                          ? const ColoredBox(color: AuryelColors.surface)
                          : Image.asset(
                              advisor!.assetPath,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const ColoredBox(color: AuryelColors.surface),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AuryelText.guideName(fontSize: 24),
                              ),
                            ),
                            if (summary.windowActive) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: AuryelColors.gold.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AuryelColors.goldLight.withValues(
                                      alpha: 0.55,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  'En cours',
                                  style: AuryelText.body(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: AuryelColors.goldLight,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                            ],
                            if (unread) ...[
                              const SizedBox(width: 8),
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: AuryelColors.goldLight,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Nouveau',
                                style: AuryelText.body(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: AuryelColors.goldLight,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          summary.preview ?? 'Reprends la conversation.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AuryelText.body(
                            fontSize: 12.5,
                            height: 1.35,
                            color: AuryelColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const PhosphorIcon(
                    PhosphorIconsRegular.caretRight,
                    size: 16,
                    color: AuryelColors.goldLight,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OutlineButton extends StatelessWidget {
  const _OutlineButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AuryelColors.gold.withValues(alpha: 0.55),
              ),
            ),
            child: Text(
              label,
              style: AuryelText.body(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AuryelColors.goldLight,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
