import 'roue_reponses.dart';
import '../analytics/journey.dart';
import '../config/roue_config.dart';

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../notifications/notification_coordinator.dart';
import '../notifications/notification_payload.dart';
import '../notifications/notification_router.dart';
import '../notifications/notification_service.dart';
import '../analytics/first_party_analytics.dart';
import '../ads/ad_service.dart';
import '../screens/consultation_screen.dart';
import '../screens/explorer_screen.dart';
import '../screens/home_screen.dart';
import '../screens/onboarding/meta_consent_onboarding_screen.dart';
import '../screens/onboarding/notification_onboarding_screen.dart';
import '../screens/premium_screen.dart';
import 'daily_message_sheet.dart' show showTodayThoughtSheet;
import 'open_offer_sheet.dart';
import '../data/daily_thought.dart' show DailyThoughtRepository;
import '../data/streak_sync.dart';
import 'widget_install_prompt.dart';
import '../state/auryel_state.dart';
import '../services/app_update_alert.dart';
import '../screens/web_push_screen.dart';
import '../screens/mon_jour_screen.dart';
import '../screens/onboarding/tirage_web_arrivee_screen.dart'
    show ecranResultatWeb;
import '../data/resultat_web_en_attente.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../web/web_platform.dart' as web_platform;
import '../web/web_push_logic.dart';
import '../web/web_push_prefs.dart';
import '../web/wa_arrival.dart';
import '../state/rewards_controller.dart';
import '../state/wellbeing_controller.dart';
import '../state/unread_controller.dart';
import '../theme/auryel_theme.dart';
import 'main_nav_scope.dart';
import '../startup_trace.dart';
import 'icones_gravees.dart';

export 'main_nav_scope.dart'
    show
        MainNavScope,
        kTabHome,
        kTabExplorer,
        kTabBienEtre,
        kTabMonJour,
        kTabConsultation,
        kTabTarifs;

/// Coquille de navigation produit (18/11/2026) : Accueil · Tirages · Mon
/// jour (centre) · Consultation · Tarifs. Les destinations historiques
/// restent dans le code, mais ne sont plus des onglets principaux.
class MainNavShell extends StatefulWidget {
  /// Nombre d'accueils montés (> 0 : l'app a quitté le démarrage). Lu par
  /// la reprise web après paiement pour ne pas ouvrir la discussion sous
  /// l'écran de démarrage.
  static final ValueNotifier<int> mountedCount = ValueNotifier<int>(0);

  const MainNavShell({
    super.key,
    this.notificationsOverride,
    this.initialTabIndex = kTabHome,
    this.initialConsultationAdvisorId,
    this.initialConsultationPortraitVariantId,
    this.initialConsultationOnboardingEntry = false,
    this.suppressStartupPrompts = false,
    this.initialConsultationPlayIntroAudio = true,
    this.thoughtRepositoryOverride,
  });

  /// Test uniquement : source de la pensée du jour ouverte par une
  /// notification `share_thought` (sinon contenu distant / pack local).
  final DailyThoughtRepository? thoughtRepositoryOverride;

  /// Test uniquement : service de notifications injecté (sinon lu depuis
  /// [NotificationScope], sinon aucun traitement).
  final AuryelNotificationService? notificationsOverride;

  /// Optional entry point used when onboarding hands off to the normal app.
  /// The shell remains the owner of the bottom navigation while Consultation
  /// opens the exact guide/thread requested by onboarding.
  /// Entrée sans compte (10/11/2026) : la discussion s'ouvre aussitôt
  /// par-dessus l'accueil ; aucune fenêtre au démarrage (notifications, mise
  /// à jour), sinon elle clignotait avant la discussion. Elles sont proposées
  /// plus tard, après la 1re consultation.
  final bool suppressStartupPrompts;

  final int initialTabIndex;
  final String? initialConsultationAdvisorId;
  final String? initialConsultationPortraitVariantId;
  final bool initialConsultationOnboardingEntry;

  /// Faux quand la fiche du guide a déjà joué son vocal de présentation.
  final bool initialConsultationPlayIntroAudio;

  @override
  State<MainNavShell> createState() => _MainNavShellState();
}

class _MainNavShellState extends State<MainNavShell> {
  int _index = 0;

  late final ValueNotifier<String?> _pendingAdvisorId;
  late final List<Widget> _screens;
  bool _tarifsOpened = false;

