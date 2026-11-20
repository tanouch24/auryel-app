import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api/account_api.dart';
import 'api/ai_report_api.dart';
import 'api/api_client.dart';
import 'api/auth_api.dart';
import 'api/billing_api.dart';
import 'api/consultation_api.dart';
import 'api/content_api.dart';
import 'api/memory_api.dart';
import 'api/mini_game_api.dart';
import 'api/profile_api.dart';
import 'api/support_api.dart';
import 'api/readings_api.dart';
import 'api/rewards_api.dart';
import 'api/stripe_billing_api.dart';
import 'api/tirage_api.dart';
import 'api/crystal_ball_api.dart';
import 'api/structured_explorer_api.dart';
import 'api/wellbeing_api.dart';
import 'api/wellbeing_program_api.dart';
import 'api/wellbeing_ebooks_api.dart';
import 'api/unread_api.dart';
import 'api/avis_compte_api.dart';
import 'data/auth_repository.dart';
import 'data/content_repository.dart';
import 'data/iap_gateway.dart';
import 'data/installation_id_store.dart';
import 'data/onboarding_repository.dart';
import 'data/shop_cart_store.dart';
import 'data/streak_sync.dart';
import 'data/thought_widget_sync.dart';
import 'data/subscription_manager.dart';
import 'data/token_store.dart';
import 'data/wake_video.dart';
import 'data/web_stripe_gateway.dart';
import 'data/install_referrer.dart';
import 'data/install_source.dart';
import 'notifications/fcm_notification_service.dart';
import 'notifications/local_notification_presenter.dart';
import 'notifications/notification_coordinator.dart';
import 'notifications/notification_payload.dart';
import 'notifications/push_token_registrar.dart';
import 'analytics/ad_attribution.dart';
import 'data/purchase.dart';
import 'data/tirage_web.dart';
import 'analytics/meta_events.dart';
import 'analytics/first_party_analytics.dart';
import 'analytics/journey.dart';
import 'ads/ad_service.dart';
import 'config/ads_config.dart';
import 'state/meta_consent_controller.dart';
import 'screens/chat_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/onboarding/email_auth_screen.dart';
import 'screens/wake_ringing_screen.dart';
import 'services/google_identity.dart';
import 'services/launcher_badge_channel.dart';
import 'state/auryel_state.dart';
import 'state/auth_controller.dart';
import 'state/consultation_controller.dart';
import 'state/purchase_controller.dart';
import 'state/rewards_controller.dart';
import 'state/wellbeing_controller.dart';
import 'state/wellbeing_program_controller.dart';
import 'state/wellbeing_ebooks_controller.dart';
import 'state/unread_controller.dart';
import 'state/web_payment_return.dart';
import 'theme/auryel_theme.dart';
import 'startup_trace.dart';
import 'web/url_cleaner.dart';
import 'screens/onboarding/password_reset_screens.dart';
import 'web/web_platform.dart' as web_platform;
import 'web/wa_arrival.dart';
import 'web/wa_code.dart';
import 'web/pending_question_store.dart';
import 'widgets/proposer_compte.dart';
import 'widgets/advisors_carousel.dart';
import 'widgets/main_nav_shell.dart';
import 'web/web_push_logic.dart';
import 'web/web_safe_area.dart';

