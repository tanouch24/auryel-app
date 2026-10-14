import 'package:shared_preferences/shared_preferences.dart';

/// Genre déclaré (14/10/2026) : « f », « m » ou « » (ne pas préciser), pour
/// que le guide accorde ses phrases. Gardé sur l'appareil jusqu'à l'envoi au
/// serveur (inscription) et pour l'affichage dans le Profil.
class GenderPrefs {
  static const String key = 'profile_genre';

  static Future<String?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString(key);
      return (v == 'f' || v == 'm' || v == '') ? v : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } catch (_) {}
  }
}
