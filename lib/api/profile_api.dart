import 'api_client.dart';
import '../data/app_profile.dart';

/// Endpoints du profil app (B4.3). Réutilise [ApiClient] et le Bearer F1.
///
///   GET   /api/app/profile   (Bearer) -> AppProfile
///   PATCH /api/app/profile   (Bearer) { guide?, prenom?, date_naissance?, genre? } -> AppProfile
///
/// Le backend calcule lui-même chemin_de_vie / signe_zodiaque. On n'envoie
/// jamais user_id / phone / abonnement. `genre` : « f », « m » ou « ».
class ProfileApi {
  ProfileApi(this._client);

  final ApiClient _client;

  Future<AppProfile> getProfile(String bearer) async {
    final json = await _client.getJson('/api/app/profile', bearer: bearer);
    return AppProfile.fromJson(json);
  }

  /// PATCH partiel : seuls les champs non nuls sont envoyés.
  Future<AppProfile> patchProfile(
    String bearer, {
    String? guide,
    String? prenom,
    String? dateNaissance,
    String? portraitVariantId,
    String? prenomEnTete,
    String? genre,
    bool adultConfirmed = false,
  }) async {
    final body = <String, dynamic>{
      // 11/11/2026 (étape 4) : case « J'ai 18 ans ou plus » de l'entrée.
      if (adultConfirmed) 'adult_confirmed': true,
      'genre': ?genre,
      'guide': ?guide,
      'prenom': ?prenom,
      'date_naissance': ?dateNaissance,
      'portrait_variant_id': ?portraitVariantId,
      'prenom_en_tete': ?prenomEnTete,
    };
    final json = await _client.patchJson(
      '/api/app/profile',
      body,
      bearer: bearer,
    );
    return AppProfile.fromJson(json);
  }

  /// Quiz de découverte (22/10/2026) : réponses envoyées pour que le guide
  /// s'en souvienne. Route NOUVELLE (`POST /api/app/onboarding-answers`) :
  /// tant que le serveur ne la connaît pas, il répond 404 (ignoré par
  /// l'appelant). Corps : [QuizAnswers.toServerPayload].
  Future<void> postOnboardingAnswers(
    String bearer,
    Map<String, dynamic> payload,
  ) async {
    await _client.postJson(
      '/api/app/onboarding-answers',
      payload,
      bearer: bearer,
      timeout: const Duration(seconds: 8),
    );
  }
}
