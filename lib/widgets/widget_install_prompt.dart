import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/moon_phase.dart';
import '../data/thought_widget_sync.dart';
import '../theme/auryel_theme.dart';
import 'gold_button.dart';
import 'lune_dessinee.dart';
import '../config/app_mode.dart';

/// Proposition d'ajouter le widget « Pensée du jour » (11/10/2026) : une fois
/// après l'onboarding, et à la demande depuis le Profil. Sur Android 8+, le
/// lanceur pose le widget en un appui ; sinon, on explique la marche à suivre.
class WidgetInstallPrompt extends StatelessWidget {
  const WidgetInstallPrompt({super.key, required this.canPin, this.guideName});

  final bool canPin;
  final String? guideName;

  static const String _prefsKey = 'widget_prompt_shown';

  /// L'onboarding (étape « Widget ») a déjà fait la proposition : la fenêtre
  /// ne sera plus proposée automatiquement.
  static Future<void> markShown() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsKey, true);
    } catch (_) {}
  }

  /// Le lanceur sait-il poser le widget en un appui (Android 8+) ?
  static Future<bool> canPinWidget() async {
    if (kIsWeb) return false;
    try {
      return await HomeWidget.isRequestPinWidgetSupported() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Demande au lanceur de poser le widget (Android). Jamais d'exception.
  static Future<void> requestPin() async {
    try {
      await HomeWidget.requestPinWidget(
        qualifiedAndroidName: ThoughtWidgetSync.qualifiedAndroidName,
      );
    } catch (_) {}
  }

  /// Proposition unique après l'onboarding. `true` si la fenêtre s'est
  /// affichée.
  static Future<bool> maybeShowOnce(
    BuildContext context, {
    String? guideName,
  }) async {
    // Web : pas de widget d'écran d'accueil.
    if (kIsWeb) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_prefsKey) ?? false) return false;
      if (!context.mounted) return false;
      await prefs.setBool(_prefsKey, true);
      if (!context.mounted) return false;
      await show(context, guideName: guideName);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Ouvre la fenêtre (aussi depuis le Profil).
  static Future<void> show(BuildContext context, {String? guideName}) async {
    if (kIsWeb) return;
    var canPin = false;
    try {
      canPin = await HomeWidget.isRequestPinWidgetSupported() ?? false;
    } catch (_) {}
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => WidgetInstallPrompt(canPin: canPin, guideName: guideName),
    );
  }

  Future<void> _pin(BuildContext context) async {
    try {
      await HomeWidget.requestPinWidget(
        qualifiedAndroidName: ThoughtWidgetSync.qualifiedAndroidName,
      );
    } catch (_) {}
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final lune = moonFraction(DateTime.now());
    final guide = (guideName == null || guideName!.isEmpty)
        ? 'Auryel'
        : guideName!;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
      decoration: const BoxDecoration(
        color: AuryelColors.backgroundMid,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AuryelColors.hairlineGold)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AuryelColors.glassBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Ta pensée du jour, sans ouvrir l’app',
              textAlign: TextAlign.center,
              style: AuryelText.displaySerif(
                fontSize: 26,
                color: AuryelColors.goldLight,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              coachText(
                'Ajoute le widget Auryel sur ton écran d’accueil : chaque matin, '
                'la phrase de $guide, la lune et ta série de jours.',
              ),
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 13.5,
                height: 1.45,
                color: AuryelColors.textSecondary,
              ),
            ),
            const SizedBox(height: 18),
            // Aperçu fidèle du widget Android.
            Container(
              key: const Key('widget-preview'),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF1B1238), AuryelColors.backgroundDeep],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AuryelColors.hairlineGold),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'PENSÉE DU JOUR',
                          style: AuryelText.body(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2,
                            color: AuryelColors.goldLight,
                          ),
                        ),
                      ),
                      LuneDessinee(fraction: lune, taille: 16),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Le bon chemin n’est pas toujours celui qui fait le moins peur.',
                    style: AuryelText.displaySerif(
                      fontSize: 18,
                      color: AuryelColors.textCream,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    guide,
                    style: AuryelText.body(
                      fontSize: 11,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (canPin)
              AuryelGoldButton(
                key: const Key('widget-pin'),
                label: 'Ajouter à mon écran d’accueil',
                onTap: () => _pin(context),
              )
            else
              Text(
                defaultTargetPlatform == TargetPlatform.iOS
                    ? 'Appui long sur ton écran d’accueil → « + » en haut → '
                          'cherche Auryel.'
                    : 'Appui long sur ton écran d’accueil → Widgets → Auryel.',
                key: const Key('widget-howto'),
                textAlign: TextAlign.center,
                style: AuryelText.body(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.textCream,
                ),
              ),
            TextButton(
              key: const Key('widget-later'),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Plus tard',
                style: AuryelText.body(color: AuryelColors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
