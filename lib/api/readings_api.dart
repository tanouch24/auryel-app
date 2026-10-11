import '../data/purchase.dart' show kStoreAppStore, kStoreGooglePlay;
import '../data/reading.dart';
import 'api_client.dart';

/// Lectures approfondies (11/10/2026).
///
///   GET  /api/app/readings/catalog          -> {distress, products}
///   POST /api/app/readings/purchase         -> {reading, already_recorded}
///   POST `/api/app/readings/{id}/generate` -> {reading} (200 prête, 202 en cours)
///   GET  /api/app/readings                  -> {readings}
///   GET  `/api/app/readings/{id}`          -> {reading}
///
/// Le prix n'est jamais lu ici : il vient du Store.
class ReadingsApi {
  ReadingsApi(this._client);

  final ApiClient _client;

  /// La rédaction d'une lecture longue peut dépasser une minute.
  static const Duration generateTimeout = Duration(seconds: 100);

  Future<ReadingCatalog> catalog(String bearer) async =>
      ReadingCatalog.fromJson(
        await _client.getJson('/api/app/readings/catalog', bearer: bearer),
      );

  Future<List<Reading>> list(String bearer) async {
    final json = await _client.getJson('/api/app/readings', bearer: bearer);
    final raw = json['readings'];
    if (raw is! List) return const [];
    return [
      for (final r in raw)
        if (r is Map<String, dynamic>) Reading.fromJson(r),
    ];
  }

  Future<Reading> get(String bearer, String id) async =>
      _reading(await _client.getJson('/api/app/readings/$id', bearer: bearer));

  /// Enregistre un achat vérifié (Google : purchase token ; Apple :
  /// transaction id). Idempotent côté serveur.
  Future<Reading> recordPurchase({
    required String bearer,
    required String store,
    required String productId,
    required String proof,
    String? relativeId,
  }) async {
    final json = await _client.postJson('/api/app/readings/purchase', {
      'store': store,
      'product_id': productId,
      if (store == kStoreGooglePlay) 'purchase_token': proof,
      if (store == kStoreAppStore) 'transaction_id': proof,
      if (relativeId != null && relativeId.isNotEmpty)
        'relative_id': relativeId,
    }, bearer: bearer);
    return _reading(json);
  }

  /// Demande la rédaction (rejouable sans repayer).
  Future<Reading> generate(
    String bearer,
    String id, {
    String? relativeId,
  }) async {
    final json = await _client.postJson(
      '/api/app/readings/$id/generate',
      {'relative_id': ?relativeId},
      bearer: bearer,
      timeout: generateTimeout,
    );
    return _reading(json);
  }

  Reading _reading(Map<String, dynamic> json) {
    final r = json['reading'];
    if (r is! Map<String, dynamic>) {
      throw const FormatException('readings: bloc `reading` absent');
    }
    return Reading.fromJson(r);
  }
}
