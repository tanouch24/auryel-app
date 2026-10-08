import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../notifications/notification_coordinator.dart';
import '../../notifications/notification_service.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/gold_button.dart';
import '../auryel_experience_screen.dart';
import '../../widgets/premium_decor.dart';

/// Étape 5/6 : demande explicite de permission Push. Un refus ne bloque
/// jamais la découverte ni l'entrée dans l'application.
class NotificationOnboardingScreen extends StatefulWidget {
  const NotificationOnboardingScreen({super.key, this.serviceOverride});

  final AuryelNotificationService? serviceOverride;

  @override
  State<NotificationOnboardingScreen> createState() =>
      _NotificationOnboardingScreenState();
}

class _NotificationOnboardingScreenState
    extends State<NotificationOnboardingScreen> {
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
    _continue();
  }

  void _continue() {
    if (!mounted) return;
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
                    'Reste proche de ton guide',
                    textAlign: TextAlign.center,
                    style: AuryelText.displaySerif(fontSize: 34, height: 1.1),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Reçois ta pensée du jour, les messages de ton guide '
                    'et tes moments bien-être.',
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
