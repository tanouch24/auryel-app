import 'api_client.dart';
import '../web/wa_code.dart';
import '../data/account.dart';

/// Configuration « Continuer avec Google » publiée par le serveur. Le bouton
/// n'est affiché que si [available] ET [serverClientId] sont présents.
class GoogleAuthConfig {
  const GoogleAuthConfig({required this.available, this.serverClientId});

  static const unavailable = GoogleAuthConfig(available: false);

  final bool available;

  /// Identifiant OAuth « Web » : audience du jeton vérifiée par le serveur.
  final String? serverClientId;

  factory GoogleAuthConfig.fromJson(Map<String, dynamic> json) {
    final id = json['server_client_id']?.toString().trim();
    final ok = json['available'] == true && id != null && id.isNotEmpty;
    return ok
        ? GoogleAuthConfig(available: true, serverClientId: id)
        : unavailable;
  }
}

/// Endpoints d'authentification du backend Auryel.
///
/// GOOGLE — `GET /api/app/auth/google/config` -> { available, server_client_id }
///          `POST /api/app/auth/google` {"id_token"} -> { token, is_new_account }
///
/// AUTH V2 — voie officielle app (email + mot de passe, AUCUN code OTP) :
///   POST /api/app/auth/register   {"email": "...", "password": "..."} -> { token }
///   POST /api/app/auth/login      {"email": "...", "password": "..."} -> { token }
///
/// LEGACY — code OTP par email. Conservé UNIQUEMENT pour un futur parcours
/// « définir un mot de passe » sur un ancien compte (login 409 password_not_set).
/// Plus AUCUN nouvel utilisateur ne passe par là.
///   POST /api/auth/request-code   {"email": "..."}
///   POST /api/auth/verify-code    {"email": "...", "code": "123456"} -> { token }
///
///   POST /api/auth/logout         (Bearer)
///   GET  /api/account             (Bearer) -> { user_id, email, ... }
class AuthApi {
  AuthApi(this._client);

  final ApiClient _client;

  String _extractToken(Map<String, dynamic> json) {
    final token =
        (json['token'] ?? json['session_token'] ?? json['access_token'])
            ?.toString();
    if (token == null || token.isEmpty) {
      throw ApiException(
        200,
        code: 'missing_token',
        message: 'Réponse sans token',
      );
    }
    return token;
  }

  /// AUTH V2 — crée un compte (email + mot de passe) et renvoie le jeton de
  /// session. Le mot de passe n'est ni loggé ni conservé après l'appel.
  /// Erreurs relayées telles quelles : 400 `invalid_email` / `weak_password`,
  /// 409 `email_taken` / `installation_already_registered`, 503
  /// `temporarily_unavailable`.
  Future<String> registerWithPassword(
    String email,
    String password, {
    String? installationId,
  }) async {
    // Code d'arrivée WhatsApp (web `?wa=`, Android referrer Play ; 7 jours),
    // envoyé une seule fois. iOS natif : jamais chargé, donc absent.
    final waCode = WaCodeStore.current;
    final json = await _client.postJson('/api/app/auth/register', {
      'email': email,
      'password': password,
      'wa_code': ?waCode,
      'installation_id': ?installationId,
    });
    final token = _extractToken(json);
    if (waCode != null) await WaCodeStore.clear();
    return token;
  }

  /// AUTH V2 — connexion (email + mot de passe) -> jeton de session.
  /// Erreurs : 401 `invalid_credentials` (générique), 409 `password_not_set`
  /// (ancien compte OTP sans mot de passe), 503 `temporarily_unavailable`.
  Future<String> loginWithPassword(
    String email,
    String password, {
    String? installationId,
  }) async {
    final json = await _client.postJson('/api/app/auth/login', {
      'email': email,
      'password': password,
      'installation_id': ?installationId,
    });
    return _extractToken(json);
  }

  /// Entrée sans inscription (20/11/2026) : session sur le compte invisible
  /// de cette installation (créé au 1er appel par le serveur).
  Future<String> guestSession(String installationId) async {
    final json = await _client.postJson('/api/app/auth/guest', {
      'installation_id': installationId,
    });
    return _extractToken(json);
  }

  /// Fait du compte invisible un vrai compte (même compte : discussions,
  /// achats et crédits gardés). Erreurs : 400 `invalid_email` /
  /// `weak_password`, 409 `email_taken` / `not_guest`, 503.
  Future<void> convertGuest(
    String bearer,
    String email,
    String password,
  ) async {
    await _client.postJson('/api/app/auth/guest/convert', {
      'email': email,
      'password': password,
    }, bearer: bearer);
  }

  /// Mot de passe oublié : demande un lien par e-mail. Le serveur répond
  /// pareil que l'adresse ait un compte ou non. Erreur : 400 `invalid_email`.
  Future<void> requestPasswordReset(String email) async {
    await _client.postJson('/api/app/auth/password/forgot', {'email': email});
  }

  /// Nouveau mot de passe avec le jeton du lien. Erreurs : 400
  /// `invalid_or_expired` / `weak_password`, 503.
  Future<void> resetPassword(String token, String password) async {
    await _client.postJson('/api/app/auth/password/reset', {
      'token': token,
      'password': password,
    });
  }

  /// GOOGLE — configuration publique (aucun jeton requis).
  Future<GoogleAuthConfig> googleConfig() async {
    final json = await _client.getJson('/api/app/auth/google/config');
    return GoogleAuthConfig.fromJson(json);
  }

  /// GOOGLE — échange un jeton d'identité Google (vérifié côté serveur)
  /// contre la MÊME session que la connexion e-mail. Erreurs : 401
  /// `invalid_google_token` / `google_email_unverified`, 409
  /// `account_unavailable` (compte supprimé), 503 `google_unavailable`.
  Future<({String token, bool isNewAccount})> loginWithGoogle(
    String idToken,
  ) async {
    final json = await _client.postJson('/api/app/auth/google', {
      'id_token': idToken,
    });
    return (
      token: _extractToken(json),
      isNewAccount: json['is_new_account'] == true,
    );
  }

  Future<void> requestCode(String email) async {
    await _client.postJson('/api/auth/request-code', {'email': email});
  }

  /// Retourne le jeton de session opaque à conserver en stockage sécurisé.
  Future<String> verifyCode(String email, String code) async {
    final json = await _client.postJson('/api/auth/verify-code', {
      'email': email,
      'code': code,
    });
    return _extractToken(json);
  }

  Future<Account> getAccount(String bearer) async {
    final json = await _client.getJson('/api/account', bearer: bearer);
    return Account.fromJson(json);
  }

  Future<void> logout(String bearer) async {
    await _client.postJson('/api/auth/logout', const {}, bearer: bearer);
  }
}
