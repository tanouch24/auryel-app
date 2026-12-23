// Lien de suivi partenaire (23/12/2026) : le visiteur a installé l'appli par
// https://auryelvoyance.com/go/partner/<CODE> (Android : referrer Play
// « utm_source=partner&utm_campaign=<CODE> », lu au premier lancement par
// [InstallSource]). Après la création du compte, le code est appliqué tout
// seul (1 consultation offerte). Une seule tentative, jamais bloquant.
// iPhone : pas de referrer possible, le code se saisit à la main.

import 'package:shared_preferences/shared_preferences.dart';

import '../state/auth_controller.dart';
import 'install_source.dart';

final RegExp _codePartenaire = RegExp(r'^[A-Z0-9]{3,16}$');

/// Code partenaire de l'installation, ou `null`.
String? codePartenaireDepuis(String? sourceStockee) {
  if (sourceStockee == null || sourceStockee.isEmpty) return null;
  final Map<String, String> p;
  try {
    p = Uri.splitQueryString(sourceStockee);
  } catch (_) {
    return null;
  }
  if (p['source'] != 'partner') return null;
  final code = (p['campaign'] ?? '').trim().toUpperCase();
  return _codePartenaire.hasMatch(code) ? code : null;
}

class PartnerLinkAuto {
  PartnerLinkAuto._();

  static const String faitKey = 'partner_link_auto_v1';

  static Future<void> appliquer(AuthController auth) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(faitKey) ?? false) return;
      final code = codePartenaireDepuis(
        prefs.getString(InstallSource.valueKey),
      );
      if (code == null) return;
      await prefs.setBool(faitKey, true);
      final api = auth.rewardsApi;
      final token = await auth.currentToken();
      if (api == null || token == null || token.isEmpty) return;
      await api.applyReferralCode(token, code);
    } catch (_) {
      // Code refusé ou réseau : rien à signaler.
    }
  }
}