void main() async {
  StartupTrace.mark('process/main');
  WidgetsFlutterBinding.ensureInitialized();
  StartupTrace.mark('flutter/engine-ready');
  // Widget iOS « Pensée du jour » : App Group partagé (no-op hors iOS).
  unawaited(ThoughtWidgetSync.ensureAppGroup());

  final repository = LocalOnboardingRepository();
  final record = await repository.load();
  StartupTrace.mark('storage/onboarding-restored');

  // Meta App Events — INACTIF par défaut : sans config de build OU sans
  // consentement explicite persisté, `MetaEvents.create` renvoie un no-op.
  // Aucune collecte (identifiant publicitaire inclus) tant que l'utilisateur
  // n'a pas activé la mesure dans « Mon compte ».
  // Web : lien de pub (`utm_*`, `fbclid`) gardé avant tout, pour le pixel
  // (après accord) et nos statistiques d'inscription.
  if (kIsWeb) await AdAttribution.capture(Uri.base);
  final metaConsentGranted = await MetaConsentController.readPersisted();
  StartupTrace.mark('storage/meta-consent-read');
  final metaEvents = await MetaEvents.create(
    config: MetaConfig.fromEnvironment,
    consentGranted: metaConsentGranted,
  );
  StartupTrace.mark('analytics/ready');
  final metaConsent = MetaConsentController(events: metaEvents);
  unawaited(metaConsent.load());
  // AdMob/UMP : initialisation non bloquante et fail-open.
  // Formulaire de consentement reporté tant que l'onboarding n'est pas
  // terminé (il recouvrait la vidéo d'accueil) : proposé par [MainNavShell].
  // Publicités coupées (11/10/2026, `kAdsEnabled`) : rien n'est initialisé.
  if (adsEnabled) {
    unawaited(
      AuryelAds.instance.initialize(
        deferConsentForm: !(record?.onboardingCompleted ?? false),
      ),
    );
  }

  final apiClient = ApiClient();
  final consultationApi = ConsultationApi(apiClient);
  final billingApi = BillingApi(apiClient);
  final tirageApi = TirageApi(apiClient);
  final crystalBallApi = CrystalBallApi(apiClient);
  final structuredExplorerApi = StructuredExplorerApi(apiClient);
  final contentApi = ContentApi(apiClient);
  final wellbeingApi = WellbeingApi(apiClient);
  final wellbeingProgramApi = WellbeingProgramApi(apiClient);
  final wellbeingEbooksApi = WellbeingEbooksApi(apiClient);
  final readingsApi = ReadingsApi(apiClient);
  final auth = AuthController(
    repository: AuthRepository(
      api: AuthApi(apiClient),
      tokenStore: SecureTokenStore(),
    ),
    profileApi: ProfileApi(apiClient),
    consultationApi: consultationApi,
    tirageApi: tirageApi,
    crystalBallApi: crystalBallApi,
    structuredExplorerApi: structuredExplorerApi,
    aiReportApi: AiReportApi(apiClient),
    accountApi: AccountApi(apiClient),
    rewardsApi: RewardsApi(apiClient),
    wellbeingApi: wellbeingApi,
    memoryApi: MemoryApi(apiClient),
    miniGameApi: MiniGameApi(apiClient),
    supportApi: SupportApi(apiClient),
    readingsApi: readingsApi,
    avisCompteApi: AvisCompteApi(client: apiClient),
    // Signal anti-abus « heure gratuite » (identifiant d'INSTALLATION, pas de
    // compte). Généré LAZY au 1er `auth.installationId()` ; rien n'est envoyé
    // au backend tant que le contrat ne l'accepte pas (cf. rapport / doc).
    installationIdStore: SecureInstallationIdStore(),
    // « Continuer avec Google » : Android uniquement pour l'instant (iOS
    // demande sa propre configuration). Le bouton reste masqué tant que le
    // serveur ne l'annonce pas (GOOGLE_OAUTH_CLIENT_IDS non défini).
    googleIdentity: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? PluginGoogleIdentity()
        : null,
  );
  StartupTrace.mark('controllers/auth-ready');
  final firstPartyAnalytics = FirstPartyAnalytics(
    api: apiClient,
    tokenProvider: auth.currentToken,
    installationIdProvider: auth.installationId,
  );
  Journey.attach(firstPartyAnalytics);

  // UX-B §6 — changement de conseiller préféré : synchro `guide` seul via
  // l'`AuthController` existant (aucun second client HTTP).
  final state = AuryelState(
    repository: repository,
    initial: record,
    guideSync: (guideKey) => auth.syncGuide(guide: guideKey),
    onOnboardingCompleted: () {
      unawaited(metaEvents.logOnboardingCompleted());
      unawaited(() async {
        // Provenance publicitaire (web) : nom de campagne seulement.
        final ad = await AdAttribution.load();
        await firstPartyAnalytics.log(
          'onboarding_completed',
          properties: ad?.analyticsProperties ?? const <String, dynamic>{},
        );
      }());
    },
  );
  final consultation = ConsultationController(
    api: consultationApi,
    auth: auth,
    metaEvents: metaEvents,
    userIdProvider: () => state.userId,
  );
  // AUDIT ACCUEIL/PARCOURS — instance UNIQUE et PARTAGÉE (cf. WellbeingScope) :
  // Le parcours bien-être reste disponible dans son écran dédié ; la Home
  // n'affiche plus les missions et le wallet Étoiles porte les règles actives.
  // notifient désormais le MÊME contrôleur. Corrige l'incohérence où Accueil
  // pouvait annoncer la journée terminée pendant que Parcours affichait 3/4
  // (deux systèmes de suivi indépendants qui pouvaient diverger).
  final wellbeing = WellbeingController(
    api: wellbeingApi,
    tokenProvider: auth.currentToken,
  );
  final wellbeingProgram = WellbeingProgramController(
    api: wellbeingProgramApi,
    tokenProvider: auth.currentToken,
  );
  final wellbeingEbooks = WellbeingEbooksController(
    api: wellbeingEbooksApi,
    tokenProvider: auth.currentToken,
    authReadyProvider: () => auth.status != AuthStatus.unknown,
  );
  final unread = UnreadController(
    api: UnreadApi(apiClient),
    tokenProvider: auth.currentToken,
    badgeChannel: MethodChannelLauncherBadge(),
  );
  // GROS CHANTIER AURYEL (Prompt 2/5) — ÉTOILES : instance UNIQUE et PARTAGÉE
  // (cf. RewardsScope), même schéma que WellbeingController ci-dessus. Le
  // header Accueil et l'écran « Mes Étoiles » lisent et notifient le MÊME
  // contrôleur : jamais deux soldes affichés qui pourraient diverger.
  final rewards = RewardsController(
    api: auth.rewardsApi ?? RewardsApi(apiClient),
    tokenProvider: auth.currentToken,
  );
  // Contenu distant (pensée du jour + méditations) : serveur -> cache local
  // -> pack embarqué. Ne bloque jamais le démarrage ; sans réseau / session,
  // l'app sert le contenu embarqué comme avant.
  final content = ContentRepository(
    api: contentApi,
    tokenProvider: () => auth.currentToken(),
  );
  // Web : paiement Stripe Checkout (redirection dans le même onglet, crédit
  // par webhook serveur). Android / iOS : achats intégrés, inchangés.
  final stripeApi = kIsWeb ? StripeBillingApi(apiClient) : null;
  const checkoutMemo = PrefsWebCheckoutMemoStore();
  if (stripeApi != null) {
    webSubscriptionManager = StripePortalSubscriptionManager(
      api: stripeApi,
      tokenProvider: auth.currentToken,
    );
  }
  late final PurchaseController purchase;
  purchase = PurchaseController(
    billing: billingApi,
    readings: readingsApi,
    gateway: stripeApi != null
        ? WebStripeIapGateway(
            api: stripeApi,
            tokenProvider: auth.currentToken,
            relativeIdFor: (productId) =>
                purchase.readingRelativeFor(productId),
            onAlreadyPremium: consultation.refresh,
            beforeRedirect: (productId) => checkoutMemo.save(
              WebCheckoutMemo(
                productId: productId,
                purchasedSecondsBefore:
                    consultation.time?.purchasedRemainingSeconds,
              ),
            ),
          )
        : InAppPurchaseGateway(),
    auth: auth,
    consultation: consultation,
    metaEvents: metaEvents,
  );
  // Souscription à `purchaseStream` dès le démarrage (recommandation du plugin) ;
  // le chargement produit continue en tâche de fond.
  unawaited(purchase.initialize());

  // Notifications push (FCM Android). [FcmNotificationService] est la vraie
  // implémentation ; elle DÉGRADE proprement en « indisponible » tant que
  // Firebase n'est pas configuré (google-services.json absent) — aucun crash.
  // `start()` ne bloque JAMAIS le démarrage.
  //
  // Le jeton FCM est BUFFERISÉ et n'est envoyé au backend
  // (`POST /api/app/push/register`) que lorsqu'une session est valide
  // (`auth.isSignedIn`). Le désenregistrement se fait AVANT logout / suppression
  // de compte via `attachPushUnregister`.
  // Web : adresse d'arrivée (`?paiement=`, `?notif=`, `?wa=`), lue AVANT
  // son nettoyage plus bas.
  final launchUri = kIsWeb ? Uri.base : null;
  // Lien de l'e-mail « mot de passe oublié » (`?reset=…`), lu avant le
  // nettoyage de l'adresse.
  final resetParam = launchUri?.queryParameters['reset'];
  final passwordResetToken =
      resetParam != null &&
          RegExp(r'^[A-Za-z0-9_-]{20,200}$').hasMatch(resetParam)
      ? resetParam
      : null;
  // Accueil WhatsApp : contexte lu à la 1re consultation (repli : accueil
  // normal si la route n'existe pas ou ne répond pas).
  WaArrival.api = WaApi(apiClient);
  if (launchUri != null) {
    // Web : pas de referrer Google Play (page web des tirages : Android).
    TirageWebArrivee.terminer();
    // Lien d'accueil WhatsApp `?wa=<code>` : gardé 7 jours pour l'inscription.
    final waCode = parseWaCode(launchUri);
    await WaCodeStore.load(fromUrl: waCode);
    final env = web_platform.readWebPushEnv();
    // 19/10/2026 : plus de page « Reçois tes messages » avant l'inscription ;
    // l'installation est proposée par le guide, dans la discussion.
    WaArrival.fromSafariButton = arrivedFromWaSafari(launchUri);
    // iPhone : l'icône de l'écran d'accueil garde le code (stockage séparé
    // de Safari) via l'adresse de départ du manifeste.
    final kept = WaCodeStore.current;
    // Guide et prénom de l'invitation WhatsApp (404 -> parcours normal).
    if (kept != null) unawaited(WaArrival.resolve(kept));
    if (kept != null && !env.standalone) {
      web_platform.setWebStartUrl('/?wa=$kept');
    }
  } else {
    // Android : parcours WhatsApp -> Play Store (`referrer=wa%3D<code>`).
    // Lu une fois, en tâche de fond (jamais bloquant), puis même flux que le
    // `?wa=` du web. iOS : rien (lecture refusée hors Android).
    unawaited(() async {
      // 18/11/2026 : code de la page web des tirages (gardé jusqu'au
      // rattachement), lu avec le même referrer ; le splash l'attend.
      await TirageWebArrivee.charger();
      final code = await InstallReferrerWa.readOnce();
      TirageWebArrivee.terminer();
      await WaCodeStore.load(fromUrl: code);
      final kept = WaCodeStore.current;
      if (kept != null) await WaArrival.resolve(kept);
    }());
  }
  // Source d'installation (Play Store, pub, site) : notée au 1er lancement,
  // envoyée une fois après connexion.
  final installSourceCaptured = InstallSource.capture(
    webQuery: launchUri?.query,
  );
  final notifications = NotificationCoordinator(
    service: FcmNotificationService(
      webLaunchData: launchUri == null
          ? null
          : notificationDataFromUri(launchUri),
    ),
    registrar: HttpPushTokenRegistrar(
      apiClient: apiClient,
      bearerProvider: () => auth.currentToken(),
    ),
    isSignedIn: () => auth.isSignedIn,
  );
  auth.attachPushUnregister(notifications.unregisterCurrent);
  // Série de jours (11/10/2026) : le serveur fait foi, repli local hors ligne.
  StreakSync.instance.configure(api: auth.rewardsApi, token: auth.currentToken);
  // `true` au départ : un compte expiré au démarrage vide aussi le widget.
  var widgetOwnedByAccount = true;
  auth.addListener(() {
    if (auth.isSignedIn) {
      widgetOwnedByAccount = true;
      unawaited(firstPartyAnalytics.logSessionStarted());
      // Nouveau compte : l'accueil affichait « … » faute de solde chargé.
      consultation.refreshAll();
      unawaited(
        installSourceCaptured.then(
          (_) => InstallSource.sendOnce(firstPartyAnalytics),
        ),
      );
      unawaited(notifications.onSignedIn());
      unawaited(wellbeingProgram.refresh());
      unawaited(wellbeingEbooks.refresh());
      unawaited(unread.refresh());
      unawaited(StreakSync.instance.refresh());
    } else {
      consultation.reset();
      unread.clear();
      unawaited(StreakSync.instance.clearAccountCache());
      // Déconnexion / suppression du compte : widget vidé (une fois, au
      // passage connecté -> déconnecté).
      if (widgetOwnedByAccount) {
        widgetOwnedByAccount = false;
        unawaited(ThoughtWidgetSync.clear());
      }
    }
  });
  unawaited(notifications.start());

  // Web : retour de la page Stripe (`?paiement=ok|annule`). L'adresse est
  // nettoyée tout de suite (un rechargement ne rejoue pas le retour).
  Future<WebPaymentOutcome?>? webPaymentOutcome;
  if (launchUri != null) {
    final stripeReturn = parseStripeReturn(launchUri);
    if (stripeReturn != StripeReturn.none) {
      webPaymentOutcome = WebPaymentReturnHandler(
        memoStore: checkoutMemo,
        onConfirmed: (productId) {
          if (productId == kPremiumMonthlyProductId ||
              productId == kPremiumYearlyProductId) {
            unawaited(metaEvents.logSubscriptionStarted());
          }
        },
        refresh: consultation.refresh,
        snapshot: () => WebAccountSnapshot(
          signedIn: auth.isSignedIn,
          isPremium: consultation.quota?.isPremium ?? false,
          purchasedSeconds: consultation.time?.purchasedRemainingSeconds,
        ),
      ).handle(stripeReturn);
    }
    // Un rechargement ne rejoue ni le paiement ni la notification, et le
    // jeton du lien « mot de passe oublié » ne reste pas dans l'adresse.
    final clean = stripQueryParams(launchUri, {...kWebLaunchParams, 'reset'});
    if (clean != launchUri) replaceBrowserUrl(clean);
  }
  StartupTrace.mark('initializations/scheduled');

  runApp(
    AuryelApp(
      state: state,
      auth: auth,
      consultation: consultation,
      wellbeing: wellbeing,
      wellbeingProgram: wellbeingProgram,
      wellbeingEbooks: wellbeingEbooks,
      rewards: rewards,
      purchase: purchase,
      notifications: notifications,
      analytics: firstPartyAnalytics,
      metaEvents: metaEvents,
      metaConsent: metaConsent,
      content: content,
      unread: unread,
      webPaymentOutcome: webPaymentOutcome,
      passwordResetToken: passwordResetToken,
    ),
  );
  StartupTrace.mark('runApp-called');
}

