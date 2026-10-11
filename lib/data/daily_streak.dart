import 'package:shared_preferences/shared_preferences.dart';

/// Série de jours LOCALE (11/10/2026) : repli quand le serveur ne répond pas
/// (la série officielle est celle du serveur, voir [StreakSync]). Depuis le
/// lot « habitude », elle avance sur une action réelle du jour, plus à la
/// simple ouverture. Sans enjeu (aucune récompense ni perte).
class DailyStreak {
  static const _kDay = 'streak_last_day';
  static const _kCount = 'streak_count';

  static String dayKey(DateTime d) => _key(d);

  static String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Enregistre l'ouverture du jour et renvoie la série à jour.
  static Future<int> recordToday({DateTime? now}) async {
    final today = now ?? DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString(_kDay);
      var count = prefs.getInt(_kCount) ?? 0;
      final todayKey = _key(today);
      if (last == todayKey) return count == 0 ? 1 : count;
      final yesterday = _key(DateTime(today.year, today.month, today.day - 1));
      count = last == yesterday ? count + 1 : 1;
      await prefs.setString(_kDay, todayKey);
      await prefs.setInt(_kCount, count);
      return count;
    } catch (_) {
      return 0;
    }
  }

  /// Série actuelle sans l'incrémenter (0 si cassée).
  static Future<int> current({DateTime? now}) async {
    final today = now ?? DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString(_kDay);
      final count = prefs.getInt(_kCount) ?? 0;
      final yesterday = _key(DateTime(today.year, today.month, today.day - 1));
      return (last == _key(today) || last == yesterday) ? count : 0;
    } catch (_) {
      return 0;
    }
  }

  /// Dernier jour compté (AAAA-MM-JJ), ou null.
  static Future<String?> lastDay() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_kDay);
    } catch (_) {
      return null;
    }
  }
}
