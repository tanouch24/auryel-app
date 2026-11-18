import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../screens/web_push_screen.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import '../web/web_platform.dart' as web_platform;
import '../web/web_push_logic.dart';
import '../web/web_push_prefs.dart';
import '../config/app_mode.dart';

/// Carte discrète de l'accueil WEB : « Reçois tes messages ». Visible tant
/// qu'Auryel n'est pas installé / les notifications pas activées ; fermable,
/// revient au plus une fois tous les 3 jours ; jamais en détresse.
class WebPushHomeCard extends StatefulWidget {
  const WebPushHomeCard({
    super.key,
    this.envReader,
    this.prefs = const WebPushPrefs(),
    this.clock,
  });

  final WebPushEnv Function()? envReader;
  final WebPushPrefs prefs;
  final DateTime Function()? clock;

  @override
  State<WebPushHomeCard> createState() => _WebPushHomeCardState();
}

class _WebPushHomeCardState extends State<WebPushHomeCard> {
  DateTime? _dismissedAt;
  bool _loaded = false;
  late WebPushStep _step;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _step = webPushStep((widget.envReader ?? web_platform.readWebPushEnv)());
    widget.prefs.dismissedAt().then((d) {
      if (!mounted) return;
      setState(() {
        _dismissedAt = d;
        _loaded = true;
      });
    });
  }

  Future<void> _dismiss() async {
    final now = _now();
    setState(() => _dismissedAt = now);
    await widget.prefs.dismiss(now);
  }

  Future<void> _open() async {
    await openWebPushScreen(context);
    if (!mounted) return;
    setState(() {
      _step = webPushStep((widget.envReader ?? web_platform.readWebPushEnv)());
    });
  }

  @override
  Widget build(BuildContext context) {
    final distress = ConsultationScope.maybeOf(context)?.distress ?? false;
    if (!_loaded ||
        !shouldShowWebPushCard(
          step: _step,
          now: _now(),
          dismissedAt: _dismissedAt,
          distress: distress,
        )) {
      return const SizedBox.shrink();
    }
    final text = _step == WebPushStep.installIos
        ? coachText(
            'Ajoute Auryel à ton écran d’accueil pour recevoir les mots de '
            'ton guide.',
          )
        : coachText(
            'Active tes notifications pour recevoir les mots de ton guide.',
          );
    final radius = BorderRadius.circular(18);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('web-push-home-card'),
          borderRadius: radius,
          onTap: _open,
          child: Ink(
            padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
            decoration: BoxDecoration(
              borderRadius: radius,
              color: AuryelColors.glassSurface,
              border: Border.all(color: AuryelColors.hairlineGold),
            ),
            child: Row(
              children: [
                const PhosphorIcon(
                  PhosphorIconsLight.bellRinging,
                  size: 24,
                  color: AuryelColors.goldLight,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Reçois tes messages',
                        style: AuryelText.body(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AuryelColors.goldLight,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        text,
                        style: AuryelText.body(
                          fontSize: 12.5,
                          height: 1.35,
                          color: AuryelColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('web-push-home-card-close'),
                  tooltip: 'Fermer',
                  onPressed: _dismiss,
                  icon: const PhosphorIcon(
                    PhosphorIconsRegular.x,
                    size: 16,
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