class AuryelApp extends StatefulWidget {
  const AuryelApp({
    super.key,
    required this.state,
    required this.auth,
    required this.consultation,
    this.wellbeing,
    this.wellbeingProgram,
    this.wellbeingEbooks,
    this.rewards,
    this.purchase,
    this.notifications,
    this.analytics,
    this.metaEvents,
    this.metaConsent,
    this.content,
    this.unread,
    this.webPaymentOutcome,
    this.passwordResetToken,
  });

  /// Web : jeton du lien « mot de passe oublié » -> l'app s'ouvre sur le
  /// choix du nouveau mot de passe.
  final String? passwordResetToken;

  /// Web uniquement : résultat d'un retour de paiement Stripe, affiché en
  /// bandeau dès qu'il est connu. `null` partout ailleurs.
  final Future<WebPaymentOutcome?>? webPaymentOutcome;

  final AuryelState state;
  final AuthController auth;
  final ConsultationController consultation;

  /// AUDIT ACCUEIL/PARCOURS — optionnel : quand fourni (cas réel de `main()`),
  /// l'arbre est enveloppé d'un [WellbeingScope] PARTAGÉ par Accueil et
  /// « Mon parcours bien-être ». Absent des tests hérités qui ne touchent pas
  /// au parcours bien-être — ces écrans retombent alors sur leur ancien
  /// comportement (contrôleur local / repli local).
  final WellbeingController? wellbeing;
  final WellbeingProgramController? wellbeingProgram;
  final WellbeingEbooksController? wellbeingEbooks;

