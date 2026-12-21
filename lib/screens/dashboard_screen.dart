// Reward missions and sharing live in the Stars space, not in this dashboard.
// Legacy private widgets remain below for compatibility with older test hosts.
// ignore_for_file: unused_element, unused_field, unused_element_parameter

import 'journal_screen.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/memory_api.dart';
import '../api/rewards_api.dart';
import '../config/app_mode.dart';
import '../config/roue_config.dart';
import '../config/ads_config.dart';
import '../config/legal_texts.dart';
import '../data/app_review_service.dart';
import '../data/birth_date_parser.dart';
import '../data/daily_like_store.dart';
import '../data/daily_thought.dart';
import '../data/legal_link_launcher.dart';
import '../data/subscription_manager.dart';
import '../notifications/app_settings_opener.dart';
import '../notifications/notification_coordinator.dart';
import '../notifications/notification_service.dart';
import '../data/purchase.dart';
import '../state/auth_controller.dart';
import '../state/auryel_state.dart';
import '../state/consultation_controller.dart';
import '../state/purchase_controller.dart';
import '../state/rewards_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/restauration_info.dart';
import '../widgets/abonnement_apres_suppression.dart';
import '../widgets/proposer_compte.dart';
import '../widgets/advisors_carousel.dart';
import '../state/meta_consent_controller.dart';
import '../widgets/meta_consent_tile.dart';
import '../widgets/partner_code_field.dart';
import 'invite_screen.dart';
import '../widgets/ump_privacy_options_tile.dart';
import '../widgets/daily_message_sheet.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import '../widgets/premium_page_scaffold.dart';
import 'advisor_chooser_screen.dart';
import 'bibliotheque_screen.dart';
import 'wellbeing_program_screen.dart';
import 'wake_settings_screen.dart';
import '../data/gender_prefs.dart';
import '../widgets/gender_choice.dart';
import 'comment_ca_marche_screen.dart';
import 'legal_document_screen.dart';
import 'notification_settings_screen.dart';
import 'readings_screen.dart';
import 'relatives_screen.dart';
import '../widgets/widget_install_prompt.dart';
import 'onboarding/email_auth_screen.dart';
import 'premium_screen.dart';
import 'rewards_wallet_screen.dart';
import 'support_screen.dart';
import 'web_push_screen.dart';