  // Chaque shell possède ses propres instances d'écran. Une liste statique
  // partageait les mêmes widgets Stateful entre deux montages successifs
  // (notamment après AdultGate), ce qui pouvait laisser un callback
  // d'animation/transformation actif dans la suite Flutter.
  static const _router = NotificationRouter();

  AuryelNotificationService? _notifications;
  StreamSubscription<NotificationPayload>? _openedSub;
  StreamSubscription<NotificationPayload>? _foregroundTapSub;

  /// Destination reçue mais non encore routable (utilisateur pas connecté sur
  /// une cible `requiresAuth`) : rejouée dès que la session devient valide.
  NotificationRoute? _pendingRoute;

  @override
  void initState() {
    super.initState();
    MainNavShell.mountedCount.value++;
    _index = widget.initialTabIndex.clamp(0, 4);
    Journey.at(_journeyTabs[_index]);
    _tarifsOpened = _index == kTabTarifs;
    AuryelAds.instance.setPrimaryDestinationProtected(
      _index == kTabHome ? false : true,
    );
    // Entrée réelle dans l'app : moment de proposer le consentement pub
    // reporté au premier lancement (no-op sinon).
    unawaited(AuryelAds.instance.showDeferredConsentForm());
    _pendingAdvisorId = ValueNotifier(null);
    _screens = [
      const HomeScreen(),
      const ExplorerScreen(),
      const MonJourScreen(),
      ConsultationScreen(
        notificationAdvisorId: _pendingAdvisorId,
        initialAdvisorId: widget.initialConsultationAdvisorId,
        initialPortraitVariantId: widget.initialConsultationPortraitVariantId,
        onboardingEntry: widget.initialConsultationOnboardingEntry,
        playIntroAudio: widget.initialConsultationPlayIntroAudio,
        onFirstConsultationExitToHome: () => _goToTab(kTabHome),
      ),
      const PremiumScreen(embedded: true),
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _updateAlertShown = widget.suppressStartupPrompts
            ? Future<bool>.value(false)
            : AppUpdateAlertService().showIfNeeded(context);
        // Connexion sur un nouveau téléphone : écran notifications (puis
        // widget) dès l'arrivée, avant toute autre fenêtre, quel que soit
        // l'onglet affiché.
        _notificationStepShown = _updateAlertShown.then(
          (updateShown) =>
              updateShown ||
                  !mounted ||
                  !_isSignedIn ||
                  // Entrée dans la 1re consultation : jamais de fenêtre par-dessus
                  // (elle s'affichait une fraction de seconde puis disparaissait).
                  widget.suppressStartupPrompts ||
                  widget.initialConsultationOnboardingEntry
              ? false
              : _askNotificationsOnce(),
        );
        // Résultat du tirage web resté en attente (appli fermée avant le
        // toucher de la notification) : il s'ouvre au lancement suivant.
        unawaited(
          _notificationStepShown.then((_) async {
            if (!mounted || ResultatWebEnAttente.annonceCetteSession) return;
            if (await ResultatWebEnAttente.existe()) {
              await _ouvrirResultatWeb();
            }
          }),
        );
      }
    });
  }

  /// Ouvre le résultat du tirage web (notification « Voir mon résultat »).
  Future<void> _ouvrirResultatWeb() async {
    final r = await ResultatWebEnAttente.prendre();
    if (!mounted || r == null) return;
    final ecran = ecranResultatWeb(r);
    if (ecran == null) return;
    Navigator.of(context).popUntil((entry) => entry.isFirst);
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ecran));
  }

  static const List<String> _journeyTabs = <String>[
    'onglet:accueil',
    'onglet:explorer',
    'onglet:mon_jour',
    'onglet:consultation',
    'onglet:tarifs',
  ];

  void _goToTab(int i) {
    if (i < 0 || i >= _screens.length) return;
    if (i < _journeyTabs.length) Journey.at(_journeyTabs[i]);
    final changed = _index != i;
    if (changed) {
      setState(() {
        _index = i;
        if (i == kTabTarifs) _tarifsOpened = true;
      });
    }
    AuryelAds.instance.setPrimaryDestinationProtected(i != kTabHome);
    // La mission « Moment » n'est PLUS cochée à l'ouverture de l'onglet : elle
    // l'est uniquement sur une écoute réellement aboutie (cf. MeditationScreen).
    //
    // AUDIT ACCUEIL/PARCOURS — les onglets restent tous montés (IndexedStack
    // implicite via `_screens`) : revenir sur Accueil ne redéclenche PAS son
    // `initState`. On resynchronise donc explicitement le parcours bien-être
    // partagé au retour sur l'onglet Accueil, pour qu'une mission validée
    // pendant un tirage/une consultation/une méditation se reflète sans
    // jamais fermer/rouvrir l'app.
    if (changed && i == kTabHome) {
      WellbeingScope.maybeReadOf(context)?.refresh();
      // GROS CHANTIER AURYEL (Prompt 2/5) — même logique pour les Étoiles :
      // un tirage/une méditation/un partage effectué dans un autre onglet
      // peut avoir crédité des Étoiles ; le solde du header Accueil doit se
      // refléter sans jamais fermer/rouvrir l'app.
      RewardsScope.maybeReadOf(context)?.refresh();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _notifications ??=
        widget.notificationsOverride ??
        NotificationScope.maybeOf(context)?.service;
    if (_openedSub == null && _notifications != null) {
      _openedSub = _notifications!.onMessageOpened.listen(_handlePayload);
      // Tap sur une notif locale affichée au premier plan (même routage).
      final coordinator = NotificationScope.maybeOf(context)?.coordinator;
      _foregroundTapSub = coordinator?.onNotificationTap.listen(_handlePayload);
      // Notification ayant lancé l'app depuis un état terminé — traitée
      // maintenant que la navigation est prête (consommation unique).
      final initial = _notifications!.takeInitialPayload();
      if (initial != null) {
        // Offre / cadeau ouvrent une page ou une fenêtre : jamais pendant le
        // build (démarrage à froid depuis la notification, audit 10/10).
        final opensRoute =
            initial.type == NotificationType.premiumOffer ||
            initial.type == NotificationType.giftQuestion ||
            initial.type == NotificationType.shareThought ||
            initial.type == NotificationType.dailyThought ||
            initial.type == NotificationType.resultatWeb;
        if (opensRoute) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _handlePayload(initial);
          });
        } else {
          _handlePayload(initial);
        }
      }
      _launchedFromNotification = initial != null;
    }
    // Une session redevenue valide -> on rejoue une éventuelle destination
    // différée (ex. personal_guidance reçue hors connexion).
    if (_pendingRoute != null && _isSignedIn) {
      final route = _pendingRoute!;
      _pendingRoute = null;
      if (route.tabIndex == kTabConsultation) {
        final unread = UnreadScope.maybeReadOf(context);
        unread?.noteConsultationAdvisor(route.advisorId);
        _pendingAdvisorId.value = route.advisorId;
        unawaited(unread?.refresh());
      }
      _goToTab(route.tabIndex);
    }
    _scheduleOpenOffer();
  }

  bool get _isSignedIn => AuthScope.maybeOf(context)?.isSignedIn ?? true;

  bool _launchedFromNotification = false;
  bool _openOfferScheduled = false;

  /// Fenêtre « mis à jour » de ce lancement : si elle s'affiche, aucune autre
  /// fenêtre (cadeau, offre, widget) n'est empilée par-dessus ce jour-là.
  Future<bool> _updateAlertShown = Future.value(false);

  /// Écran notifications de ce lancement (connexion sur un nouvel appareil) :
  /// s'il s'affiche, l'offre et le cadeau attendent le lancement suivant.
  Future<bool> _notificationStepShown = Future.value(false);

  /// Offre exceptionnelle à l'ouverture (1 fois/jour, serveur décideur).
  /// Jamais quand l'app a été ouverte par une notification.
  void _scheduleOpenOffer() {
    if (_openOfferScheduled || widget.notificationsOverride != null) return;
    // Juste après l'inscription (1re réponse en cours) : ni offre ni roue
    // ni widget sur ce lancement (11/11/2026).
    if (widget.suppressStartupPrompts) return;
    unawaited(StreakSync.instance.refresh());
    if (AuthScope.maybeOf(context)?.rewardsApi == null) return;
    _openOfferScheduled = true;
    Future<void>.delayed(const Duration(seconds: 3), () {
      if (!mounted || _launchedFromNotification || _index != kTabHome) return;
      unawaited(() async {
        if (await _updateAlertShown || !mounted) return;
        // Connexion sur un nouveau téléphone : l'étape notifications (puis
        // widget) de l'inscription n'a pas eu lieu. Rien d'autre ce jour-là.
        if (await _notificationStepShown) return;
        if (!mounted) return;
        // Accord à la mesure Meta jamais répondu (connexion sur un nouveau
        // navigateur, onglet fermé) : même écran, rien d'autre ce jour-là.
        if (await _askMetaConsentOnce()) return;
        if (!mounted) return;
        // Un cadeau en attente passe avant l'offre : jamais les deux.
        if (await _runQuestionWheel()) return;
        if (!mounted) return;
        if (await OpenOfferSheet.maybeShow(context, guideName: _guideName())) {
          return;
        }
        // Widget « Pensée du jour » : proposé une fois (Android et iPhone),
        // jamais par-dessus une conversation ou un autre écran.
        if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) {
          return;
        }
        await WidgetInstallPrompt.maybeShowOnce(
          context,
          guideName: _guideName(),
        );
      }());
    });
  }

  /// Écran notifications, une fois par appareil, seulement si l'autorisation
  /// n'a jamais été demandée. `true` s'il s'est affiché.
  ///
  /// Jamais par-dessus la 1re consultation : celle-ci ouvre la discussion
  /// automatiquement dès la réponse du serveur, ce qui recouvrait la page
  /// (« elle s'enlève avant que j'aie le temps de lire », iPhone 19/10).
  /// La page n'est marquée « vue » qu'une fois réellement affichée.
  Future<bool> _showWebPushIntroOnce() async {
    // 20/10/2026 : jamais automatique (ni à la sortie du chat) : la page
    // s'ouvre par la carte du guide (10 min) ou depuis le Profil. Seule
    // exception : arrivée par « Ouvrir dans Safari », dont c'est le but.
    if (!WaArrival.fromSafariButton) return false;
    bool canShow() =>
        mounted &&
        !widget.initialConsultationOnboardingEntry &&
        _index == kTabHome &&
        (ModalRoute.of(context)?.isCurrent ?? true) &&
        !(ConsultationScope.maybeReadOf(context)?.distress ?? false);
    if (!canShow()) return false;
    final step = webPushStep(web_platform.readWebPushEnv());
    if (step == WebPushStep.enabled ||
        step == WebPushStep.unsupported ||
        step == WebPushStep.denied) {
      return false;
    }
    const prefs = WebPushPrefs();
    if (await prefs.hasShownIntro()) return false;
    // Laisse l'accueil s'installer : tout écran ouvert automatiquement au
    // démarrage passe d'abord, la page ne sera jamais recouverte ensuite.
    await Future<void>.delayed(kWebPushIntroDelay);
    if (!canShow()) return false;
    await prefs.markIntroShown();
    if (!mounted) return false;
    await openWebPushScreen(context);
    return true;
  }

  Future<bool> _askNotificationsOnce() async {
    // Web : page « Reçois tes messages » une fois par appareil (après
    // l'inscription / la 1re arrivée), jamais en détresse.
    if (kIsWeb) return _showWebPushIntroOnce();
    final service = NotificationScope.maybeOf(context)?.service;
    if (service == null) return false;
    try {
      final status = await service.permissionStatus();
      if (status != NotificationPermissionStatus.notDetermined) return false;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(NotificationOnboardingScreen.shownPrefsKey) ?? false) {
        return false;
      }
    } catch (_) {
      return false;
    }
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => NotificationOnboardingScreen(
          onDone: () => Navigator.of(routeContext).pop(),
        ),
      ),
    );
    return true;
  }

  /// Jamais par-dessus la 1re consultation ou un autre écran, jamais en
  /// détresse.
  Future<bool> _askMetaConsentOnce() async {
    if (widget.initialConsultationOnboardingEntry ||
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        (ConsultationScope.maybeReadOf(context)?.distress ?? false)) {
      return false;
    }
    return MetaConsentOnboardingScreen.maybeShowOnce(context);
  }

  String? _guideName() => context
      .findAncestorWidgetOfExactType<AuryelStateScope>()
      ?.notifier
      ?.selectedAdvisor;

  bool _questionWheelRunning = false;

  /// Roue en réponses (21/11/2026). Depuis une notification : le droit
  /// [grantId]. À l'ouverture de l'appli : seulement une roue envoyée encore
  /// valable. Gagnée -> direction la consultation.
  Future<bool> _runQuestionWheel({String? grantId}) async {
    if (_questionWheelRunning || !mounted) return false;
    _questionWheelRunning = true;
    try {
      final name = _guideName();
      final tour = await RoueReponsesFlow.proposer(
        context,
        guideName: (name == null || name.isEmpty) ? 'Ton guide' : name,
        grantId: grantId,
        seulementEnvoyee: grantId == null,
      );
      final won = tour != null && tour.prize > 0;
      if (won && mounted) _goToTab(kTabConsultation);
      return won;
    } finally {
      _questionWheelRunning = false;
    }
  }

  /// Traduit un payload en changement d'onglet. Cible inconnue -> rien. Cible
  /// `requiresAuth` alors que l'utilisateur n'est pas connecté -> différée
  /// (jamais poussé de force dans Consultation). JAMAIS la Boutique.
  void _handlePayload(NotificationPayload payload) {
    final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);
    if (analytics != null && payload.isActionable) {
      unawaited(
        analytics.log(
          'notification_opened',
          properties: {
            'category': payload.type.wire,
            if (payload.advisor != null) 'advisor_id': payload.advisor!,
          },
        ),
      );
    }
    // Garde-fou détresse : aucune roue ni offre, même ouverte par un lien
    // (`/?notif=…` sur le web) ou une ancienne notification.
    // Idem pour l'invitation à partager la pensée du jour (`share_thought`).
    if ((payload.type == NotificationType.giftQuestion ||
            payload.type == NotificationType.premiumOffer ||
            payload.type == NotificationType.shareThought) &&
        (ConsultationScope.maybeReadOf(context)?.distress ?? false)) {
      return;
    }
    // Notification du matin (18/11/2026, Nathanyel) : horoscope et mot du
    // jour -> onglet « Mon jour » (partage possible depuis la page, jamais
    // proposé en détresse).
    if (payload.type == NotificationType.dailyThought) {
      if (!mounted) return;
      Navigator.of(context).popUntil((entry) => entry.isFirst);
      _goToTab(kTabMonJour);
      return;
    }
    if (payload.type == NotificationType.resultatWeb) {
      if (!mounted) return;
      unawaited(_ouvrirResultatWeb());
      return;
    }
    if (payload.type == NotificationType.shareThought) {
      // « Une amie a peut-être besoin de cette pensée aujourd'hui » :
      // l'accueil, puis directement la feuille de partage du jour.
      if (!mounted) return;
      Navigator.of(context).popUntil((entry) => entry.isFirst);
      _goToTab(kTabHome);
      unawaited(
        showTodayThoughtSheet(
          context,
          repository: widget.thoughtRepositoryOverride,
        ),
      );
      return;
    }
    if (payload.type == NotificationType.giftWheel ||
        payload.type == NotificationType.giftQuestion) {
      // Roue en réponses (21/11/2026) : elle s'ouvre sur l'accueil ; la
      // notification porte le droit (`grant_id`) quand elle vient d'un envoi.
      if (!mounted) return;
      Navigator.of(context).popUntil((entry) => entry.isFirst);
      _goToTab(kTabHome);
      unawaited(_runQuestionWheel(grantId: payload.grantId));
      return;
    }
    if (payload.type == NotificationType.premiumOffer) {
      // Offre exceptionnelle : directement la page Premium (offre barrée).
      if (!mounted) return;
      Navigator.of(context).popUntil((entry) => entry.isFirst);
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const PremiumScreen()));
      return;
    }
    final route = _router.routeForPayload(payload);
    if (route == null || !mounted) return;
    if (route.requiresAuth && !_isSignedIn) {
      _pendingRoute = route;
      return;
    }
    if (route.tabIndex == kTabConsultation) {
      final unread = UnreadScope.maybeReadOf(context);
      unread?.noteConsultationAdvisor(route.advisorId);
      _pendingAdvisorId.value = route.advisorId;
      unawaited(unread?.refresh());
      // A notification tap must leave an already-open ChatScreen before the
      // consultation destination is selected. Otherwise the underlying tab
      // changes while the old chat remains visibly on top.
      Navigator.of(context).popUntil((entry) => entry.isFirst);
    }
    _goToTab(route.tabIndex);
  }

  @override
  void dispose() {
    MainNavShell.mountedCount.value--;
    _openedSub?.cancel();
    _foregroundTapSub?.cancel();
    _pendingAdvisorId.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    StartupTrace.mark('home/main-nav-build');
    // A shell peut rester sous une route secondaire (Dashboard, chat, etc.).
    // Dans ce cas aucun de ses écrans ne doit continuer à animer : le
    // scheduler Flutter considère toujours ces tickers comme actifs, même
    // lorsqu'ils sont visuellement masqués.
    final routeVisible = ModalRoute.of(context)?.isCurrent ?? true;
    return MainNavScope(
      goToTab: _goToTab,
      currentIndex: _index,
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          // Keep screens mounted so tab state survives, but pause tickers in
          // offstage screens and when the shell is covered by a pushed route.
          children: [
            for (var i = 0; i < _screens.length; i++)
              TickerMode(
                enabled: routeVisible && i == _index,
                // Tarifs : construit à la première ouverture seulement
                // (pas de paywall monté ni compté au lancement).
                child: i == kTabTarifs && !_tarifsOpened
                    ? const SizedBox.shrink()
                    : _screens[i],
              ),
          ],
        ),
        bottomNavigationBar: AuryelTabBar(
          currentIndex: _index,
          onTap: _goToTab,
          consultationUnread: UnreadScope.maybeOf(context)?.consultation ?? 0,
        ),
      ),
    );
  }
}

