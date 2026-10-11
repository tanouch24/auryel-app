import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/ads_config.dart';

ServerSideVerificationOptions rewardedSsvOptions({
  required String userId,
  required String customData,
}) => ServerSideVerificationOptions(userId: userId, customData: customData);

/// Contract AdMob/SSV du Rewarded Consultation V1. Le crédit réel est décidé
/// par le backend : une publicité validée donne une question conseiller.
const int rewardedConsultationQuestionAmount = 1;
const String rewardedConsultationQuestionItem = 'consultation_question';

/// iOS remains ad-free until a real AdMob iOS App ID is supplied at build
/// time. Android keeps its existing behavior and does not require this flag.
bool adsConfiguredForPlatform({
  required TargetPlatform platform,
  required String iosAppId,
}) => platform != TargetPlatform.iOS || iosAppId.trim().isNotEmpty;

String rewardedAdCtaLabel({bool loading = false}) =>
    loading ? 'Chargement…' : 'Regarder une publicité';

/// Règles synchrones d'éligibilité d'une App Open. La décision reste séparée
/// du chargement asynchrone afin d'être testable et de garantir qu'un statut
/// Premium inconnu (transmis ici comme `isFree: false`) fail-open vers l'app.
bool appOpenEligibility({
  required bool canRequestAds,
  required bool rewardedShowing,
  required bool isFree,
  required bool authenticated,
  required bool onboardingComplete,
  required bool blocked,
  required bool firstLaunch,
  required bool protectedExperienceActive,
}) =>
    canRequestAds &&
    !rewardedShowing &&
    isFree &&
    authenticated &&
    onboardingComplete &&
    !blocked &&
    !firstLaunch &&
    !protectedExperienceActive;

/// Façade unique AdMob. Les écrans ne manipulent jamais directement le SDK.
/// En debug, seuls les identifiants de test Google sont utilisés.
class AuryelAds {
  AuryelAds._();

  static final AuryelAds instance = AuryelAds._();

  static const _rewardedTest = 'ca-app-pub-3940256099942544/5224354917';
  static const _appOpenTest = 'ca-app-pub-3940256099942544/9257395921';
  static const _bannerTest = 'ca-app-pub-3940256099942544/6300978111';
  static const _rewardedProduction = 'ca-app-pub-9787163762873138/6173561021';
  static const _appOpenProduction = 'ca-app-pub-9787163762873138/7440384547';
  static const _bannerProduction = 'ca-app-pub-9787163762873138/9130449740';

  RewardedAd? _rewarded;
  AppOpenAd? _appOpen;
  bool _canRequestAds = false;
  bool _onboardingFlowActive = false;
  bool _firstLaunch = false;
  bool _primaryDestinationProtected = false;
  bool _nestedExperienceProtected = false;

  /// Le parcours post-inscription (présentation + Réveil) reste sans App Open
  /// tant que l'utilisateur n'est pas réellement entré dans l'application.
  bool get onboardingFlowActive => _onboardingFlowActive;

  void setOnboardingFlowActive(bool active) {
    _onboardingFlowActive = active;
  }

  /// Blocks App Open while a primary app destination or an immersive
  /// experience is visible. This is deliberately a UI guard only: it never
  /// changes entitlement, consultation time, or server state.
  bool get protectedExperienceActive =>
      _primaryDestinationProtected || _nestedExperienceProtected;

  void setProtectedExperienceActive(bool active) {
    _nestedExperienceProtected = active;
  }

  void setPrimaryDestinationProtected(bool active) {
    _primaryDestinationProtected = active;
  }

  bool _initializing = false;
  bool _rewardedShowing = false;
  DateTime? _lastRewardedAt;

  static const _iosAppId = String.fromEnvironment('AURYEL_ADMOB_IOS_APP_ID');

  /// Publicités coupées ([adsEnabled] == false) : tout le SDK reste inerte
  /// (ni initialisation, ni chargement, ni formulaire de consentement).
  bool get _configuredForPlatform =>
      adsEnabled &&
      adsConfiguredForPlatform(
        platform: defaultTargetPlatform,
        iosAppId: _iosAppId,
      );

  /// Profile/test builds must be safe to run without generating production
  /// impressions. Only a release build can select production unit IDs.
  bool get usesTestAds => !kReleaseMode;
  String get rewardedUnitId =>
      usesTestAds ? _rewardedTest : _rewardedProduction;
  String get appOpenUnitId => usesTestAds ? _appOpenTest : _appOpenProduction;
  String get bannerUnitId => usesTestAds ? _bannerTest : _bannerProduction;
  String get productionRewardedUnitId => _rewardedProduction;
  String get productionAppOpenUnitId => _appOpenProduction;
  String get productionBannerUnitId => _bannerProduction;
  bool get canRequestAds => adsEnabled && _canRequestAds;
  bool get rewardedReady => adsEnabled && _rewarded != null;
  bool get rewardedShowing => _rewardedShowing;

  /// Décision de confidentialité fournie par Google UMP.
  Future<bool> privacyOptionsRequired() async {
    if (!_configuredForPlatform) return false;
    try {
      return await ConsentInformation.instance
              .getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      return false;
    }
  }

