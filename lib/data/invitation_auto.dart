// Parrainage (11/11/2026, étape 8) : l'amie a installé l'appli par un lien
// d'invitation (referrer Play « utm_source=invite&utm_campaign=<CODE> », lu au
// premier lancement par [InstallSource]). Après la création de son compte, le
// code est appliqué tout seul : 3 réponses offertes. Une seule tentative,
// jamais bloquant.

import 'package:shared_preferences/shared_preferences.dart';

import '../state/auth_controller.dart';
import 'install_source.dart';

final RegExp _codeInvitation = RegExp(r'^[A-Z2-9]{6}$');

/// Code d'invitation de l'installation, ou `null`.
String? codeInvitationDepuis(String? sourceStockee) {
  if (sourceStockee == null || sourceStockee.isEmpty) return null;
  final Map<String, String> p;
  try {
    p = Uri.splitQueryString(sourceStockee);
  } catch (_) {
    return null;
  }
  if (p['source'] != 'invite') return null;
  final code = (p['campaign'] ?? '').trim().toUpperCase();
  return _codeInvitation.hasMatch(code) ? code : null;
}

class InvitationAuto {
  InvitationAuto._();

  static const String faitKey = 'invitation_auto_v1';

  static Future<void> appliquer(AuthController auth) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(faitKey) ?? false) return;
      final code = codeInvitationDepuis(
        prefs.getString(InstallSource.valueKey),
      );
      if (code == null) return;
      await prefs.setBool(faitKey, true);
      final api = auth.rewardsApi;
      final token = await auth.currentToken();
      if (api == null || token == null || token.isEmpty) return;
      await api.applyInvite(token, code);
    } catch (_) {
      // Code refusé ou réseau : rien à signaler à l'amie.
    }
  }
}