  /// GROS CHANTIER AURYEL (Prompt 2/5) — optionnel : quand fourni (cas réel
  /// de `main()`), l'arbre est enveloppé d'un [RewardsScope] PARTAGÉ par le
  /// header Accueil et l'écran « Mes Étoiles ». Absent des tests hérités qui
  /// ne touchent pas aux Étoiles.
  final RewardsController? rewards;

  /// Optionnel : contenu distant (pensée du jour + méditations). Quand fourni,
  /// l'arbre est enveloppé d'un [ContentScope]. Absent des tests hérités ->
  /// les écrans lisent le contenu embarqué comme avant.
  final ContentRepository? content;
  final UnreadController? unread;

  /// F5-B — optionnel : quand fourni (cas réel de `main()`), l'arbre est
  /// enveloppé d'un [PurchaseScope]. Absent dans les tests hérités qui ne
  /// touchent pas à l'achat.
  final PurchaseController? purchase;

  /// Optionnel : quand fourni, l'arbre est enveloppé d'un [NotificationScope]
  /// et le coordinateur est disposé avec l'app. Absent des tests hérités.
  final NotificationCoordinator? notifications;
  final FirstPartyAnalytics? analytics;

  /// Optionnel : mesure Meta (no-op sans config / sans consentement). Quand
  /// fourni, l'arbre est enveloppé d'un [AnalyticsScope].
  final MetaEvents? metaEvents;
  final MetaConsentController? metaConsent;

