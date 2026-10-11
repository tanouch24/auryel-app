import 'api_client.dart';
import '../data/crystal_ball.dart';

/// API de la Boule de cristal. Le serveur produit et persiste la lecture;
/// Flutter ne génère ni résultat de secours ni contenu analytique sensible.
class CrystalBallApi {
  CrystalBallApi(this._client);

  final ApiClient _client;

  Future<CrystalBallReading> create({
    required String bearer,
    required String question,
    required String idempotencyKey,
  }) async {
    final json = await _client.postJson(
      '/api/explorer/crystal-ball',
      {'question': question, 'idempotency_key': idempotencyKey},
      bearer: bearer,
      timeout: ApiClient.aiTimeout,
    );
    return CrystalBallReading.fromJson(json);
  }

  Future<CrystalBallReading> get({
    required String bearer,
    required String readingId,
  }) async {
    final json = await _client.getJson(
      '/api/explorer/crystal-ball/${Uri.encodeComponent(readingId)}',
      bearer: bearer,
    );
    return CrystalBallReading.fromJson(json);
  }
}
