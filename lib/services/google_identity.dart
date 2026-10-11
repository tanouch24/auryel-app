import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';

/// « Continuer avec Google » — obtention d'un jeton d'identité Google sur
/// l'appareil. Le jeton est ensuite VÉRIFIÉ PAR LE SERVEUR
/// (`POST /api/app/auth/google`) : l'app ne lui fait jamais confiance seule.
///
/// Abstraction injectable : les tests utilisent un faux, l'app la vraie
/// implémentation [PluginGoogleIdentity] (paquet `google_sign_in`).
abstract class GoogleIdentity {
  /// Retourne le jeton d'identité (JWT) ou `null` si l'utilisateur a annulé.
  /// [serverClientId] = identifiant OAuth « Web » fourni par le serveur
  /// (audience du jeton). Lève une exception sur erreur de configuration.
  Future<String?> obtainIdToken({required String serverClientId});
}

class PluginGoogleIdentity implements GoogleIdentity {
  String? _initializedFor;

  @override
  Future<String?> obtainIdToken({required String serverClientId}) async {
    final google = GoogleSignIn.instance;
    if (_initializedFor != serverClientId) {
      await google.initialize(serverClientId: serverClientId);
      _initializedFor = serverClientId;
    }
    if (!google.supportsAuthenticate()) {
      throw StateError('Connexion Google non prise en charge ici');
    }
    try {
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      // Auryel garde sa propre session : on libère celle de Google pour que
      // le sélecteur de compte réapparaisse la prochaine fois.
      unawaited(google.signOut().catchError((_) {}));
      return (token == null || token.isEmpty) ? null : token;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }
}
