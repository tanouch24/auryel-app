import 'package:home_widget/home_widget.dart';

import 'daily_streak.dart';
import 'daily_thought.dart';
import 'moon_phase.dart';

/// Widget Android « Pensée du jour » (11/10/2026) : phrase du jour, ciel du
/// jour (signe + horoscope), prénom du guide, phase de la lune et série de jours (celle du serveur, poussée par
/// `StreakSync` ; repli local sinon). Silencieux si le widget n'est pas posé
/// ou si la plateforme ne le gère pas (tests).
class ThoughtWidgetSync {
  static const String androidName = 'ThoughtWidgetProvider';
  static const String qualifiedAndroidName =
      'com.auryel.auryel.ThoughtWidgetProvider';

  static String? _guide;
  static int? _streak;

  /// Ligne « guide · 🔥 N jours » affichée sous la phrase.
  static String guideLine(String guide, int streak) =>
      streak >= 2 ? '$guide · 🔥 $streak jours' : guide;

  static Future<void> update(DailyThought thought, {String? guideName}) async {
    if (thought.phrase.isEmpty) return;
    try {
      final moon = moonPhaseLabel(moonFraction(DateTime.now()));
      final streak = _streak ?? await DailyStreak.current();
      final guide = (guideName == null || guideName.isEmpty)
          ? 'Auryel'
          : '$guideName ✨';
      _guide = guide;
      await HomeWidget.saveWidgetData<String>('thought_text', thought.phrase);
      await HomeWidget.saveWidgetData<String>(
        'thought_guide',
        guideLine(guide, streak),
      );
      await HomeWidget.saveWidgetData<String>('thought_moon', moon.$1);
      await HomeWidget.updateWidget(androidName: androidName);
    } catch (_) {
      // Pas de widget / plateforme non gérée : aucune conséquence.
    }
  }

  /// Titre de la rubrique horoscope du widget.
  static String skyLabel(String? sign) {
    final s = sign?.trim() ?? '';
    return s.isEmpty
        ? 'TON CIEL DU JOUR'
        : 'TON CIEL DU JOUR · ${s.toUpperCase()}';
  }

  /// Horoscope du jour (chargé par la carte « Ton ciel du jour » de l'accueil).
  static Future<void> updateSky({String? sign, String? horoscope}) async {
    final text = horoscope?.trim() ?? '';
    if (text.isEmpty) return;
    try {
      await HomeWidget.saveWidgetData<String>('sky_label', skyLabel(sign));
      await HomeWidget.saveWidgetData<String>('sky_text', text);
      await HomeWidget.updateWidget(androidName: androidName);
    } catch (_) {
      // Pas de widget / plateforme non gérée : aucune conséquence.
    }
  }

  /// Nouvelle valeur de série (serveur ou repli) : met à jour la ligne du
  /// guide si le widget a déjà reçu une pensée.
  static Future<void> refreshStreak(int streak) async {
    if (_streak == streak) return;
    _streak = streak;
    final guide = _guide;
    if (guide == null) return;
    try {
      await HomeWidget.saveWidgetData<String>(
        'thought_guide',
        guideLine(guide, streak),
      );
      await HomeWidget.updateWidget(androidName: androidName);
    } catch (_) {}
  }
}
