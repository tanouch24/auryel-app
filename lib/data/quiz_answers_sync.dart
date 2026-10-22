import 'package:shared_preferences/shared_preferences.dart';

import 'discovery_quiz.dart';

/// Envoi des réponses du quiz au serveur (mémoire du guide), UNE fois par
/// jeu de réponses. Retenté plus tard (ouverture de la 1re discussion) si le
/// réseau manquait ou si la route n'existe pas encore (404). Jamais bloquant.
class QuizAnswersSync {
  const QuizAnswersSync._();

  static const String sentKey = 'quiz_answers.sent_at';

  static Future<void> sendIfNeeded({
    required QuizAnswers? answers,
    required Future<bool> Function(Map<String, dynamic> payload) send,
  }) async {
    if (answers == null || answers.theme == null) return;
    final stamp = answers.answeredAt?.toIso8601String() ?? answers.theme!;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(sentKey) == stamp) return;
      final ok = await send(answers.toServerPayload());
      if (ok) await prefs.setString(sentKey, stamp);
    } catch (_) {
      /* jamais bloquant */
    }
  }
}
