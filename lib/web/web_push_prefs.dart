import 'package:shared_preferences/shared_preferences.dart';

/// Mémoire locale de la carte / page « Reçois tes messages » (web).
class WebPushPrefs {
  const WebPushPrefs();

  static const String dismissedKey = 'web_push_card_dismissed_at';
  static const String introShownKey = 'web_push_intro_shown';

  Future<DateTime?> dismissedAt() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ms = prefs.getInt(dismissedKey);
      return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    } catch (_) {
      return null;
    }
  }

  Future<void> dismiss(DateTime now) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(dismissedKey, now.millisecondsSinceEpoch);
    } catch (_) {}
  }

  /// Page montrée une fois après l'inscription / la 1re arrivée sur le web.
  /// Renvoie `true` la première fois seulement (et la marque comme vue).
  Future<bool> takeIntro() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(introShownKey) ?? false) return false;
      await prefs.setBool(introShownKey, true);
      return true;
    } catch (_) {
      return false;
    }
  }
}
