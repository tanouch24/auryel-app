import '../../analytics/journey.dart';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../notifications/notification_coordinator.dart';
import '../../notifications/notification_service.dart';
import '../../state/auryel_state.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/gold_button.dart';
import '../../widgets/widget_install_prompt.dart';
import '../auryel_experience_screen.dart';
import '../../widgets/premium_decor.dart';
import 'meta_consent_onboarding_screen.dart';
import '../../config/app_mode.dart';

/// Étape 5/6 : demande explicite de permission Push, puis proposition du
/// widget « Pensée du jour » (une fois) et de la mesure publicitaire (une fois). Un refus ne bloque jamais la
/// découverte ni l'entrée dans l'application. `onDone` : écran ouvert
/// par-dessus l'accueil (connexion sur un nouveau téléphone) -> on le ferme
/// au lieu de reconstruire l'accueil.
class NotificationOnboardingScreen extends StatefulWidget {
  const NotificationOnboardingScreen({
    super.key,
    this.serviceOverride,
    this.onDone,
  });

  final AuryelNotificationService? serviceOverride;
  final VoidCallback? onDone;

  /// Repère « écran déjà montré sur cet appareil » : l'accueil ne le
  /// repropose jamais après l'inscription, même si « Plus tard ».
  static const String shownPrefsKey = 'notification_onboarding_shown';

  @override
  State<NotificationOnboardingScreen> createState() =>
      _NotificationOnboardingScreenState();
}

class _NotificationOnboardingScreenState
    extends State<NotificationOnboardingScreen> {
  @override
  void initState() {
    super.initState();
    Journey.step('notifications', 26);
  }

  bool _busy = false;

  AuryelNotificationService? get _service =>
      widget.serviceOverride ?? NotificationScope.maybeOf(context)?.service;

  Future<void> _activate() async {
    final service = _service;
    if (_busy) return;
    setState(() => _busy = true);
    if (service != null) {
      final status = await service.permissionStatus();
      if (status == NotificationPermissionStatus.notDetermined) {
        await service.requestPermission();
      }
    }
    if (!mounted) return;
    await _continue();
  }

  Future<void> _continue() async {
    if (!mounted) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(NotificationOnboardingScreen.shownPrefsKey, true);
    } catch (_) {
      /* jamais bloquant */
    }
    if (!mounted) return;
    // Depuis l'accueil (onDone) : une seule fenêtre par visite, le widget
    // sera proposé un autre jour.
    if (widget.onDone == null) {
      await WidgetInstallPrompt.maybeShowOnce(
        context,
        guideName: context
            .findAncestorWidgetOfExactType<AuryelStateScope>()
            ?.notifier
            ?.selectedAdvisor,
      );
    }
    if (!mounted) return;
    // Fin d'inscription : accord à la mesure publicitaire (une fois).
    await MetaConsentOnboardingScreen.maybeShowOnce(
      context,
      afterSignup: widget.onDone == null,
    );
    if (!mounted) return;
    if (widget.onDone != null) {
      widget.onDone!.call();
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuryelExperienceScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      decoration: const BoxDecoration(
        gradient: AuryelColors.backgroundGradient,
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(),
                  Center(
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AuryelColors.hairlineGold),
                        boxShadow: [
                          BoxShadow(
                            color: AuryelColors.haloViolet.withValues(
                              alpha: 0.6,
                            ),
                            blurRadius: 50,
                          ),
                        ],
                      ),
                      child: const PhosphorIcon(
                        PhosphorIconsLight.bellRinging,
                        size: 40,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    coachText('Reste proche de ton guide'),
                    textAlign: TextAlign.center,
                    style: AuryelText.displaySerif(fontSize: 34, height: 1.1),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    coachText(
                      'Reçois ta pensée du jour, les messages de ton guide '
                      'et tes moments bien-être.',
                    ),
                    textAlign: TextAlign.center,
                    style: AuryelText.quote(fontSize: 19),
                  ),
                  const Spacer(),
                  AuryelGoldButton(
                    label: _busy ? 'Activation…' : 'Activer les notifications',
                    enabled: !_busy,
                    onTap: _activate,
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: _busy ? null : _continue,
                    child: const Text('Plus tard'),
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