/// Barre d'onglets du bas (publique pour l'outil de captures).
class AuryelTabBar extends StatelessWidget {
  const AuryelTabBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.consultationUnread = 0,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final int consultationUnread;

  // Icônes « gravure dorée » (18/11/2026, style A choisi par Nathanyel).
  static const _tabs = [
    (label: 'Accueil', icone: IconeAuryel.accueil),
    (label: 'Expériences', icone: IconeAuryel.tirages),
    (label: 'Mon jour', icone: IconeAuryel.monJour),
    (label: 'Consultation', icone: IconeAuryel.consultation),
    (label: 'Tarifs', icone: IconeAuryel.tarifs),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const Key('auryel-bottom-tab-bar'),
      decoration: BoxDecoration(
        color: AuryelColors.surface,
        border: Border(
          top: BorderSide(color: AuryelColors.warmBorder, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(_tabs.length, (i) {
              final tab = _tabs[i];
              final active = i == currentIndex;
              final centre = i == kTabMonJour;
              final color = active ? AuryelColors.gold : AuryelColors.textMuted;
              final iconSize = centre ? 28.0 : 25.0;

              final iconWidget = centre
                  ? Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AuryelColors.gold.withValues(
                          alpha: active ? 0.20 : 0.12,
                        ),
                        border: Border.all(
                          color: AuryelColors.goldLight.withValues(
                            alpha: active ? 0.85 : 0.5,
                          ),
                          width: 1.2,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: IconeGravee(
                        tab.icone,
                        taille: iconSize,
                        couleur: active
                            ? AuryelColors.goldLight
                            : AuryelColors.gold,
                        active: active,
                      ),
                    )
                  : IconeGravee(
                      tab.icone,
                      taille: iconSize,
                      couleur: color,
                      active: active,
                    );

              final unread = i == kTabConsultation ? consultationUnread : 0;
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: active,
                  label: tab.label,
                  child: InkWell(
                    onTap: () => onTap(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            iconWidget,
                            if (unread > 0)
                              Positioned(
                                right: -8,
                                top: -5,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 16,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AuryelColors.gold,
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Text(
                                    '$unread',
                                    textAlign: TextAlign.center,
                                    style: AuryelText.body(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      color: AuryelColors.backgroundDeep,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        SizedBox(height: centre ? 2 : 4),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          // FittedBox : le libellé reste lisible sur 360 dp.
                          // se réduit au lieu d'être coupé ou de déborder à
                          // 360 dp.
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              tab.label,
                              maxLines: 1,
                              softWrap: false,
                              style: AuryelText.body(
                                fontSize: centre ? 10 : 10.5,
                                fontWeight: (active || centre)
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: centre && !active
                                    ? AuryelColors.gold
                                    : color,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
