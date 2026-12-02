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

/// Réponse commune Google / Apple.
class SocialLoginResult {
  const SocialLoginResult({
    required this.token,
    required this.isNewAccount,
    this.guestMerged,
  });

  final String token;
  final bool isNewAccount;

  /// `true` si le serveur a rattaché le compte invisible (sans compte) à ce
  /// compte, `false` s'il dit ne pas l'avoir fait, `null` s'il n'en dit rien
  /// (serveur actuel).
  final bool? guestMerged;

  factory SocialLoginResult.fromJson(Map<String, dynamic> json, String token) {
    final merged = json['guest_merged'];
    return SocialLoginResult(
      token: token,
      isNewAccount: json['is_new_account'] == true,
      guestMerged: merged is bool ? merged : null,
    );
  }
}

/// Endpoints d'authentification du backend Auryel.
///
/// GOOGLE — `GET /api/app/auth/google/config` -> { available, server_client_id }
///          `POST /api/app/auth/google` {"id_token", "installation_id"?} -> { token, is_new_account }
/// APPLE  — `POST /api/app/auth/apple` {"identity_token", "prenom"?, "device_id"?} -> idem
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

  /// APPLE — configuration publique `GET /api/app/auth/apple/config`
  /// -> `{available, client_id}` (02/12/2026). Renvoie `available`.
  Future<bool> appleAvailable() async {
    final json = await _client.getJson('/api/app/auth/apple/config');
    return json['available'] == true;
  }

  /// GOOGLE — échange un jeton d'identité Google (vérifié côté serveur)
  /// contre la MÊME session que la connexion e-mail. Erreurs : 401
  /// `invalid_google_token` / `google_email_unverified`, 409
  /// `account_unavailable` (compte supprimé), 503 `google_unavailable`.
  ///
  /// [installationId] : même champ `installation_id` que l'inscription
  /// e-mail (limite d'un compte offert par téléphone). [guestBearer] : jeton
  /// du compte invisible en cours, pour que le serveur puisse le rattacher
  /// (ignoré par un serveur qui ne le gère pas).
  Future<SocialLoginResult> loginWithGoogle(
    String idToken, {
    String? installationId,
    String? guestBearer,
  }) async {
    final json = await _client.postJson('/api/app/auth/google', {
      'id_token': idToken,
      'installation_id': ?installationId,
    }, bearer: guestBearer);
    return SocialLoginResult.fromJson(json, _extractToken(json));
  }

  /// APPLE — « Se connecter avec Apple » (iPhone). Même réponse que Google.
  /// Corps : `identity_token`, `prenom` (fourni par Apple à la 1re connexion
  /// seulement), `device_id` (= identifiant d'installation, aussi envoyé
  /// sous `installation_id` comme les autres inscriptions). 404 tant que la
  /// route n'est pas déployée.
  Future<SocialLoginResult> loginWithApple(
    String identityToken, {
    String? prenom,
    String? installationId,
    String? guestBearer,
  }) async {
    final json = await _client.postJson('/api/app/auth/apple', {
      'identity_token': identityToken,
      'prenom': ?prenom,
      'device_id': ?installationId,
      'installation_id': ?installationId,
      'platform': 'ios',
    }, bearer: guestBearer);
    return SocialLoginResult.fromJson(json, _extractToken(json));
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