  @override
  State<AuryelApp> createState() => _AuryelAppState();
}

class _AuryelAppState extends State<AuryelApp> with WidgetsBindingObserver {
  /// Panier boutique LOCAL — instance unique, chargée depuis le disque au
  /// démarrage. Purement local (aucun backend, aucun Stripe).
  final ShopCartStore _cart = ShopCartStore.instance;

  /// Affiche une notif locale quand un message FCM arrive app au premier plan
  /// (Android n'affiche rien tout seul). `null` si aucun coordinateur (tests).
  StreamSubscription<NotificationPayload>? _foregroundSub;
  bool _wasBackgrounded = false;
  bool _routingToLogin = false;
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  static const _wakeAlarmPlatformChannel = MethodChannel('auryel/wake_alarm');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.auth.addListener(_handleAuthChanged);
    _achatsVus = widget.purchase?.achatsLivres ?? 0;
    widget.purchase?.addListener(_handleAchat);
    _wakeAlarmPlatformChannel.setMethodCallHandler(_handleWakeAlarmCall);
    MinorDeclaredNotice.onNotice = _showMinorDeclared;
    final paymentOutcome = widget.webPaymentOutcome;
    if (paymentOutcome != null) {
      unawaited(_showWebPaymentOutcome(paymentOutcome));
    }
    final notifications = widget.notifications;
    if (notifications != null) {
      final presenter = LocalNotificationPresenter()
        ..onSelect = notifications.handleForegroundTap;
      unawaited(presenter.initialize());
      _foregroundSub = notifications.onForegroundMessage.listen((payload) {
        widget.unread?.noteConsultationAdvisor(
          payload.type == NotificationType.personalGuidance
              ? payload.advisor
              : null,
        );
        if (kIsWeb) {
          // Web : affichée par le service worker des notifications.
          web_platform.showWebNotification(
            payload.title ?? 'Auryel',
            payload.body ?? '',
            payload.raw,
          );
        } else {
          unawaited(presenter.show(payload));
        }
        unawaited(widget.unread?.refresh() ?? Future<void>.value());
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.auth.removeListener(_handleAuthChanged);
    widget.purchase?.removeListener(_handleAchat);
    _foregroundSub?.cancel();
    widget.notifications?.dispose();
    _wakeAlarmPlatformChannel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _handleWakeAlarmCall(MethodCall call) async {
    if (call.method != 'wakeRingingIntent') return;
    unawaited(widget.analytics?.log('wake_triggered') ?? Future<void>.value());
    final raw = call.arguments;
    final map = raw is Map
        ? raw.map((key, value) => MapEntry(key.toString(), value))
        : const <String, dynamic>{};
    final video = WakeVideo.tryFromJson({
      'id': map['wakeVideoId'],
      'video_url': map['wakeVideoUrl'],
      'title': map['wakeVideoTitle'],
    });
    if (!mounted || video == null) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    await navigator.push(
      MaterialPageRoute(builder: (_) => WakeRingingScreen(video: video)),
    );
  }

  bool _minorNoticeOpen = false;

  /// 403 `minor_declared` : fenêtre sobre avec le message du serveur (une à
  /// la fois, aucune offre, aucun renvoi vers l'écran d'âge).
  void _showMinorDeclared(String message) {
    if (_minorNoticeOpen || !mounted) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    _minorNoticeOpen = true;
    unawaited(
      showDialog<void>(
        context: navigator.context,
        builder: (ctx) => AlertDialog(
          key: const Key('minor-declared-dialog'),
          backgroundColor: AuryelColors.backgroundMid,
          content: Text(
            message,
            style: AuryelText.body(
              fontSize: 15,
              height: 1.45,
              color: AuryelColors.textCream,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('J’ai compris'),
            ),
          ],
        ),
      ).whenComplete(() => _minorNoticeOpen = false),
    );
  }

  Future<void> _showWebPaymentOutcome(
    Future<WebPaymentOutcome?> pending,
  ) async {
    WebPaymentOutcome? outcome;
    try {
      outcome = await pending;
    } catch (_) {
      return;
    }
    if (!mounted || outcome == null) return;
    _messengerKey.currentState?.showSnackBar(
      SnackBar(
        key: const Key('web-payment-outcome'),
        content: Text(outcome.message),
        duration: const Duration(seconds: 7),
      ),
    );
    if (outcome.confirmed) await _resumeWebPendingQuestion();
  }

  /// Crédit visible après le paiement web : rouvre la consultation et relance
  /// la question restée en suspens (sauvegardée avant la redirection).
  Future<void> _resumeWebPendingQuestion() async {
    final userId = widget.auth.account?.userId;
    if (userId == null || userId.isEmpty) return;
    // Attendre l'accueil (sinon la discussion serait remplacée par la fin
    // du démarrage), 20 s au plus.
    for (var i = 0; i < 40 && MainNavShell.mountedCount.value <= 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
    }
    if (MainNavShell.mountedCount.value <= 0) return;
    final q = await const PendingQuestionStore().take(userId: userId);
    if (q == null || !mounted) return;
    final advisor = advisorByGuideKey(q.guideKey);
    final navigator = _navigatorKey.currentState;
    if (advisor == null || navigator == null) return;
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => ChatScreen(
            advisor: advisor,
            consultationId: q.consultationId,
            resumeQuestion: q,
          ),
        ),
      ),
    );
  }

