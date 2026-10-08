import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Accès à la fenêtre d'avis native (Google Play / App Store), isolé pour les
/// tests.
abstract class ReviewRequester {
  Future<bool> isAvailable();
  Future<void> request();
}

class _NativeReviewRequester implements ReviewRequester {
  const _NativeReviewRequester();

  @override
  Future<bool> isAvailable() => InAppReview.instance.isAvailable();

  @override
  Future<void> request() => InAppReview.instance.requestReview();
}

/// Demande d'avis au bon moment, jamais pendant une consultation.
///
/// Règles (plan produit du 08/10/2026) :
/// - déclenchée par un résultat Explorer affiché, à partir du 2e (jamais à la
///   toute première découverte) ;
/// - au plus une demande tous les 30 jours ;
/// - silencieuse si la fenêtre native n'est pas disponible ; aucune erreur
///   remontée (un avis n'est jamais bloquant).
/// Le système d'exploitation garde de toute façon la décision finale
/// d'afficher ou non la fenêtre.
class ReviewPrompter {
  ReviewPrompter({ReviewRequester? requester, DateTime Function()? clock})
    : _requester = requester ?? const _NativeReviewRequester(),
      _clock = clock ?? DateTime.now;

  static ReviewPrompter instance = ReviewPrompter();

  static const kExplorerResultsKey = 'review.explorer_results_seen';
  static const kLastPromptKey = 'review.last_prompt_ms';
  static const minExplorerResults = 2;
  static const cooldown = Duration(days: 30);

  final ReviewRequester _requester;
  final DateTime Function() _clock;

  /// À appeler quand un résultat Explorer vient d'être affiché.
  /// Renvoie `true` si la fenêtre native a été demandée.
  Future<bool> onExplorerResultViewed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = (prefs.getInt(kExplorerResultsKey) ?? 0) + 1;
      await prefs.setInt(kExplorerResultsKey, seen);
      if (seen < minExplorerResults) return false;

      final now = _clock();
      final lastMs = prefs.getInt(kLastPromptKey);
      if (lastMs != null &&
          now.difference(DateTime.fromMillisecondsSinceEpoch(lastMs)) <
              cooldown) {
        return false;
      }
      if (!await _requester.isAvailable()) return false;
      await prefs.setInt(kLastPromptKey, now.millisecondsSinceEpoch);
      await _requester.request();
      return true;
    } catch (_) {
      return false;
    }
  }
}
