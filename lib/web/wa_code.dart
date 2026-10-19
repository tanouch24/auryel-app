import 'package:shared_preferences/shared_preferences.dart';

import 'web_push_logic.dart';

/// Code d'arrivée `?wa=<code>` (lien envoyé par l'accueil WhatsApp), VERSION
/// WEB uniquement : gardé 7 jours puis envoyé une fois à l'inscription
/// (`"wa_code"`, ignoré par le serveur s'il est inconnu).
const Duration kWaCodeLifetime = Duration(days: 7);

final RegExp _waCodePattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Code lisible dans l'adresse, `null` s'il est absent ou douteux.
String? parseWaCode(Uri uri) {
  final raw = uri.queryParameters['wa']?.trim();
  if (raw == null || !_waCodePattern.hasMatch(raw)) return null;
  return raw;
}

/// Code encore valable à [now] (sinon `null`).
String? validWaCode(String? code, DateTime? savedAt, DateTime now) {
  if (code == null || savedAt == null) return null;
  if (!_waCodePattern.hasMatch(code)) return null;
  final age = now.difference(savedAt);
  if (age.isNegative || age > kWaCodeLifetime) return null;
  return code;
}

/// Arrivée par le lien sur iPhone, hors appli installée : ouvrir d'abord la
/// page « Reçois tes messages » (gestes d'ajout à l'écran d'accueil).
bool shouldOpenPushGuideForWa(String? waCode, WebPushEnv env) {
  if (waCode == null) return false;
  return webPushStep(env) == WebPushStep.installIos;
}

/// Stockage local + valeur en mémoire lue par l'inscription.
class WaCodeStore {
  WaCodeStore._();

  static const String codeKey = 'wa_code';
  static const String savedAtKey = 'wa_code_saved_at';

  /// Code valable pour la prochaine inscription (chargé au démarrage web).
  static String? current;

  /// Web : ouvrir la page « Reçois tes messages » au 1er écran (une fois).
  static bool openPushGuideOnLaunch = false;

  /// Au démarrage : mémorise le code de l'adresse (s'il y en a un) ou relit
  /// celui déjà gardé, et le rend disponible dans [current].
  static Future<void> load({String? fromUrl, DateTime? now}) async {
    final t = now ?? DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (fromUrl != null) {
        await prefs.setString(codeKey, fromUrl);
        await prefs.setInt(savedAtKey, t.millisecondsSinceEpoch);
        current = fromUrl;
        return;
      }
      final ms = prefs.getInt(savedAtKey);
      current = validWaCode(
        prefs.getString(codeKey),
        ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms),
        t,
      );
      if (current == null) await clear();
    } catch (_) {
      current = fromUrl;
    }
  }

  /// Après une inscription réussie : le code n'est envoyé qu'une fois.
  static Future<void> clear() async {
    current = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(codeKey);
      await prefs.remove(savedAtKey);
    } catch (_) {}
  }
}
