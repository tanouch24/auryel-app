import '../../analytics/journey.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../analytics/first_party_analytics.dart';
import '../../data/advisor_audio.dart';
import '../../data/portrait_variant.dart';
import '../../notifications/notification_coordinator.dart';
import '../../notifications/notification_service.dart';
import '../../state/auryel_state.dart';
import '../../state/auth_controller.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/advisors_carousel.dart';
import '../../widgets/gold_button.dart';
import '../../widgets/main_nav_shell.dart';
import '../../widgets/premium_decor.dart';
import '../ai_consent_screen.dart';
import '../../config/app_mode.dart';

/// Fiche du guide — présentée UNE fois, juste après la création du compte.
///
/// Le guide se présente lui-même (vocal lancé avec le son, coupable), puis
/// deux choix : démarrer les minutes offertes avec lui, ou découvrir l'app.
/// L'onboarding est clos dès l'ouverture : les deux chemins mènent à l'app.
class GuideWelcomeScreen extends StatefulWidget {
  const GuideWelcomeScreen({
    super.key,
    required this.advisor,
    this.portraitVariantId,
    this.audioOverride,
    this.notificationsOverride,
  });

  final AdvisorInfo advisor;
  final String? portraitVariantId;

  /// Test uniquement.
  final AdvisorAudio? audioOverride;
  final AuryelNotificationService? notificationsOverride;

  @override
  State<GuideWelcomeScreen> createState() => _GuideWelcomeScreenState();
}

class _GuideWelcomeScreenState extends State<GuideWelcomeScreen> {
  @override
  void initState() {
    super.initState();
    Journey.step('accueil_guide', 25);
  }

  late final AdvisorAudio _audio =
      widget.audioOverride ?? AudioPlayersAdvisorAudio();
  bool _soundOn = true;
  bool _leaving = false;
  NotificationPermissionStatus? _notifStatus;
  bool _started = false;