  int _achatsVus = 0;

  /// iPhone sans compte (20/11/2026) : après un achat livré, on propose de
  /// créer un compte pour le retrouver sur un autre téléphone.
  void _handleAchat() {
    final n = widget.purchase?.achatsLivres ?? 0;
    if (n <= _achatsVus) return;
    _achatsVus = n;
    if (!widget.auth.isGuest) return;
    final ctx = _navigatorKey.currentState?.overlay?.context;
    if (ctx == null) return;
    unawaited(
      Future<void>.delayed(const Duration(seconds: 2), () async {
        if (!ctx.mounted) return;
        await proposerCompteSiInvite(ctx, MomentProposerCompte.achat);
      }),
    );
  }

  void _handleAuthChanged() {
    if (!mounted || widget.auth.status != AuthStatus.sessionExpired) return;
    if (_routingToLogin) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    _routingToLogin = true;
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
      (route) => false,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _wasBackgrounded = true;
      Journey.backgrounded();
    }
    // Retour de l'arrière-plan : une seule resynchro par passage au premier
    // plan — portefeuille (`/state`) ET liste des consultations (`/list`, J6-F2)
    // pour que « Consultations en cours » reflète l'activité la plus récente.
    if (state == AppLifecycleState.resumed && widget.auth.isSignedIn) {
      widget.consultation.refreshAll();
      unawaited(widget.unread?.refresh() ?? Future<void>.value());
      widget.wellbeing?.refresh();
      widget.wellbeingProgram?.refresh();
      widget.wellbeingEbooks?.refresh();
      widget.rewards?.refresh();
      if (_wasBackgrounded) {
        _wasBackgrounded = false;
        unawaited(
          AuryelAds.instance.showAppOpenIfEligible(
            // Le statut Premium inconnu ne doit jamais être traité comme
            // Free : une App Open ne peut être tentée qu'après un état quota
            // réellement fourni par le backend.
            isFree:
                widget.consultation.quota != null &&
                widget.consultation.quota!.isPremium == false,
            authenticated: widget.auth.isSignedIn,
            onboardingComplete:
                widget.state.onboardingCompleted &&
                !AuryelAds.instance.onboardingFlowActive,
            blocked: widget.consultation.hasActiveSession,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget tree = AuryelStateScope(
      state: widget.state,
      child: ShopCartScope(
        store: _cart,
        child: MaterialApp(
          title: 'Auryel',
          navigatorKey: _navigatorKey,
          // Web : bandeau de retour de paiement Stripe. Mobile : inchangé.
          scaffoldMessengerKey: widget.webPaymentOutcome != null
              ? _messengerKey
              : null,
          debugShowCheckedModeBanner: false,
          theme: AuryelTheme.dark,
          // App en français : calendrier, copier/coller, infobulles (14/10/2026,
          // vu en anglais sur iPhone).
          locale: const Locale('fr', 'FR'),
          supportedLocales: const [Locale('fr', 'FR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: widget.passwordResetToken != null
              ? NewPasswordScreen(token: widget.passwordResetToken!)
              : const SplashScreen(),
          // Web : marges de l'iPhone (icône d'écran d'accueil).
          builder: kIsWeb
              ? (context, child) =>
                    WebSafeArea(child: child ?? const SizedBox.shrink())
              : null,
        ),
      ),
    );
    final purchase = widget.purchase;
    if (purchase != null) {
      tree = PurchaseScope(controller: purchase, child: tree);
    }
    final notifications = widget.notifications;
    if (notifications != null) {
      tree = NotificationScope(
        service: notifications.service,
        router: notifications.router,
        coordinator: notifications,
        child: tree,
      );
    }
    final metaEvents = widget.metaEvents;
    final metaConsent = widget.metaConsent;
    if (metaEvents != null && metaConsent != null) {
      tree = AnalyticsScope(
        events: metaEvents,
        controller: metaConsent,
        child: tree,
      );
    }
    final content = widget.content;
    if (content != null) {
      tree = ContentScope(repository: content, child: tree);
    }
    final wellbeing = widget.wellbeing;
    if (wellbeing != null) {
      tree = WellbeingScope(controller: wellbeing, child: tree);
    }
    final wellbeingProgram = widget.wellbeingProgram;
    if (wellbeingProgram != null) {
      tree = WellbeingProgramScope(controller: wellbeingProgram, child: tree);
    }
    final wellbeingEbooks = widget.wellbeingEbooks;
    if (wellbeingEbooks != null) {
      tree = WellbeingEbooksScope(controller: wellbeingEbooks, child: tree);
    }
    final rewards = widget.rewards;
    if (rewards != null) {
      tree = RewardsScope(controller: rewards, child: tree);
    }
    final unread = widget.unread;
    if (unread != null) {
      tree = UnreadScope(controller: unread, child: tree);
    }
    final analytics = widget.analytics;
    if (analytics != null) {
      tree = FirstPartyAnalyticsScope(analytics: analytics, child: tree);
    }
    return AuthScope(
      controller: widget.auth,
      child: ConsultationScope(controller: widget.consultation, child: tree),
    );
  }
}
