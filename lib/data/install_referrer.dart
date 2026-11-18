import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../web/wa_code.dart';
import 'tirage_web.dart';

/// Lit le « referrer » du Play Store (ANDROID uniquement).
typedef InstallReferrerReader = Future<String?> Function();

Future<String?> _playReferrer() async =>
    (await PlayInstallReferrer.installReferrer).installReferrer;

/// `wa=<code>` dans le referrer Play (`referrer=wa%3D<code>` dans le lien du
/// Store : Google le rend décodé, « wa=<code> »). Même validation stricte que
/// le `?wa=` du web. `null` si absent ou douteux.
String? waCodeFromReferrer(String? referrer) {
  var raw = referrer?.trim() ?? '';
  if (raw.isEmpty) return null;
  // Referrer resté encodé (« wa%3Dabc ») : décodé une seule fois.
  if (!raw.contains('=') && raw.contains('%')) {
    try {
      raw = Uri.decodeComponent(raw);
    } catch (_) {
      return null;
    }
  }
  final Map<String, String> params;
  try {
    params = Uri.splitQueryString(raw);
  } catch (_) {
    return null;
  }
  return parseWaCode(Uri(queryParameters: {'wa': ?params['wa']}));
}

/// Arrivée par le parcours WhatsApp -> Play Store : lu UNE fois par
/// installation, au premier lancement, jamais bloquant (échec silencieux).
class InstallReferrerWa {
  InstallReferrerWa._();

  static const String doneKey = 'install_referrer_read_v1';

  /// Un code a été trouvé pendant cette session (Android) : la 1re
  /// consultation peut demander le contexte WhatsApp.
  static bool arrivedThisSession = false;

  /// Code `wa` du referrer, ou `null` (déjà lu, pas Android, pas de code,
  /// panne). [isAndroid] / [reader] : tests.
  static Future<String?> readOnce({
    InstallReferrerReader? reader,
    bool? isAndroid,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (kIsWeb) return null;
    try {
      if (!(isAndroid ?? Platform.isAndroid)) return null;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(doneKey) ?? false) return null;
      await prefs.setBool(doneKey, true);
      final ref = await (reader ?? _playReferrer)().timeout(timeout);
      // 18/11/2026 : arrivée par la page web des tirages (« web=<code> »).
      final web = webCodeFromReferrer(ref);
      if (web != null) await TirageWebArrivee.garder(web);
      final code = waCodeFromReferrer(ref);
      if (code != null) arrivedThisSession = true;
      return code;
    } catch (_) {
      return null;
    }
  }
}
