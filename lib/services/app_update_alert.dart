import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import '../widgets/icones_gravees.dart';
import '../config/app_mode.dart';

const _lastAnnouncedBuildKey = 'auryel_last_announced_build_v1';

/// Nouveautés affichées après une mise à jour : à réécrire à chaque version.
List<String> get kWhatsNew => [
  pourIphone(
    'Ton ciel du jour et ta série de jours, en haut de l’accueil',
    'Ta série de jours, en haut de l’accueil',
  ),
  if (tirageVisible('horoscope'))
    'Ton horoscope dans le widget de l’écran d’accueil',
  coachText('Ton guide se souvient de ce qu’il t’a annoncé'),
  'Une app plus belle, sans aucune publicité',
];

class AppUpdateAlertService {
  AppUpdateAlertService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('auryel/wake_alarm');

  final MethodChannel _channel;

  Future<String?> currentBuild() async {
    try {
      final value = await _channel.invokeMethod<String>('getAppVersion');
      final build = value?.trim();
      return build == null || build.isEmpty ? null : build;
    } catch (_) {
      return null;
    }
  }

  /// Returns true only for a build that was previously seen and differs from
  /// the last build announced. First install is deliberately silent.
  static Future<bool> claimUpdate({
    required SharedPreferences preferences,
    required String build,
  }) async {
    final normalized = build.trim();
    if (normalized.isEmpty) return false;
    final previous = preferences.getString(_lastAnnouncedBuildKey);
    if (previous == null) {
      await preferences.setString(_lastAnnouncedBuildKey, normalized);
      return false;
    }
    if (previous == normalized) return false;
    final persisted = await preferences.setString(
      _lastAnnouncedBuildKey,
      normalized,
    );
    return persisted;
  }

  /// Affiche la fenêtre « mis à jour » si besoin. Renvoie `true` si elle a
  /// été montrée (l'appelant évite alors d'empiler une autre fenêtre).
  Future<bool> showIfNeeded(BuildContext context) async {
    try {
      final build = await currentBuild();
      if (build == null || !context.mounted) return false;
      final preferences = await SharedPreferences.getInstance();
      final previous = preferences.getString(_lastAnnouncedBuildKey);
      if (previous == null) {
        await preferences.setString(_lastAnnouncedBuildKey, build);
        return false;
      }
      if (previous == build) return false;
      if (!await preferences.setString(_lastAnnouncedBuildKey, build) ||
          !context.mounted) {
        return false;
      }
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: 0.7),
        builder: (dialogContext) => const AppUpdateDialog(),
      );
      return true;
    } catch (_) {
      // Le stockage ou le canal peuvent être indisponibles : le démarrage
      // reste totalement utilisable.
      return false;
    }
  }
}

/// Fenêtre « Auryel a été mis à jour », au style premium.
class AppUpdateDialog extends StatelessWidget {
  const AppUpdateDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const Key('app-update-dialog'),
      backgroundColor: AuryelColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AuryelColors.hairlineGold),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'AURYEL · NOUVELLE VERSION',
              style: AuryelText.overline(color: AuryelColors.goldLight)
                  .copyWith(fontSize: 10, letterSpacing: 2.6),
            ),
            const SizedBox(height: 6),
            Text(
              'Auryel a été mis à jour',
              style: AuryelText.displaySerif(fontSize: 28, height: 1.1),
            ),
            const SizedBox(height: 14),
            const StarOrnament(),
            const SizedBox(height: 14),
            for (final item in kWhatsNew)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: IconeGravee(
                        IconeAuryel.etoile,
                        taille: 16,
                        couleur: AuryelColors.goldLight,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item,
                        style: AuryelText.body(fontSize: 14.5, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            AuryelGoldButton(
              label: 'C’est parti',
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