  /// Ouvre le formulaire officiel UMP quand il est requis/disponible.
  Future<bool> showPrivacyOptions() async {
    if (!_configuredForPlatform) return false;
    try {
      final result = Completer<bool>();
      await ConsentForm.showPrivacyOptionsForm((error) {
        if (!result.isCompleted) result.complete(error == null);
      });
      final shown = await result.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () => false,
      );
      if (!shown) return false;
      _canRequestAds = await ConsentInformation.instance.canRequestAds();
      if (_canRequestAds) {
        _loadRewarded();
        _loadAppOpen();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// [deferConsentForm] : au tout premier lancement (onboarding non terminé),
  /// le formulaire UMP s'ouvrait PAR-DESSUS la vidéo d'accueil. On le reporte
  /// à l'entrée réelle dans l'app ([showDeferredConsentForm]).
  Future<void> initialize({bool deferConsentForm = false}) {
    if (!adsEnabled) return Future<void>.value();
    return _initFuture ??= _initialize(deferConsentForm: deferConsentForm);
  }

  Future<void>? _initFuture;
  bool _consentFormDeferred = false;

  /// Affiche le formulaire UMP reporté par [initialize]. Sans effet s'il n'a
  /// pas été reporté ou s'il a déjà été proposé.
  Future<void> showDeferredConsentForm() async {
    if (!_configuredForPlatform) return;
    await (_initFuture ?? Future<void>.value());
    if (!_consentFormDeferred) return;
    _consentFormDeferred = false;
    try {
      final info = ConsentInformation.instance;
      if (await info.isConsentFormAvailable()) {
        await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
      }
      _canRequestAds = await info.canRequestAds();
      if (_canRequestAds) {
        _loadRewarded();
        _loadAppOpen();
      }
    } catch (_) {
      _canRequestAds = false;
    }
  }

  Future<void> _initialize({required bool deferConsentForm}) async {
    if (!_configuredForPlatform) {
      _canRequestAds = false;
      return;
    }
    if (_initializing) return;
    _initializing = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _firstLaunch = !(prefs.getBool('admob_first_launch_seen') ?? false);
      if (_firstLaunch) {
        // Mark the process as seen before any asynchronous ad work. A first
        // launch must never become eligible later in the same cold start.
        await prefs.setBool('admob_first_launch_seen', true);
      }
      await MobileAds.instance.initialize();
      final info = ConsentInformation.instance;
      final completer = Completer<void>();
      info.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () async {
          try {
            if (deferConsentForm) {
              _consentFormDeferred = true;
            } else if (await info.isConsentFormAvailable()) {
              await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
            }
            _canRequestAds = await info.canRequestAds();
          } catch (_) {
            _canRequestAds = false;
          }
          if (!completer.isCompleted) completer.complete();
        },
        (_) {
          _canRequestAds = false;
          if (!completer.isCompleted) completer.complete();
        },
      );
      await completer.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () {},
      );
      if (_canRequestAds) {
        _loadRewarded();
        _loadAppOpen();
      }
    } catch (_) {
      _canRequestAds = false;
    } finally {
      _initializing = false;
    }
  }

  void _loadRewarded() {
    if (!_canRequestAds || _rewarded != null) return;
    RewardedAd.load(
      adUnitId: rewardedUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => _rewarded = ad,
        onAdFailedToLoad: (_) => _rewarded = null,
      ),
    );
  }

  /// Retourne true uniquement si une publicité a été présentée et que le SDK
  /// a émis le callback de récompense. Une fermeture anticipée ne récompense pas.
  Future<bool> showRewarded({
    required Future<void> Function() onReward,
    ServerSideVerificationOptions? ssvOptions,
  }) async {
    if (!_configuredForPlatform || !_canRequestAds || _rewarded == null) {
      return false;
    }
    final last = _lastRewardedAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 8)) {
      return false;
    }
    final ad = _rewarded!;
    _rewarded = null;
    _rewardedShowing = true;
    var rewarded = false;
    final done = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _rewardedShowing = false;
        if (!done.isCompleted) done.complete(rewarded);
        _loadRewarded();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _rewardedShowing = false;
        if (!done.isCompleted) done.complete(false);
        _loadRewarded();
      },
    );
    try {
      if (ssvOptions != null) {
        await ad.setServerSideOptions(ssvOptions);
      }
      await ad.show(
        onUserEarnedReward: (_, ignoredReward) async {
          rewarded = true;
          _lastRewardedAt = DateTime.now();
          await onReward();
        },
      );
    } catch (_) {
      _rewardedShowing = false;
      if (!done.isCompleted) done.complete(false);
      _loadRewarded();
    }
    return done.future;
  }

  void _loadAppOpen() {
    if (!_canRequestAds || appOpenUnitId.isEmpty || _appOpen != null) return;
    AppOpenAd.load(
      adUnitId: appOpenUnitId,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) => _appOpen = ad,
        onAdFailedToLoad: (_) => _appOpen = null,
      ),
    );
  }

  Future<void> showAppOpenIfEligible({
    required bool isFree,
    required bool authenticated,
    required bool onboardingComplete,
    required bool blocked,
  }) async {
    if (!_configuredForPlatform) return;
    if (!appOpenEligibility(
      canRequestAds: _canRequestAds,
      rewardedShowing: _rewardedShowing,
      isFree: isFree,
      authenticated: authenticated,
      onboardingComplete: onboardingComplete,
      blocked: blocked,
      firstLaunch: _firstLaunch,
      protectedExperienceActive: protectedExperienceActive,
    )) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now();
    final stamp = '${today.year}-${today.month}-${today.day}';
    if (prefs.getString('last_app_open_ad_date') == stamp) return;
    final ad = _appOpen;
    if (ad == null) {
      _loadAppOpen();
      return;
    }
    _appOpen = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) async {
        await prefs.setString('last_app_open_ad_date', stamp);
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadAppOpen();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _loadAppOpen();
      },
    );
    try {
      await ad.show();
    } catch (_) {
      _appOpen = null;
      _loadAppOpen();
    }
  }

  void dispose() {
    _rewarded?.dispose();
    _appOpen?.dispose();
    _rewarded = null;
    _appOpen = null;
  }
}
