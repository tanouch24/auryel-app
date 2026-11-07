import '../../analytics/journey.dart';

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../analytics/first_party_analytics.dart';
import '../../data/consultation_intro.dart';
import '../../data/content_repository.dart';
import '../../data/quiz_answers_sync.dart';
import '../../data/wake_alarm_prefs.dart';
import '../../notifications/notification_coordinator.dart';
import '../../notifications/notification_service.dart';
import '../../services/wake_alarm_channel.dart';
import '../../services/wake_alarm_scheduler.dart';
import '../../state/auryel_state.dart';
import '../../state/auth_controller.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/advisors_carousel.dart';
import '../../widgets/main_nav_shell.dart';
import '../../widgets/quiz_widgets.dart';
import '../../widgets/widget_install_prompt.dart';
import '../ai_consent_screen.dart';
import '../wake_settings_screen.dart';
import 'meta_consent_onboarding_screen.dart';
import 'notification_onboarding_screen.dart';

/// Activations après la création du compte (22/10/2026), une par écran,
/// toujours avec « Plus tard » : notifications, widget, Réveil en douceur,
/// offres et cadeaux. Puis la 1re discussion s'ouvre sur le sujet choisi.
///
/// Plateformes : web -> ni widget, ni Réveil, ni demande de notifications
/// (la page web d'installation reste celle d'aujourd'hui) ; Réveil :
/// Android seulement ; offres : compte connecté seulement.
enum ActivationStep { notifications, widget, wake, offers }

class OnboardingActivationScreen extends StatefulWidget {
  const OnboardingActivationScreen({
    super.key,
    required this.advisor,
    this.portraitVariantId,
    this.steps,
    this.notificationsOverride,
    this.wakeChannel,
    this.canPinOverride,
    this.onFinished,
  });

  final AdvisorInfo advisor;
  final String? portraitVariantId;

  /// Tests / captures : étapes imposées (sinon calculées selon l'appareil).
  final List<ActivationStep>? steps;
  final AuryelNotificationService? notificationsOverride;
  final WakeAlarmChannel? wakeChannel;
  final bool? canPinOverride;

  /// Tests : remplace l'ouverture de la discussion.
  final VoidCallback? onFinished;

  @override
  State<OnboardingActivationScreen> createState() =>
      _OnboardingActivationScreenState();
}

