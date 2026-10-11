import 'package:home_widget/home_widget.dart';

import 'daily_streak.dart';
import 'daily_thought.dart';
import 'moon_phase.dart';

/// Widget Android « Pensée du jour » (11/10/2026) : phrase du jour, prénom du
/// guide, phase de la lune et série de jours. Silencieux si le widget n'est
/// pas posé ou si la plateforme ne le gère pas (tests).
class ThoughtWidgetSync {
  static const String androidName = 'ThoughtWidgetProvider';
  static const String qualifiedAndroidName =
      'com.auryel.auryel.ThoughtWidgetProvider';

  static Future<void> update(DailyThought thought, {String? guideName}) async {
    if (thought.phrase.isEmpty) return;
    try {
      final moon = moonPhaseLabel(moonFraction(DateTime.now()));
      final streak = await DailyStreak.current();
      final guide = (guideName == null || guideName.isEmpty)
          ? 'Auryel'
          : '$guideName ✨';
      await HomeWidget.saveWidgetData<String>('thought_text', thought.phrase);
      await HomeWidget.saveWidgetData<String>(
        'thought_guide',
        streak >= 2 ? '$guide · 🔥 $streak jours' : guide,
      );
      await HomeWidget.saveWidgetData<String>('thought_moon', moon.$1);
      await HomeWidget.updateWidget(androidName: androidName);
    } catch (_) {
      // Pas de widget / plateforme non gérée : aucune conséquence.
    }
  }
}