  AuryelNotificationService? get _notifications =>
      widget.notificationsOverride ??
      NotificationScope.maybeOf(context)?.service;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final state = AuryelStateScope.of(context);
    final auth = AuthScope.maybeOf(context);
    unawaited(state.completeOnboarding(userId: auth?.account?.userId));
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        'guide_welcome_opened',
        properties: {'advisor_id': widget.advisor.guideKey},
      ),
    );
    if (widget.advisor.voicePath.isNotEmpty) {
      unawaited(_audio.play(widget.advisor.voicePath));
    }
    unawaited(_readNotificationStatus());
  }

  Future<void> _readNotificationStatus() async {
    final service = _notifications;
    if (service == null) return;
    try {
      final status = await service.permissionStatus();
      if (mounted) setState(() => _notifStatus = status);
    } catch (_) {
      /* jamais bloquant */
    }
  }

  Future<void> _enableNotifications() async {
    final service = _notifications;
    if (service == null) return;
    try {
      final status = await service.requestPermission();
      if (mounted) setState(() => _notifStatus = status);
    } catch (_) {
      /* jamais bloquant */
    }
  }

  void _toggleSound() {
    setState(() => _soundOn = !_soundOn);
    if (_soundOn && widget.advisor.voicePath.isNotEmpty) {
      unawaited(_audio.play(widget.advisor.voicePath));
    } else {
      unawaited(_audio.stop());
    }
  }

  void _leave({required bool startConsultation}) {
    if (_leaving) return;
    _leaving = true;
    unawaited(_audio.stop());
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        startConsultation
            ? 'guide_welcome_start_consultation'
            : 'guide_welcome_discover',
        properties: {'advisor_id': widget.advisor.guideKey},
      ),
    );
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => AiConsentGate(
          child: startConsultation
              ? MainNavShell(
                  initialTabIndex: kTabConsultation,
                  initialConsultationAdvisorId: widget.advisor.guideKey,
                  initialConsultationPortraitVariantId:
                      widget.portraitVariantId,
                  initialConsultationOnboardingEntry: true,
                  initialConsultationPlayIntroAudio: false,
                )
              : const MainNavShell(),
        ),
      ),
      (route) => false,
    );
  }

  @override
  void dispose() {
    unawaited(_audio.stop());
    _audio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final advisor = widget.advisor;
    final variant = portraitVariantFor(
      advisor.guideKey,
      widget.portraitVariantId,
    );
    final compact = MediaQuery.sizeOf(context).height < 700;
    final notifGranted =
        _notifStatus == NotificationPermissionStatus.authorized;

    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: AuryelColors.backgroundGradient,
        ),
        child: Stack(
          children: [
            const Positioned.fill(child: NightSkyBackground()),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(26, 8, 26, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: Alignment.centerRight,
                              child: IconButton(
                                key: const ValueKey('guide-welcome-sound'),
                                tooltip: _soundOn
                                    ? 'Couper le son'
                                    : 'Remettre le son',
                                onPressed: _toggleSound,
                                icon: PhosphorIcon(
                                  _soundOn
                                      ? PhosphorIconsRegular.speakerHigh
                                      : PhosphorIconsRegular.speakerSlash,
                                  color: AuryelColors.goldLight,
                                  size: 22,
                                ),
                              ),
                            ),
                            const Spacer(),
                            if (variant != null)
                              Center(
                                child: GuideArch(
                                  portraitAsset: variant.assetPath,
                                  maxWidth: compact ? 170 : 220,
                                ),
                              ),
                            SizedBox(height: compact ? 16 : 22),
                            Text(
                              advisor.specialty,
                              textAlign: TextAlign.center,
                              style: AuryelText.body(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 2.4,
                                color: AuryelColors.goldLight,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              advisor.name,
                              textAlign: TextAlign.center,
                              style: AuryelText.guideName(),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              coachText('Ton guide personnel'),
                              textAlign: TextAlign.center,
                              style: AuryelText.bodySecondary(),
                            ),
                            const SizedBox(height: 14),
                            const StarOrnament(),
                            const SizedBox(height: 14),
                            Text(
                              advisor.tagline,
                              textAlign: TextAlign.center,
                              style: AuryelText.quote(fontSize: 18),
                            ),
                            const Spacer(),
                            const SizedBox(height: 22),
                            AuryelGoldButton(
                              key: const ValueKey('guide-welcome-start'),
                              label: 'Poser ma première question',
                              onTap: () => _leave(startConsultation: true),
                            ),
                            const SizedBox(height: 6),
                            TextButton(
                              key: const ValueKey('guide-welcome-discover'),
                              onPressed: () => _leave(startConsultation: false),
                              child: Text(
                                'Découvrir Auryel',
                                style:
                                    AuryelText.body(
                                      fontSize: 15,
                                      color: AuryelColors.textCream,
                                    ).copyWith(
                                      decoration: TextDecoration.underline,
                                      decorationColor: AuryelColors.textCream,
                                    ),
                              ),
                            ),
                            if (_notifStatus ==
                                    NotificationPermissionStatus
                                        .notDetermined ||
                                notifGranted) ...[
                              const SizedBox(height: 4),
                              _NotificationLine(
                                guideName: advisor.name,
                                granted: notifGranted,
                                onEnable: _enableNotifications,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationLine extends StatelessWidget {
  const _NotificationLine({
    required this.guideName,
    required this.granted,
    required this.onEnable,
  });

  final String guideName;
  final bool granted;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final style = AuryelText.body(fontSize: 13, color: AuryelColors.textMuted);
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PhosphorIcon(
          granted ? PhosphorIconsRegular.check : PhosphorIconsRegular.bell,
          size: 15,
          color: AuryelColors.goldLight,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            granted
                ? '$guideName t’écrira chaque matin'
                : 'Recevoir les messages de $guideName chaque matin',
            style: granted
                ? style
                : style.copyWith(color: AuryelColors.goldLight),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
    return Center(
      child: granted
          ? Padding(padding: const EdgeInsets.all(8), child: content)
          : TextButton(
              key: const ValueKey('guide-welcome-notifications'),
              onPressed: onEnable,
              child: content,
            ),
    );
  }
}
