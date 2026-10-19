import 'package:shared_preferences/shared_preferences.dart';

import 'web_push_logic.dart';

/// Invitation à ajouter Auryel à l'écran d'accueil, DITE PAR LE GUIDE dans
/// la discussion (VERSION WEB, iPhone pas encore installé) : après 10 minutes
/// de discussion (temps consommé, ou à défaut 10 min depuis le 1er message
/// de la séance). Rien si on quitte avant. Jamais en détresse, au plus une
/// fois par jour et trois fois en tout. Purement affichée : jamais envoyée
/// au serveur, aucun temps consommé.
const Duration kInstallNudgeAfter = Duration(minutes: 10);
const int kInstallNudgeMaxShows = 3;

/// « Au fait, Léa : pour que je puisse t'écrire demain matin, ajoute Auryel
/// à ton écran d'accueil. C'est rapide : »
String installNudgeText(String? firstName) {
  final name = firstName?.trim() ?? '';
  final who = name.isEmpty ? 'Au fait' : 'Au fait, $name';
  return '$who\u00A0: pour que je puisse t’écrire demain matin, ajoute '
      'Auryel à ton écran d’accueil. C’est rapide\u00A0:';
}

/// Jour civil (local) au format AAAA-MM-JJ.
String nudgeDay(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-'
    '${t.month.toString().padLeft(2, '0')}-'
    '${t.day.toString().padLeft(2, '0')}';

/// Décision pure (testable).
bool shouldShowInstallNudge({
  required WebPushStep step,
  required bool distress,
  required Duration consumed,
  required Duration sinceFirstMessage,
  required int shownCount,
  required String? lastShownDay,
  required DateTime now,
}) {
  if (step != WebPushStep.installIos || distress) return false;
  if (shownCount >= kInstallNudgeMaxShows) return false;
  if (lastShownDay == nudgeDay(now)) return false;
  return consumed >= kInstallNudgeAfter ||
      sinceFirstMessage >= kInstallNudgeAfter;
}

class InstallNudgePrefs {
  const InstallNudgePrefs();

  static const String countKey = 'web_install_nudge_count';
  static const String dayKey = 'web_install_nudge_day';

  Future<(int, String?)> read() async {
    try {
      final p = await SharedPreferences.getInstance();
      return (p.getInt(countKey) ?? 0, p.getString(dayKey));
    } catch (_) {
      // Stockage indisponible : on ne harcèle pas.
      return (kInstallNudgeMaxShows, null);
    }
  }

  Future<void> markShown(DateTime now) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(countKey, (p.getInt(countKey) ?? 0) + 1);
      await p.setString(dayKey, nudgeDay(now));
    } catch (_) {}
  }
}

/// Pas-à-pas en 3 lignes au plus, selon le navigateur.
List<String> installNudgeSteps(WebDeviceKind device, String userAgent) {
  const home = 'Choisis « Sur l’écran d’accueil ».';
  const add = 'Touche « Ajouter ».';
  switch (device) {
    case WebDeviceKind.iosChrome:
      return const [
        'Touche le carré avec la flèche, à droite de l’adresse.',
        home,
        add,
      ];
    case WebDeviceKind.iosInAppBrowser:
    case WebDeviceKind.iosOtherBrowser:
      return const [
        'Touche « Ouvrir dans Safari ».',
        'Dans Safari, touche le carré avec la flèche.',
        home,
      ];
    case WebDeviceKind.iosSafari:
    case WebDeviceKind.android:
    case WebDeviceKind.desktop:
      return usesIos26SafariBar(userAgent)
          ? const ['Touche ••• en bas à droite, puis « Partager ».', home, add]
          : const ['Touche le carré avec la flèche, en bas.', home, add];
  }
}

/// Bouton « Ouvrir dans Safari » utile (pas dans Chrome, qui sait ajouter).
bool installNudgeOffersSafari(WebDeviceKind device) =>
    device != WebDeviceKind.iosChrome;
