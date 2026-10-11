import 'package:home_widget/home_widget.dart';

import 'daily_thought.dart';

/// Met à jour le widget Android « Pensée du jour » (11/10/2026). Silencieux
/// si le widget n'est pas posé ou si la plateforme ne le gère pas (tests).
class ThoughtWidgetSync {
  static String? _lastPhrase;

  static Future<void> update(DailyThought thought) async {
    if (thought.phrase.isEmpty || thought.phrase == _lastPhrase) return;
    try {
      await HomeWidget.saveWidgetData<String>('thought_text', thought.phrase);
      await HomeWidget.saveWidgetData<String>('thought_guide', 'Auryel');
      await HomeWidget.updateWidget(androidName: 'ThoughtWidgetProvider');
      _lastPhrase = thought.phrase;
    } catch (_) {
      // Pas de widget / plateforme non gérée : aucune conséquence.
    }
  }
}