class _OnboardingActivationScreenState
    extends State<OnboardingActivationScreen> {
  @override
  void initState() {
    super.initState();
    Journey.step('activation', 28);
  }

  List<ActivationStep>? _steps;
  int _index = 0;
  bool _busy = false;
  bool _canPin = false;
  bool _started = false;

  /// Réveil : heure choisie (créneaux de 15 min, 05:00 -> 10:30).
  static final List<(int, int)> _times = [
    for (var m = 5 * 60; m <= 10 * 60 + 30; m += 15) (m ~/ 60, m % 60),
  ];
  late final FixedExtentScrollController _wheel = FixedExtentScrollController(
    initialItem: _times.indexOf((7, 0)),
  );
  int _timeIndex = _times.indexOf((7, 0));

  AuryelNotificationService? get _notifications =>
      widget.notificationsOverride ??
      NotificationScope.maybeOf(context)?.service;

  bool get _isFemale =>
      ConsultationIntroStore.isFemaleGuide(widget.advisor.guideKey);

  String get _name => widget.advisor.name;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_init());
  }

  Future<void> _init() async {
    final auth = AuthScope.maybeOf(context);
    final state = AuryelStateScope.of(context);
    // Mémoire du guide : réponses du quiz envoyées dès que le compte existe.
    if (auth != null) {
      unawaited(
        QuizAnswersSync.sendIfNeeded(
          answers: state.quizAnswers,
          send: auth.sendOnboardingAnswers,
        ),
      );
    }
    final forced = widget.steps;
    _canPin = widget.canPinOverride ?? await WidgetInstallPrompt.canPinWidget();
    if (forced != null) {
      if (mounted) setState(() => _steps = forced);
      return;
    }
    final steps = <ActivationStep>[];
    if (!kIsWeb) {
      final service = _notifications;
      var status = NotificationPermissionStatus.unavailable;
      try {
        if (service != null) status = await service.permissionStatus();
      } catch (_) {}
      if (status == NotificationPermissionStatus.notDetermined) {
        steps.add(ActivationStep.notifications);
      }
      steps.add(ActivationStep.widget);
      if (defaultTargetPlatform == TargetPlatform.android) {
        steps.add(ActivationStep.wake);
      }
    }
    if (auth != null && auth.isSignedIn && auth.rewardsApi != null) {
      steps.add(ActivationStep.offers);
    }
    if (!mounted) return;
    if (steps.isEmpty) {
      _finish();
      return;
    }
    setState(() => _steps = steps);
  }

  @override
  void dispose() {
    _wheel.dispose();
    super.dispose();
  }

  void _log(String event, [Map<String, dynamic> props = const {}]) {
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)
              ?.log(event, properties: props) ??
          Future<void>.value(),
    );
  }

  bool _finishing = false;

  void _next() {
    final steps = _steps;
    if (!mounted || steps == null) return;
    if (_index >= steps.length - 1) {
      _finish();
      return;
    }
    setState(() {
      _index++;
      _busy = false;
    });
  }

  /// Fin : la 1re discussion s'ouvre directement sur le sujet choisi.
  ///
  /// Avant elle, l'accord à la mesure Meta : le parcours par quiz ne passe
  /// plus par la fin de `AccountCreationScreen`, la question n'était donc
  /// jamais posée à une nouvelle inscription (rien ne partait chez Meta).
  Future<void> _finish() async {
    if (!mounted || _finishing) return;
    _finishing = true;
    await MetaConsentOnboardingScreen.maybeShowOnce(context, afterSignup: true);
    if (!mounted) return;
    final done = widget.onFinished;
    if (done != null) {
      done();
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => AiConsentGate(
          child: MainNavShell(
            initialTabIndex: kTabConsultation,
            initialConsultationAdvisorId: widget.advisor.guideKey,
            initialConsultationPortraitVariantId: widget.portraitVariantId,
            initialConsultationOnboardingEntry: true,
          ),
        ),
      ),
      (route) => false,
    );
  }

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------

  Future<void> _markNotificationStepShown() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(NotificationOnboardingScreen.shownPrefsKey, true);
    } catch (_) {}
  }

  Future<void> _enableNotifications() async {
    if (_busy) return;
    setState(() => _busy = true);
    final service = _notifications;
    try {
      if (service != null &&
          await service.permissionStatus() ==
              NotificationPermissionStatus.notDetermined) {
        final status = await service.requestPermission();
        _log('onboarding_notifications', {'status': status.name});
      }
    } catch (_) {}
    await _markNotificationStepShown();
    _next();
  }

  Future<void> _skipNotifications() async {
    await _markNotificationStepShown();
    _log('onboarding_notifications', {'status': 'later'});
    _next();
  }

  Future<void> _addWidget() async {
    if (_busy) return;
    setState(() => _busy = true);
    await WidgetInstallPrompt.markShown();
    if (_canPin) await WidgetInstallPrompt.requestPin();
    _log('onboarding_widget', {'pin': _canPin});
    _next();
  }

  Future<void> _skipWidget() async {
    await WidgetInstallPrompt.markShown();
    _log('onboarding_widget', {'pin': 'later'});
    _next();
  }

  Future<void> _enableWake() async {
    if (_busy) return;
    setState(() => _busy = true);
    final (hour, minute) = _times[_timeIndex];
    final channel = widget.wakeChannel ?? MethodChannelWakeAlarm();
    final store = WakeAlarmPrefsStore();
    final current = await store.load();
    final chosen = current.copyWith(hour: hour, minute: minute);
    var ready = true;
    try {
      if (!kIsWeb && Platform.isAndroid) {
        final notif = await Permission.notification.request();
        ready = notif.isGranted;
      }
      ready =
          ready &&
          await channel.canScheduleExactAlarms() &&
          await channel.canUseFullScreenIntent();
    } catch (_) {
      ready = false;
    }
    if (!mounted) return;
    if (ready) {
      final plan = await WakeAlarmScheduler.plan(
        chosen.copyWith(enabled: true),
        repository: ContentScope.maybeOf(context),
      );
      final scheduled = await WakeAlarmScheduler.commit(
        plan,
        channel: channel,
        store: store,
      );
      _log('onboarding_wake', {'scheduled': scheduled});
    } else {
      // Autorisation système à donner : l'heure choisie est gardée et l'écran
      // Réveil habituel (avec ses explications) prend le relais.
      await store.save(chosen);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (routeContext) => WakeSettingsScreen(
            returnToOnboarding: true,
            channel: widget.wakeChannel,
            onConfigured: () => Navigator.of(routeContext).maybePop(),
            onSkip: () => Navigator.of(routeContext).maybePop(),
          ),
        ),
      );
      _log('onboarding_wake', {'scheduled': 'settings'});
    }
    _next();
  }

  Future<void> _setOffers(bool enabled) async {
    if (_busy) return;
    setState(() => _busy = true);
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    _log('onboarding_offers', {'enabled': enabled});
    if (auth != null && api != null) {
      // Préférence serveur (« Offres et cadeaux » des notifications) :
      // envoyée en tâche de fond, jamais bloquante.
      unawaited(() async {
        try {
          final token = await auth.currentToken();
          if (token != null && token.isNotEmpty) {
            await api.setOffersPush(token, enabled);
          }
        } catch (_) {}
      }());
    }
    _next();
  }

  // -------------------------------------------------------------------------
  // Construction
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    final step = steps == null || steps.isEmpty ? null : steps[_index];
    return PopScope(
      canPop: false,
      child: QuizShell(
        progress: steps == null ? null : (_index + 1) / steps.length,
        child: step == null
            ? const SizedBox.shrink()
            : AnimatedSwitcher(
                duration: const Duration(milliseconds: 380),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0.05, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey(step),
                  child: switch (step) {
                    ActivationStep.notifications => _notificationsPage(),
                    ActivationStep.widget => _widgetPage(),
                    ActivationStep.wake => _wakePage(),
                    ActivationStep.offers => _offersPage(),
                  },
                ),
              ),
      ),
    );
  }

  Widget _notificationsPage() {
    final pronoun = _isFemale ? 'elle' : 'il';
    return QuizPage(
      centered: true,
      ctaKey: const Key('activation-notifications-enable'),
      ctaLabel: _busy ? 'Un instant…' : 'Activer les notifications',
      ctaEnabled: !_busy,
      onCta: _enableNotifications,
      secondaryKey: const Key('activation-later'),
      secondaryLabel: 'Plus tard',
      onSecondary: _busy ? null : _skipNotifications,
      child: Column(
        children: [
          const _RingingBell(),
          const SizedBox(height: 22),
          QuizEntrance(index: 1, child: _NotificationPreview(guideName: _name)),
          const SizedBox(height: 26),
          Text(
            '$_name t’écrira chaque matin',
            textAlign: TextAlign.center,
            style: AuryelText.displaySerif(fontSize: 31, height: 1.1),
          ),
          const SizedBox(height: 12),
          Text(
            '$_name t’écrira chaque matin ta pensée du jour, et te '
            'préviendra quand $pronoun a un message pour toi.',
            key: const Key('activation-notifications-text'),
            textAlign: TextAlign.center,
            style: AuryelText.quote(fontSize: 19),
          ),
        ],
      ),
    );
  }

  Widget _widgetPage() {
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    return QuizPage(
      centered: true,
      ctaKey: const Key('activation-widget-add'),
      ctaLabel: _canPin ? 'Ajouter le widget' : 'J’ai compris',
      ctaEnabled: !_busy,
      onCta: _addWidget,
      secondaryKey: const Key('activation-later'),
      secondaryLabel: 'Plus tard',
      onSecondary: _busy ? null : _skipWidget,
      child: Column(
        children: [
          _HomeScreenPreview(guideName: _name),
          const SizedBox(height: 22),
          Text(
            'Ta pensée du jour, sans ouvrir l’app',
            textAlign: TextAlign.center,
            style: AuryelText.displaySerif(fontSize: 29, height: 1.1),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: _GestureStep(
                  number: 1,
                  icon: PhosphorIconsLight.handTap,
                  label: 'Appui long sur ton écran d’accueil',
                ),
              ),
              Expanded(
                child: _GestureStep(
                  number: 2,
                  icon: ios
                      ? PhosphorIconsLight.plus
                      : PhosphorIconsLight.squaresFour,
                  label: ios ? 'Touche « + »' : 'Touche « Widgets »',
                ),
              ),
              const Expanded(
                child: _GestureStep(
                  number: 3,
                  icon: PhosphorIconsLight.sparkle,
                  label: 'Choisis Auryel',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _wakePage() {
    final (h, m) = _times[_timeIndex];
    final label =
        '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    return QuizPage(
      centered: true,
      overline: 'RÉVEIL EN DOUCEUR',
      title: 'Veux-tu que $_name te réveille ?',
      subtitle: 'Une sonnerie douce, puis ta pensée du jour.',
      ctaKey: const Key('activation-wake-enable'),
      ctaLabel: _busy ? 'Un instant…' : 'Me réveiller à $label',
      ctaEnabled: !_busy,
      onCta: _enableWake,
      secondaryKey: const Key('activation-later'),
      secondaryLabel: 'Plus tard',
      onSecondary: _busy
          ? null
          : () {
              _log('onboarding_wake', {'scheduled': 'later'});
              _next();
            },
      child: SizedBox(
        height: 232,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              height: 64,
              margin: const EdgeInsets.symmetric(horizontal: 36),
              decoration: BoxDecoration(
                color: AuryelColors.gold.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AuryelColors.hairlineGold),
              ),
            ),
            ListWheelScrollView.useDelegate(
              key: const Key('activation-wake-wheel'),
              controller: _wheel,
              itemExtent: 64,
              diameterRatio: 1.7,
              perspective: 0.004,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (i) => setState(() => _timeIndex = i),
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: _times.length,
                builder: (context, i) {
                  final (hh, mm) = _times[i];
                  final selected = i == _timeIndex;
                  return Center(
                    child: Text(
                      '${hh.toString().padLeft(2, '0')}:'
                      '${mm.toString().padLeft(2, '0')}',
                      style: AuryelText.displaySerif(
                        fontSize: selected ? 44 : 32,
                        weight: selected ? 600 : 400,
                        color: selected
                            ? AuryelColors.goldLight
                            : AuryelColors.textMuted,
                      ).copyWith(fontFeatures: _liningFigures),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _offersPage() {
    return QuizPage(
      centered: true,
      ctaKey: const Key('activation-offers-yes'),
      ctaLabel: 'Oui, avec plaisir',
      ctaEnabled: !_busy,
      onCta: () => _setOffers(true),
      secondaryKey: const Key('activation-offers-no'),
      secondaryLabel: 'Non merci',
      onSecondary: _busy ? null : () => _setOffers(false),
      child: Column(
        children: [
          const QuizEntrance(
            child: QuizMedallion(
              size: 128,
              child: PhosphorIcon(
                PhosphorIconsLight.gift,
                size: 54,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Recevoir les surprises et cadeaux de $_name ?',
            textAlign: TextAlign.center,
            style: AuryelText.displaySerif(fontSize: 31, height: 1.1),
          ),
          const SizedBox(height: 12),
          Text(
            'Une question offerte, des minutes en cadeau, des offres '
            'réservées. Tu pourras changer d’avis dans ton Profil.',
            textAlign: TextAlign.center,
            style: AuryelText.quote(fontSize: 19),
          ),
        ],
      ),
    );
  }
}

/// Chiffres alignés (Cormorant a des chiffres « elzéviriens » par défaut).
const List<FontFeature> _liningFigures = [
  FontFeature.liningFigures(),
  FontFeature.tabularFigures(),
];

/// Cloche qui tinte deux fois à l'arrivée (animation finie).
class _RingingBell extends StatelessWidget {
  const _RingingBell();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1400),
      builder: (context, t, child) {
        final damp = 1 - t;
        final angle = math.sin(t * math.pi * 8) * 0.28 * damp;
        return Transform.rotate(
          angle: angle,
          alignment: const Alignment(0, -0.6),
          child: child,
        );
      },
      child: const QuizMedallion(
        size: 104,
        child: PhosphorIcon(
          PhosphorIconsLight.bellRinging,
          size: 46,
          color: AuryelColors.goldLight,
        ),
      ),
    );
  }
}

/// Aperçu d'une notification du guide.
class _NotificationPreview extends StatelessWidget {
  const _NotificationPreview({required this.guideName});

  final String guideName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      decoration: BoxDecoration(
        color: AuryelColors.surfaceLight.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.glassBorder),
        boxShadow: [
          BoxShadow(
            color: AuryelColors.backgroundDeep.withValues(alpha: 0.6),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: AuryelColors.goldMetalGradient,
            ),
            child: const Center(
              child: PhosphorIcon(
                PhosphorIconsFill.sparkle,
                size: 18,
                color: AuryelColors.backgroundDeep,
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
                    Expanded(
                      child: Text(
                        guideName,
                        style: AuryelText.body(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AuryelColors.textCream,
                        ),
                      ),
                    ),
                    Text(
                      '8:30',
                      style: AuryelText.body(
                        fontSize: 11.5,
                        color: AuryelColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'Ta pensée du jour est arrivée. J’ai pensé à toi ce matin.',
                  style: AuryelText.body(
                    fontSize: 13,
                    height: 1.35,
                    color: AuryelColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Écran d'accueil miniature : un doigt appuie, le widget Auryel apparaît.
class _HomeScreenPreview extends StatefulWidget {
  const _HomeScreenPreview({required this.guideName});

  final String guideName;

  @override
  State<_HomeScreenPreview> createState() => _HomeScreenPreviewState();
}

class _HomeScreenPreviewState extends State<_HomeScreenPreview>
    with SingleTickerProviderStateMixin {
  static const _loops = 2;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  int _played = 0;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && ++_played < _loops) {
        _c.forward(from: 0);
      }
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const w = 196.0;
    const h = 236.0;
    return Container(
      width: w,
      height: h,
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AuryelColors.haloViolet.withValues(alpha: 0.55),
            AuryelColors.backgroundMid,
          ],
        ),
        border: Border.all(color: AuryelColors.hairlineGold, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AuryelColors.haloViolet.withValues(alpha: 0.5),
            blurRadius: 40,
          ),
        ],
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          // 0 -> 0.3 : appui long ; 0.3 -> 0.6 : le widget se pose.
          final press = (t / 0.3).clamp(0.0, 1.0);
          final pose = Curves.easeOutBack.transform(
            ((t - 0.3) / 0.3).clamp(0.0, 1.0),
          );
          final showFinger = t < 0.42;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                children: [
                  // Emplacement du widget (4 colonnes).
                  SizedBox(
                    height: 86,
                    child: Opacity(
                      opacity: pose.clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: 0.8 + 0.2 * pose,
                        child: _MiniWidget(guideName: widget.guideName),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (var r = 0; r < 2; r++) ...[
                    if (r > 0) const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var c = 0; c < 4; c++)
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AuryelColors.textCream.withValues(
                                alpha: 0.08 + 0.02 * ((r + c) % 3),
                              ),
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
              if (showFinger)
                Positioned(
                  left: 60,
                  top: 26,
                  child: Opacity(
                    opacity: (1 - ((t - 0.3) / 0.12).clamp(0.0, 1.0)),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AuryelColors.goldLight.withValues(
                          alpha: 0.12 + 0.18 * press,
                        ),
                        border: Border.all(
                          color: AuryelColors.goldLight.withValues(
                            alpha: 0.4 + 0.4 * press,
                          ),
                          width: 1.4,
                        ),
                      ),
                      child: Center(
                        child: Transform.scale(
                          scale: 1 - 0.15 * press,
                          child: const PhosphorIcon(
                            PhosphorIconsLight.handTap,
                            size: 22,
                            color: AuryelColors.goldLight,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MiniWidget extends StatelessWidget {
  const _MiniWidget({required this.guideName});

  final String guideName;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AuryelColors.haloViolet, AuryelColors.backgroundDeep],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'PENSÉE DU JOUR',
            style: AuryelText.body(
              fontSize: 7.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
              color: AuryelColors.goldLight,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Ce qui doit venir trouve toujours son chemin.',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AuryelText.displaySerif(
              fontSize: 12.5,
              height: 1.15,
              color: AuryelColors.textCream,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            guideName,
            style: AuryelText.body(fontSize: 8, color: AuryelColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _GestureStep extends StatelessWidget {
  const _GestureStep({
    required this.number,
    required this.icon,
    required this.label,
  });

  final int number;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return QuizEntrance(
      index: number,
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AuryelColors.glassSurface,
              border: Border.all(color: AuryelColors.hairlineGold),
            ),
            child: Center(
              child: PhosphorIcon(
                icon,
                size: 21,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$number',
            style: AuryelText.displaySerif(
              fontSize: 17,
              weight: 600,
              color: AuryelColors.goldLight,
            ).copyWith(fontFeatures: _liningFigures),
          ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 12.5,
                height: 1.3,
                color: AuryelColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
