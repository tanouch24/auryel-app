import 'package:flutter/foundation.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// « Se connecter avec Apple » (règle App Store 4.8) — iPhone seulement.
/// Le jeton obtenu est VÉRIFIÉ PAR LE SERVEUR (`POST /api/app/auth/apple`).
abstract class AppleIdentity {
  /// `null` si la personne a fermé la fenêtre Apple. Lève une exception sur
  /// toute autre erreur.
  Future<({String identityToken, String? givenName})?> obtainCredential();
}

class PluginAppleIdentity implements AppleIdentity {
  @override
  Future<({String identityToken, String? givenName})?>
  obtainCredential() async {
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );
      final token = credential.identityToken;
      if (token == null || token.isEmpty) {
        throw StateError('Jeton Apple absent');
      }
      final name = credential.givenName?.trim();
      return (
        identityToken: token,
        givenName: (name == null || name.isEmpty) ? null : name,
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    }
  }
}

/// Le bouton Apple n'existe que dans l'appli iPhone (ni Android, ni web).
bool get appleSignInSupported =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