/// B10 — « Mon espace » : ouvert depuis l'icône profil de l'accueil (jamais un
/// 5e onglet). Écran scrollable, DA Auryel (fond sombre, or, cartes fines).
///
/// Rien d'inventé : toutes les valeurs viennent de sources réelles déjà
/// présentes (AuryelState, AuthController, ConsultationController, Purchase
/// Controller, DailyLikeStore, DailyShareTracker). La récompense 30 j et la
/// suppression de compte n'ont PAS d'endpoint backend -> affichées « en
/// préparation », aucune action réelle.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    this.thoughtRepository,
    this.showBackButton = true,
    this.subscriptionManager,
    this.reviewService,
  });

  /// Injecté par les tests ; en production la source est le pack local
  /// `assets/pensees/`.
  final DailyThoughtRepository? thoughtRepository;

  /// Test uniquement : sinon [defaultSubscriptionManager].
  final SubscriptionManager? subscriptionManager;

  /// `false` quand l'écran est monté DANS la bottom navigation (onglet « Mon
  /// compte ») : pas de flèche retour inutile. `true` (défaut) quand il est
  /// poussé comme écran secondaire (icône profil de l'Accueil).
  final bool showBackButton;

  /// Test uniquement : sinon [InAppReviewService] (boîte de notation native).
  final AppReviewService? reviewService;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final DailyThoughtRepository _thoughts =
      widget.thoughtRepository ?? DailyThoughtRepository();
  int _likedMessages = 0;
  int _likedTarot = 0;

  /// Enregistrement de la date de naissance en cours (lu par la sous-page
  /// « Informations personnelles » pour afficher l'indicateur).
  final ValueNotifier<bool> _savingBirthDateNotifier = ValueNotifier(false);
  bool get _savingBirthDate => _savingBirthDateNotifier.value;

  late final AppReviewService _review =
      widget.reviewService ?? InAppReviewService();
  bool _rating = false;

  /// Éligibilité Memory (`GET /api/app/memory/progress`) — lecture seule,
  /// source de vérité serveur. `null` tant qu'indisponible (endpoint absent,
  /// réseau, pas de session) : le bloc Memory n'affiche alors que la règle.
  MemoryProgress? _memoryProgress;

  /// Code partenaire (`GET /api/referral/status`) : la ligne n'apparaît que
  /// si le serveur dit `eligible` (aucun code, aucun achat).
  ReferralStatus? _referral;

  @override
  void initState() {
    super.initState();
    _loadCounters();
  }

  bool _memoryProgressRequested = false;

  @override
  void dispose() {
    _savingBirthDateNotifier.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Une seule tentative de lecture serveur par montage (besoin du scope Auth).
    if (_memoryProgressRequested) return;
    _memoryProgressRequested = true;
    _loadMemoryProgress();
    _loadReferral();
  }

  Future<void> _loadReferral() async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null) return;
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty || !mounted) return;
      final status = await api.getReferralStatus(token);
      if (!mounted) return;
      setState(() => _referral = status);
    } catch (_) {
      /* ligne masquée */
    }
  }

  Future<ReferralResult> _applyPartnerCode(String code) async {
    final auth = AuthScope.of(context);
    final api = auth.rewardsApi;
    final token = await auth.currentToken();
    if (api == null || token == null || token.isEmpty) {
      throw StateError('session absente');
    }
    return api.applyReferralCode(token, code);
  }

  void _openPartnerCode() => _push(
    _SubPage(
      eyebrow: _L.groupContent,
      title: _L.partnerCodeTitle,
      children: [
        Text(
          _L.partnerCodeHelp,
          style: AuryelText.body(
            fontSize: 13.5,
            height: 1.5,
            color: AuryelColors.textMuted,
          ),
        ),
        const SizedBox(height: 18),
        Builder(
          builder: (pageContext) => PartnerCodeField(
            onApply: _applyPartnerCode,
            onActivated: (result) {
              Navigator.of(pageContext).pop();
              if (!mounted) return;
              setState(
                () => _referral = ReferralStatus(
                  eligible: false,
                  code: result.code,
                ),
              );
              ConsultationScope.maybeOf(context)?.refresh();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(partnerCodeSuccessMessage(result.code))),
              );
            },
          ),
        ),
      ],
    ),
  );

  /// Lecture SEULE de l'éligibilité Memory. Aucun effet de bord : ne joue
  /// aucune partie, ne crédite rien. Indisponible -> `_memoryProgress` reste
  /// `null` et le bloc affiche seulement la règle.
  Future<void> _loadMemoryProgress() async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.memoryApi;
    if (auth == null || api == null) return;
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty || !mounted) return;
      final progress = await api.getProgress(token);
      if (!mounted) return;
      setState(() => _memoryProgress = progress);
    } catch (_) {
      /* bloc Memory affiché sans état d'éligibilité */
    }
  }

  Future<void> _loadCounters() async {
    try {
      final lm = await DailyLikeStore().likedDaysCount();
      final lt = await DailyLikeStore(bucket: 'tarot').likedDaysCount();
      if (mounted) {
        setState(() {
          _likedMessages = lm;
          _likedTarot = lt;
        });
      }
    } catch (_) {
      /* compteurs à 0 par défaut */
    }
  }

  void _openSupport() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const SupportScreen()));
  }

  /// « Noter l'appli » — VOLONTAIRE (tap explicite). Ouvre la boîte de
  /// notation native ; jamais de pop-up automatique, aucun review gating,
  /// aucune récompense, aucun wording « 5 étoiles ». `requestReview()` ne
  /// garantit pas l'apparition de la boîte : ce n'est pas une erreur.
  Future<void> _rateApp() async {
    if (_rating) return;
    setState(() => _rating = true);
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await _review.rate();
    if (!mounted) return;
    setState(() => _rating = false);
    if (outcome == AppReviewOutcome.unavailable) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('La notation n’est pas disponible pour le moment.'),
        ),
      );
    }
  }

  Future<void> _logout() async {
    final auth = AuthScope.maybeOf(context);
    await auth?.logout();
    if (!mounted) return;
    // AUDIT ABONNEMENT — vide le statut Premium/quota connu AVANT de router
    // vers la connexion : le prochain compte à se connecter sur cet appareil
    // ne doit jamais voir, même un instant, le Premium de l'ancien compte.
    ConsultationScope.maybeReadOf(context)?.reset();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
      (route) => false,
    );
  }

  bool _deleting = false;

  /// B10 — suppression RÉELLE du compte, en 2 confirmations (dialogue clair +
  /// saisie de « SUPPRIMER » pour écarter le tap accidentel).
  ///
  /// Rien n'est purgé localement AVANT un succès serveur (cf.
  /// [AuthController.deleteAccount]). Sur échec réseau/5xx : session conservée,
  /// message d'erreur, réessai possible. Sur succès : retour au parcours non
  /// authentifié, aucun ancien utilisateur conservé dans l'état Flutter.
  Future<void> _confirmDelete() async {
    if (_deleting) return;
    final auth = AuthScope.maybeOf(context);
    final state = AuryelStateScope.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final step1 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AuryelColors.surface,
        title: Text(
          'Supprimer mon compte ?',
          style: AuryelText.display(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cette action supprimera ton compte Auryel et les données '
                'associées selon notre politique de confidentialité. Cette '
                'action est irréversible.',
                style: AuryelText.body(
                  fontSize: 13.5,
                  color: AuryelColors.textMuted,
                ),
              ),
              // J6 : l'abonnement du magasin continue après la suppression.
              const AbonnementApresSuppression(),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Annuler',
              style: AuryelText.body(color: AuryelColors.textMuted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Supprimer mon compte',
              style: AuryelText.body(
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
        ],
      ),
    );
    if (step1 != true || !mounted) return;

    final step2 = await showDialog<bool>(
      context: context,
      builder: (ctx) => _DeleteConfirmDialog(),
    );
    if (step2 != true || !mounted) return;

    if (auth == null || !auth.accountDeletionAvailable) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'La suppression de compte n’est pas encore disponible. '
            'Aucune donnée n’a été touchée.',
          ),
        ),
      );
      return;
    }

    setState(() => _deleting = true);
    final outcome = await auth.deleteAccount();
    if (!mounted) return;
    setState(() => _deleting = false);

    switch (outcome) {
      case AccountDeletionOutcome.ok:
        // Succès serveur confirmé : on efface aussi l'identité EN MÉMOIRE +
        // son snapshot persisté (prénom / date de naissance / conseiller /
        // portrait) avant de repartir sur le flux non authentifié.
        await state.clearForAccountDeletion();
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
          (route) => false,
        );
      case AccountDeletionOutcome.unauthorized:
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
          (route) => false,
        );
      case AccountDeletionOutcome.unavailable:
      case AccountDeletionOutcome.retryable:
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Impossible de supprimer ton compte pour le moment. '
              'Ta session est conservée, réessaie plus tard.',
            ),
          ),
        );
    }
  }

  /// Ouvre l'aperçu de LA publication du jour (visuel WEBP final déjà généré) +
  /// partage natif. Au retour on rafraîchit les compteurs (le partage a pu
  /// incrémenter les jours). Aucun générateur, aucune variante.
  Future<void> _openPublication() async {
    final thought = await _thoughts.today();
    if (!mounted) return;
    await showDailyThoughtSheet(context, thought: thought);
    if (mounted) await _loadCounters();
  }

  /// §4 — édition du prénom via `PATCH /api/app/profile` (API réelle). L'état
  /// local n'est mis à jour qu'APRÈS un succès backend — aucune divergence.
  Future<void> _editName() async {
    final state = AuryelStateScope.of(context);
    final auth = AuthScope.maybeOf(context);
    final saved = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditNameSheet(
        initialValue: state.firstName ?? '',
        submit: (value) async {
          if (auth == null) return ProfileSyncOutcome.retryable;
          return auth.syncProfileFields(prenom: value);
        },
      ),
    );
    if (saved == null || !mounted) return;
    await state.applyIdentityEdit(firstName: saved);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Prénom mis à jour.')));
  }

  /// §5 — édition de la date de naissance : on réutilise le `showDatePicker`
  /// thémé déjà employé à l'onboarding, puis `PATCH /api/app/profile`
  /// (`date_naissance` en ISO `YYYY-MM-DD`, format backend inchangé).
  Future<void> _editBirthDate() async {
    if (_savingBirthDate) return;
    final state = AuryelStateScope.of(context);
    final auth = AuthScope.maybeOf(context);
    final now = DateTime.now();
    final current = state.birthDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime(now.year - 25),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      helpText: 'DATE DE NAISSANCE',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AuryelColors.gold,
            onPrimary: AuryelColors.backgroundDeep,
            surface: AuryelColors.surface,
            onSurface: AuryelColors.textCream,
          ),
          dialogTheme: const DialogThemeData(
            backgroundColor: AuryelColors.surface,
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    // Règle 18+ (J2) : une édition ne peut pas rendre le compte < 18 ans.
    // Aucun PATCH n'est envoyé, l'état local n'est pas touché.
    if (!meetsMinimumAge(picked)) {
      messenger.showSnackBar(const SnackBar(content: Text(kMinimumAgeMessage)));
      return;
    }
    _savingBirthDateNotifier.value = true;
    final outcome = auth == null
        ? ProfileSyncOutcome.retryable
        : await auth.syncProfileFields(dateNaissance: _isoDate(picked));
    if (!mounted) return;
    _savingBirthDateNotifier.value = false;
    if (outcome == ProfileSyncOutcome.ok) {
      await state.applyIdentityEdit(birthDate: picked);
      messenger.showSnackBar(
        const SnackBar(content: Text('Date de naissance mise à jour.')),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            outcome == ProfileSyncOutcome.unauthorized
                ? 'Session expirée. Reconnecte-toi pour modifier tes informations.'
                : 'Impossible d’enregistrer pour le moment. Réessaie.',
          ),
        ),
      );
    }
  }

  static String _isoDate(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  // -------------------------------------------------------------------------
  // Sous-pages (contenu dense déplacé hors de la page principale)
  // -------------------------------------------------------------------------

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  void _openPersonalInfo() => _push(
    _PersonalInfoPage(
      onEditName: _editName,
      onEditBirthDate: _editBirthDate,
      savingBirthDate: _savingBirthDateNotifier,
    ),
  );

  void _openSubscription() => _push(
    _SubscriptionPage(
      consultation: ConsultationScope.maybeReadOf(context),
      purchase: PurchaseScope.maybeOf(context),
      subscriptionManager:
          widget.subscriptionManager ?? defaultSubscriptionManager,
    ),
  );

  void _openPremium() => _push(const PremiumScreen());

  void _openDaily() => _push(const _DailyPage());

  void _openLegal() => _push(const _LegalPage());

  @override
  Widget build(BuildContext context) {
    final state = AuryelStateScope.of(context);
    final auth = AuthScope.maybeOf(context);
    final consultation = ConsultationScope.maybeReadOf(context);
    final rewards = RewardsScope.maybeReadOf(context);
    final metaConsent = AnalyticsScope.consentOf(context);

    final firstName = (state.firstName ?? '').trim();
    final email = auth?.account?.email ?? '';
    final advisor = advisorByNameOrNull(state.selectedAdvisor);

    // Reconstruction CIBLÉE des seules parties qui dépendent du statut
    // Premium/temps quand `ConsultationController.notifyListeners()` se
    // déclenche (`consultation` est lu via `maybeReadOf`, sans dépendance) :
    // sans ce `ListenableBuilder`, la carte restait figée sur le premier
    // statut lu, même après un resync réussi.
    Widget onConsultation(Widget Function() build) => consultation == null
        ? build()
        : ListenableBuilder(
            listenable: consultation,
            builder: (context, _) => build(),
          );

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: AuryelColors.backgroundGradient,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(child: NightSkyBackground()),
            SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(
                      firstName: firstName,
                      email: email,
                      showBackButton: widget.showBackButton,
                    ),
                    const SizedBox(height: 18),
                    // iPhone sans compte (20/11/2026) : proposé, jamais
                    // imposé.
                    if (auth?.isGuest ?? false) ...[
                      const ProposerCompteCarte(),
                      const SizedBox(height: 18),
                    ],
                    // Toujours en PREMIER quand les notifications sont
                    // coupées (demande de Nathanyel, 22/10) ; invisible sinon.
                    _NotificationNudge(guideName: advisor?.name),
                    onConsultation(
                      () => _SummaryCard(
                        advisor: advisor,
                        consultation: consultation,
                        onChangeGuide: () =>
                            _push(const AdvisorChooserScreen()),
                        onOpenTime: _openSubscription,
                        onPremium: _openPremium,
                      ),
                    ),
                    const SizedBox(height: 26),
                    _Group(
                      title: _L.groupContent,
                      rows: [
                        // 11/11/2026 : les « questions offertes » (roue)
                        // sont coupées ; les 3 réponses offertes se voient
                        // dans « Disponible » plus haut.
                        if (roueEtApercuActifs)
                          _row(
                            key: const Key('profil-row-free-consultation'),
                            label: _L.freeConsultation,
                            icon: PhosphorIconsRegular.gift,
                            trailingBuilder: rewards == null
                                ? null
                                : () => ListenableBuilder(
                                    listenable: rewards,
                                    builder: (context, _) => _RowValue(
                                      rewards.questionsAvailable > 0
                                          ? '${rewards.questionsAvailable}'
                                          : '',
                                    ),
                                  ),
                            onTap: () => _push(const RewardsWalletScreen()),
                          ),
                        _row(
                          key: const Key('profil-row-relatives'),
                          label: _L.relatives,
                          icon: PhosphorIconsRegular.usersThree,
                          onTap: () => _push(const RelativesScreen()),
                        ),
                        // Parrainage entre amies (11/11/2026, étape 8).
                        _row(
                          key: const Key('profil-row-invite'),
                          label: _L.invite,
                          icon: PhosphorIconsRegular.gift,
                          onTap: () => _push(const InviteScreen()),
                        ),
                        _row(
                          key: const Key('profil-row-journal'),
                          label: _L.journal,
                          icon: PhosphorIconsRegular.notebook,
                          onTap: () => _push(const JournalScreen()),
                        ),
                        // Pas de lectures « ton année » sur iPhone.
                        if (!modeReflexion)
                          _row(
                            key: const Key('profil-row-readings'),
                            label: _L.readings,
                            icon: PhosphorIconsRegular.scroll,
                            onTap: () => _push(const MyReadingsScreen()),
                          ),
                        _row(
                          key: const Key('profil-row-daily'),
                          label: _L.daily,
                          icon: PhosphorIconsRegular.sunHorizon,
                          onTap: _openDaily,
                        ),
                        if (_referral?.eligible ?? false)
                          _row(
                            key: const Key('profil-row-partner-code'),
                            label: _L.partnerCode,
                            icon: PhosphorIconsRegular.ticket,
                            onTap: _openPartnerCode,
                          ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    _Group(
                      title: _L.groupAccount,
                      rows: [
                        _row(
                          key: const Key('profil-row-personal-info'),
                          label: _L.personalInfo,
                          icon: PhosphorIconsRegular.userCircle,
                          onTap: _openPersonalInfo,
                        ),
                        _row(
                          key: const Key('profil-row-subscription'),
                          label: _L.subscription,
                          icon: PhosphorIconsRegular.crown,
                          trailingBuilder: () => onConsultation(
                            () => _RowValue(
                              (consultation?.quota?.isPremium ?? false)
                                  ? 'Premium'
                                  : 'Gratuit',
                              gold: consultation?.quota?.isPremium ?? false,
                            ),
                          ),
                          onTap: _openSubscription,
                        ),
                        _row(
                          key: const Key('profil-row-notifications'),
                          label: _L.notifications,
                          icon: PhosphorIconsRegular.bell,
                          onTap: () =>
                              _push(const NotificationSettingsScreen()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    _Group(
                      title: _L.groupPrivacy,
                      rows: [
                        // Pas de mesure publicitaire Meta sur iPhone.
                        if (metaConsent != null && !iosApp)
                          const MetaConsentTile(embedded: true),
                        if (adsEnabled)
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16),
                            child: UmpPrivacyOptionsTile(),
                          ),
                        _row(
                          key: const Key('profil-row-legal'),
                          label: _L.legal,
                          icon: PhosphorIconsRegular.fileText,
                          onTap: _openLegal,
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    _Group(
                      title: _L.groupHelp,
                      rows: [
                        _row(
                          key: const Key('profil-row-comment-ca-marche'),
                          label: kCommentCaMarcheTitre,
                          icon: PhosphorIconsRegular.info,
                          onTap: () => _push(const CommentCaMarcheScreen()),
                        ),
                        _row(
                          key: const Key('profil-row-support'),
                          label: 'Signaler un problème',
                          icon: PhosphorIconsRegular.chatCircleText,
                          onTap: _openSupport,
                        ),
                        _row(
                          key: const Key('profil-row-rate'),
                          label: 'Noter l’appli',
                          icon: PhosphorIconsRegular.star,
                          onTap: _rating ? () {} : _rateApp,
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    // Compte invisible : rien à déconnecter (la carte du
                    // haut propose « J'ai déjà un compte »).
                    if (!(auth?.isGuest ?? false))
                      _Group(
                        rows: [
                          _row(
                            key: const Key('profil-row-logout'),
                            label: 'Se déconnecter',
                            icon: PhosphorIconsRegular.signOut,
                            onTap: _logout,
                            chevron: false,
                          ),
                        ],
                      ),
                    const SizedBox(height: 14),
                    _DeleteAccountLink(
                      onDelete: _confirmDelete,
                      deleting: _deleting,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row({
    required Key key,
    required String label,
    required PhosphorIconData icon,
    required VoidCallback onTap,
    Widget Function()? trailingBuilder,
    bool chevron = true,
  }) => _ListRow(
    key: key,
    label: label,
    icon: icon,
    onTap: onTap,
    trailing: trailingBuilder?.call(),
    chevron: chevron,
  );
}

// ---------------------------------------------------------------------------
// Libellés du Profil — réunis ici pour pouvoir être enveloppés plus tard
// (ex. `coachText(...)` du mode Bien-être sur une autre branche).
// ---------------------------------------------------------------------------

abstract final class _L {
  static String get myGuide => coachText('Mon guide');
  static const changeGuide = 'Changer';
  static const time = 'Disponible';
  static const addTime = 'Ajouter des réponses';
  static const goPremium = 'Premium';
  static const groupContent = 'Mes contenus';
  static const freeConsultation = 'Ma consultation gratuite';
  static const relatives = 'Mes proches';
  static const invite = 'Inviter une amie';
  static const readings = 'Mes lectures';
  static const journal = 'Mon journal des séances';
  static const daily = 'Mon quotidien';
  static const partnerCode = 'Code partenaire';
  static const partnerCodeTitle = 'Tu as un code partenaire ?';
  static const partnerCodeHelp =
      'Saisis-le avant ton premier achat : 1 consultation (20 réponses) '
      't’est offerte, une seule fois. Un seul code par compte.';
  static const groupAccount = 'Mon compte';
  static const personalInfo = 'Informations personnelles';
  static const subscription = 'Abonnement & achats';
  static const notifications = 'Notifications';
  static const groupPrivacy = 'Confidentialité';
  static const legal = 'Informations légales';
  static const groupHelp = 'Aide';
}

// ---------------------------------------------------------------------------
// En-tête compact : monogramme cerclé d'or, prénom (Cormorant), email
// ---------------------------------------------------------------------------

class _Header extends StatelessWidget {
  const _Header({
    required this.firstName,
    required this.email,
    this.showBackButton = true,
  });

  final String firstName;
  final String email;
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    final initial = firstName.isEmpty
        ? null
        : firstName.characters.first.toUpperCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showBackButton)
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const PhosphorIcon(
                PhosphorIconsRegular.arrowLeft,
                size: 20,
                color: AuryelColors.textMuted,
              ),
            ),
          )
        else
          const SizedBox(height: 14),
        Row(
          children: [
            Container(
              width: 56,
              height: 56,
              padding: const EdgeInsets.all(1.5),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: AuryelColors.goldGradient,
              ),
              child: Container(
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AuryelColors.surface,
                ),
                child: initial == null
                    ? const PhosphorIcon(
                        PhosphorIconsRegular.user,
                        size: 22,
                        color: AuryelColors.goldLight,
                      )
                    : Text(
                        initial,
                        style: AuryelText.displaySerif(
                          fontSize: 28,
                          color: AuryelColors.goldLight,
                          height: 1,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Mon espace',
                    style: AuryelText.overline(color: AuryelColors.gold)
                        .copyWith(fontSize: 10, letterSpacing: 2.2),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    firstName.isEmpty ? 'Bienvenue' : firstName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AuryelText.displaySerif(
                      fontSize: 28,
                      color: AuryelColors.textCream,
                    ),
                  ),
                  if (email.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.body(
                        fontSize: 12.5,
                        color: AuryelColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Notifications coupées : invitation à les activer (masquée sinon)
// ---------------------------------------------------------------------------

class _NotificationNudge extends StatefulWidget {
  const _NotificationNudge({this.guideName});

  final String? guideName;

  @override
  State<_NotificationNudge> createState() => _NotificationNudgeState();
}

class _NotificationNudgeState extends State<_NotificationNudge> {
  NotificationPermissionStatus? _status;
  bool _requested = false;

  AuryelNotificationService? get _service =>
      NotificationScope.maybeOf(context)?.service;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requested) return;
    _requested = true;
    _refresh();
  }

  Future<void> _refresh() async {
    final service = _service;
    if (service == null) return;
    try {
      final status = await service.permissionStatus();
      if (mounted) setState(() => _status = status);
    } catch (_) {
      /* jamais bloquant */
    }
  }

  Future<void> _enable() async {
    final service = _service;
    if (service == null) return;
    try {
      if (_status == NotificationPermissionStatus.denied) {
        await const SystemAppSettingsOpener().open();
      } else {
        await service.requestPermission();
      }
    } catch (_) {
      /* jamais bloquant */
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status != NotificationPermissionStatus.notDetermined &&
        status != NotificationPermissionStatus.denied) {
      return const SizedBox.shrink();
    }
    final name = widget.guideName;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        key: const Key('dashboard-notification-nudge'),
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: BoxDecoration(
          color: AuryelColors.gold.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AuryelColors.hairlineGold),
        ),
        child: Row(
          children: [
            const PhosphorIcon(
              PhosphorIconsRegular.bellRinging,
              size: 17,
              color: AuryelColors.goldLight,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name == null
                    ? 'Active les notifications pour ta pensée du matin.'
                    : 'Active les notifications : $name t’écrira chaque matin.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AuryelText.body(
                  fontSize: 12.5,
                  height: 1.3,
                  color: AuryelColors.textSecondary,
                ),
              ),
            ),
            TextButton(
              onPressed: _enable,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 40),
              ),
              child: Text(
                'Activer',
                style: AuryelText.body(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Carte résumé : mon guide + mon temps (une seule carte compacte)
// ---------------------------------------------------------------------------

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.advisor,
    required this.consultation,
    required this.onChangeGuide,
    required this.onOpenTime,
    required this.onPremium,
  });

  final AdvisorInfo? advisor;
  final ConsultationController? consultation;
  final VoidCallback onChangeGuide;
  final VoidCallback onOpenTime;
  final VoidCallback onPremium;

  @override
  Widget build(BuildContext context) {
    final a = advisor;
    final c = consultation;
    final premium = c?.quota?.isPremium ?? false;
    final periodEnd = c?.quota?.periodEnd;
    // Même source de vérité que l'Accueil (`availableTimeLabel`).
    final timeLabel =
        c?.availableTimeLabel ?? ConsultationController.kAucuneReponse;
    final status = premium
        ? (periodEnd == null
              ? 'Premium actif'
              : 'Premium actif · renouvellement le ${_fmtDate(periodEnd)}')
        : 'Formule gratuite';

    return Container(
      key: const Key('profil-summary-card'),
      decoration: BoxDecoration(
        color: AuryelColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (a != null) ...[
              InkWell(
                key: const Key('profil-guide-row'),
                onTap: onChangeGuide,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        padding: const EdgeInsets.all(1.5),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AuryelColors.goldGradient,
                        ),
                        child: ClipOval(
                          child: Image.asset(a.assetPath, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _L.myGuide.toUpperCase(),
                              style: AuryelText.overline(
                                color: AuryelColors.textMuted,
                              ).copyWith(fontSize: 9.5, letterSpacing: 1.6),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              a.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AuryelText.displaySerif(
                                fontSize: 22,
                                color: AuryelColors.textCream,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              a.specialty,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AuryelText.body(
                                fontSize: 11.5,
                                color: AuryelColors.gold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _L.changeGuide,
                        style: AuryelText.body(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AuryelColors.goldLight,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const PhosphorIcon(
                        PhosphorIconsRegular.caretRight,
                        size: 13,
                        color: AuryelColors.goldLight,
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                endIndent: 16,
                color: AuryelColors.glassBorder,
              ),
            ],
            InkWell(
              key: const Key('profil-time-row'),
              onTap: onOpenTime,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _L.time.toUpperCase(),
                      style: AuryelText.overline(color: AuryelColors.textMuted)
                          .copyWith(fontSize: 9.5, letterSpacing: 1.6),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              timeLabel,
                              maxLines: 1,
                              style: AuryelText.displaySerif(
                                fontSize: 28,
                                color: AuryelColors.goldLight,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _GoldPill(
                          key: const Key('profil-premium-cta'),
                          label: premium ? _L.addTime : _L.goPremium,
                          icon: premium
                              ? PhosphorIconsRegular.plus
                              : PhosphorIconsRegular.crown,
                          onTap: onPremium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      status,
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
            ),
          ],
        ),
      ),
    );
  }
}

/// Petit bouton or (pilule) — action secondaire compacte.
class _GoldPill extends StatelessWidget {
  const _GoldPill({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final PhosphorIconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: AuryelColors.goldGradient,
          borderRadius: BorderRadius.circular(999),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PhosphorIcon(
                  icon,
                  size: 14,
                  color: AuryelColors.backgroundDeep,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: AuryelText.body(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AuryelColors.backgroundDeep,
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

// ---------------------------------------------------------------------------
// Listes groupées (façon Réglages) : titre court + lignes séparées
// ---------------------------------------------------------------------------

class _Group extends StatelessWidget {
  const _Group({this.title, required this.rows});

  final String? title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        children.add(
          const Divider(
            height: 1,
            thickness: 1,
            indent: 50,
            color: AuryelColors.glassBorder,
          ),
        );
      }
      children.add(rows[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 8),
            child: Text(
              title!.toUpperCase(),
              style: AuryelText.overline(color: AuryelColors.textMuted)
                  .copyWith(fontSize: 10.5, letterSpacing: 1.6),
            ),
          ),
        Container(
          decoration: BoxDecoration(
            color: AuryelColors.surface.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AuryelColors.glassBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

/// Ligne simple : icône or + libellé + (valeur) + chevron.
class _ListRow extends StatelessWidget {
  const _ListRow({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.trailing,
    this.chevron = true,
  });

  final String label;
  final PhosphorIconData icon;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
          child: Row(
            children: [
              PhosphorIcon(icon, size: 19, color: AuryelColors.goldLight),
              const SizedBox(width: 15),
              Expanded(
                child: Text(
                  label,
                  style: AuryelText.body(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AuryelColors.textCream,
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: trailing!,
                ),
              ],
              if (chevron) ...[
                const SizedBox(width: 6),
                const PhosphorIcon(
                  PhosphorIconsRegular.caretRight,
                  size: 13,
                  color: AuryelColors.textMuted,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RowValue extends StatelessWidget {
  const _RowValue(this.text, {this.gold = false});

  final String text;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.right,
      style: AuryelText.body(
        fontSize: 13,
        fontWeight: gold ? FontWeight.w600 : FontWeight.w400,
        color: gold ? AuryelColors.goldLight : AuryelColors.textMuted,
      ),
    );
  }
}

/// « Supprimer mon compte » : discret, en bas de page.
class _DeleteAccountLink extends StatelessWidget {
  const _DeleteAccountLink({required this.onDelete, required this.deleting});

  final VoidCallback onDelete;
  final bool deleting;

  @override
  Widget build(BuildContext context) {
    if (deleting) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation(AuryelColors.goldLight),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'Suppression en cours…',
            style: AuryelText.body(
              fontSize: 12.5,
              color: AuryelColors.textMuted,
            ),
          ),
        ],
      );
    }
    return Center(
      child: InkWell(
        key: const Key('profil-delete-account'),
        onTap: onDelete,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(
            'Supprimer mon compte',
            style: AuryelText.body(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AuryelColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sous-pages
// ---------------------------------------------------------------------------

class _SubPage extends StatelessWidget {
  const _SubPage({
    required this.eyebrow,
    required this.title,
    required this.children,
  });

  final String eyebrow;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return PremiumPageScaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PremiumPageHeading(eyebrow: eyebrow, title: title),
            const SizedBox(height: 22),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// « Informations personnelles » : prénom, email, date de naissance, genre.
class _PersonalInfoPage extends StatelessWidget {
  const _PersonalInfoPage({
    required this.onEditName,
    required this.onEditBirthDate,
    required this.savingBirthDate,
  });

  final VoidCallback onEditName;
  final VoidCallback onEditBirthDate;
  final ValueListenable<bool> savingBirthDate;

  @override
  Widget build(BuildContext context) {
    final state = AuryelStateScope.of(context);
    final auth = AuthScope.maybeOf(context);
    final firstName = (state.firstName ?? '').trim();
    final email = auth?.account?.email ?? '';
    return _SubPage(
      eyebrow: _L.groupAccount,
      title: _L.personalInfo,
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: savingBirthDate,
          builder: (context, saving, _) => _AccountSection(
            firstName: firstName,
            email: email,
            birthDate: state.birthDate,
            onEditName: onEditName,
            onEditBirthDate: saving ? null : onEditBirthDate,
          ),
        ),
      ],
    );
  }
}

/// « Abonnement & achats » : détail du temps, abonnement, restauration.
class _SubscriptionPage extends StatelessWidget {
  const _SubscriptionPage({
    required this.consultation,
    required this.purchase,
    required this.subscriptionManager,
  });

  final ConsultationController? consultation;
  final PurchaseController? purchase;
  final SubscriptionManager subscriptionManager;

  @override
  Widget build(BuildContext context) {
    final c = consultation;
    Widget content() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TimeSection(consultation: c),
        const SizedBox(height: 16),
        _SubscriptionSection(
          consultation: c,
          purchase: purchase,
          subscriptionManager: subscriptionManager,
        ),
      ],
    );
    return _SubPage(
      eyebrow: _L.groupAccount,
      title: _L.subscription,
      children: [
        // Se met à jour seul quand le statut Premium/temps change.
        c == null
            ? content()
            : ListenableBuilder(
                listenable: c,
                builder: (context, _) => content(),
              ),
      ],
    );
  }
}

/// « Mon quotidien » : Réveil, widget, messages (web), programme Bien-être.
class _DailyPage extends StatelessWidget {
  const _DailyPage();

  @override
  Widget build(BuildContext context) {
    void push(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return _SubPage(
      eyebrow: _L.groupContent,
      title: _L.daily,
      children: [
        _Group(
          rows: [
            // Le Réveil n'est plus un onglet (14/10/2026).
            // Web : pas de Réveil ni de widget.
            if (!kIsWeb)
              _ListRow(
                label: 'Réveil Auryel',
                icon: PhosphorIconsRegular.alarm,
                onTap: () => push(const Scaffold(body: WakeSettingsScreen())),
              ),
            if (mobile)
              _ListRow(
                label: 'Ajouter le widget à mon écran d’accueil',
                icon: PhosphorIconsRegular.squaresFour,
                onTap: () => WidgetInstallPrompt.show(
                  context,
                  guideName: AuryelStateScope.of(context).selectedAdvisor,
                ),
              ),
            if (kIsWeb)
              _ListRow(
                label: 'Reçois tes messages',
                icon: PhosphorIconsRegular.bellRinging,
                onTap: () => openWebPushScreen(context),
              ),
            _ListRow(
              label: 'Ouvrir mon programme Bien-être',
              icon: PhosphorIconsRegular.mountains,
              onTap: () => push(const WellbeingProgramScreen()),
            ),
          ],
        ),
      ],
    );
  }
}

/// « Informations légales » : documents, éditeur, 18+, transparence IA.
class _LegalPage extends StatelessWidget {
  const _LegalPage();

  @override
  Widget build(BuildContext context) {
    return const _SubPage(
      eyebrow: _L.groupPrivacy,
      title: _L.legal,
      children: [_PrivacySection()],
    );
  }
}

// ---------------------------------------------------------------------------
// Carte de section réutilisable
// ---------------------------------------------------------------------------

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.icon});

  /// `null` : carte sans titre (sous-page qui porte déjà son propre titre).
  final String? title;
  final Widget child;
  final PhosphorIconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: AuryelColors.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.warmBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Row(
              children: [
                if (icon != null) ...[
                  PhosphorIcon(icon!, size: 15, color: AuryelColors.gold),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    title!.toUpperCase(),
                    softWrap: true,
                    style: AuryelText.body(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AuryelColors.textMuted,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Mon temps de consultation
// ---------------------------------------------------------------------------

class _TimeSection extends StatelessWidget {
  const _TimeSection({required this.consultation});

  final ConsultationController? consultation;

  @override
  Widget build(BuildContext context) {
    final c = consultation;
    // Même source de vérité que l'Accueil (`availableTimeLabel`) — plus de
    // « 0 min » incohérent. GROS CHANTIER ÉCONOMIQUE (Prompt 1/5) : vocabulaire
    // Bienvenue / Premium / Bonus / Acheté, jamais de durée figée en dur.
    final label =
        c?.availableTimeLabel ?? ConsultationController.kAucuneReponse;
    final t = c?.time;
    return _Section(
      title: 'Mes réponses',
      icon: PhosphorIconsRegular.chatCircleText,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Disponible',
            style: AuryelText.body(
              fontSize: 11,
              color: AuryelColors.textMuted,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: AuryelText.display(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
            ),
          ),
          if (t != null) ...[
            const SizedBox(height: 12),
            // 19/11/2026 : en réponses (ancien temps converti, 1 ~ 4 min).
            for (final (libelle, n) in [
              (
                'Offertes',
                t.repliesFree +
                    ConsultationController.reponsesPour(
                      t.firstFreeRemainingSeconds,
                    ),
              ),
              (
                'Premium',
                t.repliesPremium +
                    ConsultationController.reponsesPour(
                      t.premiumRemainingSeconds,
                    ),
              ),
              (
                'Bonus',
                ConsultationController.reponsesPour(t.earnedRemainingSeconds),
              ),
              (
                'Achetées',
                t.repliesPurchased +
                    ConsultationController.reponsesPour(
                      t.purchasedRemainingSeconds,
                    ),
              ),
            ])
              if (n > 0)
                _TimeRow(libelle, ConsultationController.formatReplies(n)),
          ],
        ],
      ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AuryelText.body(
                fontSize: 12.5,
                color: AuryelColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: AuryelText.body(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AuryelColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Mon abonnement
// ---------------------------------------------------------------------------

class _SubscriptionSection extends StatelessWidget {
  const _SubscriptionSection({
    required this.consultation,
    required this.purchase,
    required this.subscriptionManager,
  });

  final ConsultationController? consultation;
  final PurchaseController? purchase;
  final SubscriptionManager subscriptionManager;

  Future<void> _manage(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await subscriptionManager.openManagement();
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(content: Text(manageSubscriptionFallbackMessage)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final premium = consultation?.quota?.isPremium ?? false;
    final periodEnd = consultation?.quota?.periodEnd;
    // Web : rien à restaurer (achats Stripe connus du serveur).
    final canRestore = !kIsWeb && (purchase?.canRestore ?? false);
    // Audit C21 : prix MENSUEL réel (jamais le prix du premier mois, que
    // Google Play peut annoncer comme prix du produit).
    final priceLabel = prixMensuelLabel(
      purchase?.offreMensuelle,
      purchase?.premiumProduct,
    );

    return _Section(
      title: 'Mon abonnement',
      icon: PhosphorIconsRegular.crown,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Auryel Premium',
            style: AuryelText.display(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          if (premium) ...[
            Text(
              'Actif',
              style: AuryelText.body(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              adsEnabled
                  ? '100 réponses par mois · $priceLabel · Sans publicité'
                  : '100 réponses par mois · $priceLabel',
              style: AuryelText.body(
                fontSize: 12.5,
                color: AuryelColors.textSecondary,
              ),
            ),
            if (periodEnd != null) ...[
              const SizedBox(height: 2),
              Text(
                'Renouvellement le ${_fmtDate(periodEnd)}',
                style: AuryelText.body(
                  fontSize: 12,
                  color: AuryelColors.textMuted,
                ),
              ),
            ],
            const SizedBox(height: 12),
            _LinkRow(
              label: 'Gérer mon abonnement',
              icon: PhosphorIconsRegular.gear,
              onTap: () => _manage(context),
            ),
            const SizedBox(height: 4),
            Text(
              kIsWeb
                  ? 'Renouvellement automatique. Résiliation avec « Gérer mon '
                        'abonnement ». Paiement sécurisé par Stripe.'
                  : 'Renouvellement automatique. Résiliation depuis '
                        '$storeSubscriptionsPath.',
              style: AuryelText.body(
                fontSize: 10.5,
                color: AuryelColors.textMuted,
              ),
            ),
          ] else ...[
            Text(
              '100 réponses par mois',
              style: AuryelText.body(
                fontSize: 12.5,
                color: AuryelColors.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              priceLabel,
              style: AuryelText.body(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
              ),
            ),
            const SizedBox(height: 12),
            _LinkRow(
              label: 'S’abonner',
              icon: PhosphorIconsRegular.arrowRight,
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const PremiumScreen())),
            ),
          ],
          if (canRestore) ...[
            const SizedBox(height: 6),
            _LinkRow(
              label: 'Restaurer mes achats',
              icon: PhosphorIconsRegular.arrowClockwise,
              onTap: () => purchase?.restorePurchases(),
            ),
            RestaurationInfo(controller: purchase),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Mon parcours historique — conservé pour compatibilité des anciens hôtes de
// test, mais il n’est plus monté dans Mon espace.
// ---------------------------------------------------------------------------

class _JourneySection extends StatelessWidget {
  const _JourneySection({
    required this.likedMessages,
    required this.likedTarot,
  });

  final int likedMessages;
  final int likedTarot;

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Mon parcours',
      icon: PhosphorIconsRegular.compass,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StatRow(
            '$likedMessages message${likedMessages > 1 ? 's' : ''} aimé'
            '${likedMessages > 1 ? 's' : ''}',
            PhosphorIconsRegular.heart,
          ),
          _StatRow(
            '$likedTarot tirage${likedTarot > 1 ? 's' : ''} aimé'
            '${likedTarot > 1 ? 's' : ''}',
            PhosphorIconsRegular.cardsThree,
          ),
          const SizedBox(height: 8),
          _LinkRow(
            label: 'Voir mes tirages',
            icon: PhosphorIconsRegular.arrowRight,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const BibliothequeScreen(showBackButton: true),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow(this.label, this.icon);

  final String label;
  final PhosphorIconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          PhosphorIcon(icon, size: 14, color: AuryelColors.textMuted),
          const SizedBox(width: 10),
          Text(
            label,
            style: AuryelText.body(
              fontSize: 13,
              color: AuryelColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Mes récompenses
// ---------------------------------------------------------------------------

/// CORRECTIF PRODUIT — l'ancien encart (« 30 jours de partage = 1 h de
/// consultation offerte » + barre de progression) est retiré : cette
/// promesse coexistait avec les Étoiles et brouillait le message produit
/// (le mécanisme serveur sous-jacent, lui, n'est pas touché — cf.
/// `home_screen.dart` > `_ShareRewardBlock`). Le partage crédite RÉELLEMENT
/// des Étoiles (`share_completed`) : on affiche ce gain réel quand la règle
/// est connue (résolue depuis le MÊME [RewardsScope] que « Voir mes
/// Étoiles » ci-dessous, jamais un montant recalculé ou inventé ici), sinon
/// un CTA neutre sans promesse.
class _RewardsSection extends StatelessWidget {
  const _RewardsSection({required this.onGenerate, this.memoryProgress});

  final VoidCallback onGenerate;

  /// Éligibilité Memory (source serveur). `null` = règle affichée sans état.
  final MemoryProgress? memoryProgress;

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Mes récompenses',
      icon: PhosphorIconsRegular.gift,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // CORRECTIF NAVIGATION — « Mes Étoiles » (solde + « Utiliser mes
          // Étoiles » + consultation express) n'était accessible QUE via la
          // pilule ⭐ de l'Accueil, elle-même invisible tant que
          // [RewardsController.wallet] n'a pas chargé (ex. backend
          // indisponible) — cf. `home_screen.dart` > `_StarsPill`. Entrée
          // TOUJOURS visible depuis le Dashboard, indépendante de l'état du
          // wallet : ne duplique aucun solde, ouvre juste l'écran existant
          // (qui gère lui-même chargement/erreur).
          _LinkRow(
            label: 'Voir ma consultation gratuite',
            icon: PhosphorIconsRegular.star,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RewardsWalletScreen()),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Ta pensée du jour',
            style: AuryelText.display(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Partage la publication du jour avec tes contacts.',
            style: AuryelText.body(
              fontSize: 11.5,
              height: 1.4,
              color: AuryelColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Un geste simple, sans crédit de consultation.',
            style: AuryelText.body(
              fontSize: 11.5,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
            ),
          ),
          const SizedBox(height: 12),
          AuryelGoldButton(
            label: 'Partager ma pensée du jour',
            onTap: onGenerate,
          ),
          const SizedBox(height: 8),
          Text(
            'Le partage reste une fonctionnalité de contenu.',
            style: AuryelText.body(
              fontSize: 10.5,
              height: 1.4,
              color: AuryelColors.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          _MemoryRewardBlock(progress: memoryProgress),
          const SizedBox(height: 14),
          Text(
            'Parrainage',
            style: AuryelText.display(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Invite tes proches à découvrir Auryel.',
            style: AuryelText.body(
              fontSize: 11.5,
              color: AuryelColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          _Pill(text: 'À venir'),
        ],
      ),
    );
  }
}

/// Bloc « Le Jeu Auryel » de la section récompenses. GROS CHANTIER AURYEL
/// (Prompt 3/5) : la récompense mini-jeux est désormais des ÉTOILES, avec un
/// plafond PARTAGÉ par toute la catégorie (Memory / Suite intuitive / Carte
/// cachée) — une seule récompense par jour, tous jeux confondus, plus une
/// fenêtre 7 j indépendante par niveau. Indépendant du partage (30 j = 1 h)
/// et du parcours bien-être (30 journées = 15 min). La source de vérité est
/// le serveur : [progress] est `null` tant qu'il n'a pas répondu.
class _MemoryRewardBlock extends StatelessWidget {
  const _MemoryRewardBlock({this.progress});

  final MemoryProgress? progress;

  static String? _humanizeUntil(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final dt = DateTime.tryParse(iso);
    if (dt == null) return null;
    final diff = dt.difference(DateTime.now());
    if (diff.inSeconds <= 0) return null;
    if (diff.inHours >= 24) return '${(diff.inHours / 24).ceil()} j';
    if (diff.inHours >= 1) return '${diff.inHours} h';
    return 'moins d’une heure';
  }

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final status = p == null
        ? null
        : (p.eligibleToday
              ? 'disponible aujourd’hui'
              : () {
                  final until = _humanizeUntil(p.nextResetAt);
                  return until == null
                      ? 'déjà obtenue'
                      : 'à nouveau dans $until';
                }());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Le Jeu Auryel',
          style: AuryelText.display(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          'Une récompense mini-jeu par jour, tous jeux confondus.',
          style: AuryelText.body(
            fontSize: 11.5,
            height: 1.4,
            fontWeight: FontWeight.w600,
            color: AuryelColors.goldLight,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                'Termine une partie',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AuryelText.body(
                  fontSize: 11.5,
                  color: AuryelColors.textSecondary,
                ),
              ),
            ),
            if (status != null) ...[
              const SizedBox(width: 8),
              Text(
                status,
                textAlign: TextAlign.right,
                style: AuryelText.body(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: status == 'disponible aujourd’hui'
                      ? AuryelColors.goldLight
                      : AuryelColors.textMuted,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Les seuils de temps et le crédit sont gérés par nos serveurs.',
          style: AuryelText.body(
            fontSize: 10.5,
            height: 1.4,
            color: AuryelColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AuryelColors.gold.withValues(alpha: 0.35)),
        ),
        child: Text(
          text,
          style: AuryelText.body(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: AuryelColors.textMuted,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Mon compte
// ---------------------------------------------------------------------------

class _AccountSection extends StatelessWidget {
  const _AccountSection({
    required this.firstName,
    required this.email,
    required this.birthDate,
    required this.onEditName,
    required this.onEditBirthDate,
  });

  final String firstName;
  final String email;
  final DateTime? birthDate;
  final VoidCallback onEditName;

  /// `null` pendant l'enregistrement d'une nouvelle date (double-tap bloqué,
  /// petit indicateur affiché à la place du crayon).
  final VoidCallback? onEditBirthDate;

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Kv(
            'Prénom',
            firstName.isEmpty ? '—' : firstName,
            onEdit: onEditName,
          ),
          _Kv('Email', email.isEmpty ? '—' : email),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'La modification de l’email sera bientôt disponible.',
              style: AuryelText.body(
                fontSize: 10.5,
                color: AuryelColors.textMuted,
              ),
            ),
          ),
          _Kv(
            'Date de naissance',
            birthDate == null ? '—' : _fmtDate(birthDate!),
            onEdit: onEditBirthDate,
            busy: onEditBirthDate == null,
          ),
          const _GenreRow(),
        ],
      ),
    );
  }
}

/// « Tu es » (14/10/2026) : envoyé au serveur pour que le guide accorde ses
/// phrases ; enregistré sur l'appareil seulement après un succès serveur.
class _GenreRow extends StatefulWidget {
  const _GenreRow();

  @override
  State<_GenreRow> createState() => _GenreRowState();
}

class _GenreRowState extends State<_GenreRow> {
  String? _value;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    GenderPrefs.load().then((v) {
      if (mounted) setState(() => _value = v);
    });
  }

  Future<void> _set(String v) async {
    if (_saving || v == _value) return;
    final auth = AuthScope.maybeOf(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    final outcome = auth == null
        ? ProfileSyncOutcome.retryable
        : await auth.syncProfileFields(genre: v);
    if (outcome == ProfileSyncOutcome.ok) await GenderPrefs.save(v);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (outcome == ProfileSyncOutcome.ok) _value = v;
    });
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          outcome == ProfileSyncOutcome.ok
              ? coachText('C’est noté, ton guide s’en souviendra.')
              : 'Connexion impossible, réessaie.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tu es',
            style: AuryelText.body(
              fontSize: 12.5,
              color: AuryelColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          GenderChoice(value: _value, onChanged: _saving ? null : _set),
        ],
      ),
    );
  }
}

class _Kv extends StatelessWidget {
  const _Kv(this.k, this.v, {this.onEdit, this.busy = false});

  final String k;
  final String v;

  /// Quand non nul, un crayon « Modifier » est ajouté en fin de ligne.
  final VoidCallback? onEdit;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            k,
            style: AuryelText.body(
              fontSize: 12.5,
              color: AuryelColors.textMuted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              v,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: AuryelText.body(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: AuryelColors.textSecondary,
              ),
            ),
          ),
          if (busy) ...[
            const SizedBox(width: 8),
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation(AuryelColors.goldLight),
              ),
            ),
            const SizedBox(width: 12),
          ] else if (onEdit != null) ...[
            const SizedBox(width: 4),
            IconButton(
              onPressed: onEdit,
              tooltip: 'Modifier',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              icon: const PhosphorIcon(
                PhosphorIconsRegular.pencilSimple,
                size: 15,
                color: AuryelColors.gold,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Confidentialité et données
// ---------------------------------------------------------------------------

class _PrivacySection extends StatelessWidget {
  const _PrivacySection();

  void _openDoc(BuildContext context, String title, String body) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LegalDocumentScreen(title: title, body: body),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final note = AuryelText.body(
      fontSize: 11.5,
      height: 1.5,
      color: AuryelColors.textMuted,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Group(
          rows: [
            _ListRow(
              label: 'Politique de confidentialité',
              icon: PhosphorIconsRegular.fileText,
              onTap: () => _openDoc(
                context,
                'Politique de confidentialité',
                texteLegal(kPrivacyPolicyInAppText),
              ),
            ),
            _ListRow(
              label: 'Conditions d’utilisation',
              icon: PhosphorIconsRegular.fileText,
              onTap: () => _openDoc(
                context,
                'Conditions d’utilisation',
                texteLegal(kTermsInAppText),
              ),
            ),
            _ListRow(
              label: 'Conditions Premium',
              icon: PhosphorIconsRegular.fileText,
              onTap: () => _openDoc(
                context,
                'Conditions Auryel Premium',
                texteLegal(kPremiumTermsInAppText),
              ),
            ),
            _ListRow(
              label: 'Mentions légales',
              icon: PhosphorIconsRegular.fileText,
              onTap: () =>
                  _openDoc(context, 'Mentions légales', kLegalNoticeInAppText),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Identité de l'éditeur — visible sans quitter l'app.
              Text(kPublisherIdentitySummary, style: note),
              const SizedBox(height: 10),
              Text(
                kMinimumAgeMessage,
                style: note.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: AuryelColors.glassBorder),
              const SizedBox(height: 16),
              Text(
                pourIphone(kAuryelDisclaimerText, kAuryelDisclaimerIphoneText),
                style: note,
              ),
              // 11/11/2026 : plus de note IA ici (décision juridique, les
              // conditions générales suffisent).
            ],
          ),
        ),
      ],
    );
  }
}

/// Ligne juridique : ouvre l'URL si elle existe, sinon état « bientôt » inerte
/// (jamais de lien fictif ouvert).
/// Ligne juridique. URL renseignée -> ouvre la page HTTPS externe (échec ->
/// message sobre). URL `null` -> ligne INERTE « Bientôt disponible » : jamais
/// un lien actif qui ne fait rien, jamais un lien cassé.
class LegalLinkRow extends StatelessWidget {
  const LegalLinkRow({
    super.key,
    required this.label,
    required this.url,
    required this.launcher,
  });

  final String label;
  final String? url;
  final LegalLinkLauncher launcher;

  Future<void> _open(BuildContext context) async {
    final u = url;
    if (u == null || u.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await launcher.open(u);
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Impossible d’ouvrir la page. Réessaie plus tard.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = url != null && url!.isNotEmpty;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          PhosphorIcon(
            PhosphorIconsRegular.fileText,
            size: 14,
            color: available ? AuryelColors.goldLight : AuryelColors.textMuted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: AuryelText.body(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: available
                    ? AuryelColors.goldLight
                    : AuryelColors.textMuted,
              ),
            ),
          ),
          if (available)
            const PhosphorIcon(
              PhosphorIconsRegular.arrowSquareOut,
              size: 12,
              color: AuryelColors.textMuted,
            )
          else
            Text(
              'Bientôt disponible',
              style: AuryelText.body(
                fontSize: 10.5,
                color: AuryelColors.textMuted,
              ),
            ),
        ],
      ),
    );
    if (!available) return row;
    return Semantics(
      button: true,
      link: true,
      label: label,
      child: InkWell(
        onTap: () => _open(context),
        borderRadius: BorderRadius.circular(8),
        child: row,
      ),
    );
  }
}

/// Deuxième confirmation de suppression : saisie explicite de « SUPPRIMER ».
class _DeleteConfirmDialog extends StatefulWidget {
  @override
  State<_DeleteConfirmDialog> createState() => _DeleteConfirmDialogState();
}

class _DeleteConfirmDialogState extends State<_DeleteConfirmDialog> {
  final TextEditingController _c = TextEditingController();
  static const _word = 'SUPPRIMER';
  bool get _ok => _c.text.trim().toUpperCase() == _word;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AuryelColors.surface,
      title: Text(
        'Confirmer la suppression',
        style: AuryelText.display(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Écris « $_word » pour confirmer.',
            style: AuryelText.body(fontSize: 13, color: AuryelColors.textMuted),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            style: AuryelText.display(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
            cursorColor: AuryelColors.gold,
            decoration: const InputDecoration(
              hintText: _word,
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: AuryelColors.warmBorder),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: AuryelColors.gold, width: 1.5),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'Annuler',
            style: AuryelText.body(color: AuryelColors.textMuted),
          ),
        ),
        TextButton(
          onPressed: _ok ? () => Navigator.of(context).pop(true) : null,
          child: Text(
            'Supprimer définitivement',
            style: AuryelText.body(
              fontWeight: FontWeight.w600,
              color: _ok ? AuryelColors.goldLight : AuryelColors.textMuted,
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Ligne navigable réutilisable
// ---------------------------------------------------------------------------

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final PhosphorIconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              PhosphorIcon(icon, size: 14, color: AuryelColors.goldLight),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: AuryelText.body(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AuryelColors.goldLight,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              const PhosphorIcon(
                PhosphorIconsRegular.caretRight,
                size: 12,
                color: AuryelColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _fmtDate(DateTime d) {
  final dd = d.day.toString().padLeft(2, '0');
  final mm = d.month.toString().padLeft(2, '0');
  return '$dd/$mm/${d.year}';
}

// ---------------------------------------------------------------------------
// Feuille « Modifier mon prénom » (§4)
// ---------------------------------------------------------------------------

/// Bottom sheet minimal : champ prérempli + Annuler / Enregistrer. Le PATCH
/// backend est lancé DEPUIS la feuille (via [submit]) pour pouvoir afficher un
/// chargement discret, bloquer le double-tap et montrer une erreur propre sans
/// fermer. En cas de succès, on referme en renvoyant la valeur ; l'appelant
/// applique alors l'état local (aucun faux succès, aucune divergence).
class _EditNameSheet extends StatefulWidget {
  const _EditNameSheet({required this.initialValue, required this.submit});

  final String initialValue;
  final Future<ProfileSyncOutcome> Function(String value) submit;

  @override
  State<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends State<_EditNameSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = _controller.text.trim();
    if (value.isEmpty || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final outcome = await widget.submit(value);
    if (!mounted) return;
    switch (outcome) {
      case ProfileSyncOutcome.ok:
        Navigator.of(context).pop(value);
      case ProfileSyncOutcome.unauthorized:
        setState(() {
          _saving = false;
          _error =
              'Session expirée. Reconnecte-toi pour modifier tes informations.';
        });
      case ProfileSyncOutcome.retryable:
        setState(() {
          _saving = false;
          _error = 'Impossible d’enregistrer pour le moment. Réessaie.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Container(
      decoration: const BoxDecoration(
        gradient: AuryelColors.backgroundGradient,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(
          top: BorderSide(color: AuryelColors.warmBorder, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            18,
            24,
            18 + media.viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Modifier mon prénom',
                style: AuryelText.display(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _controller,
                autofocus: true,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                style: AuryelText.display(
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                ),
                cursorColor: AuryelColors.gold,
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  hintText: 'Ton prénom',
                  hintStyle: AuryelText.display(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    color: AuryelColors.textMuted,
                  ),
                  enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: AuryelColors.warmBorder),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(
                      color: AuryelColors.gold,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: AuryelText.body(
                    fontSize: 12,
                    color: AuryelColors.goldLight,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text(
                        'Annuler',
                        style: AuryelText.body(color: AuryelColors.textMuted),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AuryelGoldButton(
                      label: _saving ? 'Enregistrement…' : 'Enregistrer',
                      enabled: !_saving,
                      onTap: _save,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
