import 'package:shared_preferences/shared_preferences.dart';

/// Consentement explicite au partage de données avec les fournisseurs d'IA
/// (App Store Review Guideline 5.1.2(i) ; transparence RGPD).
///
/// Versionné : si le texte change de façon substantielle, incrémenter
/// [currentVersion] pour redemander l'accord.
class AiConsentStore {
  AiConsentStore._();

  /// 2 (18/11/2026) : fal.ai (portraits de l'avis de recherche) ajouté.
  static const currentVersion = 2;
  static const kKey = 'ai_consent.accepted_version';
  static const kAtKey = 'ai_consent.accepted_at';

  static Future<bool> hasConsented() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getInt(kKey) ?? 0) >= currentVersion;
    } catch (_) {
      return false;
    }
  }

  static Future<void> recordConsent({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(kKey, currentVersion);
    await prefs.setString(
      kAtKey,
      (now ?? DateTime.now()).toUtc().toIso8601String(),
    );
  }
}
