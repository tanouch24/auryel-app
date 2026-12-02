import '../data/structured_explorer.dart';
import 'api_client.dart';

import 'dart:typed_data';

import 'package:http/http.dart' as http;

class DailyExplorerFeature {
  const DailyExplorerFeature({
    required this.experienceType,
    required this.serverDay,
    this.suggestion,
  });
  final String experienceType;
  final DateTime serverDay;

  /// Suggestion du jour décrite par le serveur (`suggestion_v2`, 02/12/2026).
  /// `null` sur un serveur qui ne l'envoie pas encore : l'appli garde alors
  /// le comportement fondé sur [experienceType].
  final SuggestionDuJour? suggestion;

  factory DailyExplorerFeature.fromJson(Map<String, dynamic> json) =>
      DailyExplorerFeature(
        experienceType: (json['experience_type'] ?? 'tarot').toString(),
        serverDay:
            DateTime.tryParse((json['server_day'] ?? '').toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        suggestion: SuggestionDuJour.tryParse(json['suggestion_v2']),
      );
}

/// `suggestion_v2` : {"type", "offerte", "titre", "texte", "jour"}.
/// `type` vaut carte_du_jour, oui_non, chiffre_mystere, signes_couple, tarot,
/// boule, reves, compatibilite, main ou cafe.
class SuggestionDuJour {
  const SuggestionDuJour({
    required this.type,
    this.offerte = false,
    this.titre,
    this.texte,
    this.jour,
  });

  final String type;

  /// Vrai : l'expérience est offerte aujourd'hui, elle s'ouvre sans achat.
  final bool offerte;
  final String? titre;
  final String? texte;
  final String? jour;

  static SuggestionDuJour? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final type = raw['type'];
    if (type is! String || type.trim().isEmpty) return null;
    String? texteOuNull(Object? v) {
      final t = v is String ? v.trim() : '';
      return t.isEmpty ? null : t;
    }

    return SuggestionDuJour(
      type: type.trim(),
      offerte: raw['offerte'] == true,
      titre: texteOuNull(raw['titre']),
      texte: texteOuNull(raw['texte']),
      jour: texteOuNull(raw['jour']),
    );
  }
}

class StructuredExplorerApi {
  StructuredExplorerApi(this._client);
  final ApiClient _client;

  Future<DailyExplorerFeature> dailyFeature({required String bearer}) async {
    final json = await _client.getJson(
      '/api/app/explorer/daily-feature',
      bearer: bearer,
    );
    return DailyExplorerFeature.fromJson(json);
  }

  Future<StructuredExplorerReading> createDream({
    required String bearer,
    required String dream,
    required String idempotencyKey,
  }) async {
    final json = await _client.postJson(
      '/api/explorer/dreams',
      {'dream': dream, 'idempotency_key': idempotencyKey},
      bearer: bearer,
      timeout: ApiClient.aiTimeout,
    );
    return StructuredExplorerReading.fromJson(json);
  }

  Future<StructuredExplorerReading> createCompatibility({
    required String bearer,
    required String otherName,
    required String relation,
    required String idempotencyKey,
  }) async {
    final json = await _client.postJson(
      '/api/explorer/compatibility',
      {
        'other_name': otherName,
        'relation': relation,
        'idempotency_key': idempotencyKey,
      },
      bearer: bearer,
      timeout: ApiClient.aiTimeout,
    );
    return StructuredExplorerReading.fromJson(json);
  }

  Future<StructuredExplorerReading> createPhotoReading({
    required String bearer,
    required String experienceType,
    required Uint8List jpegBytes,
    required String idempotencyKey,
  }) async {
    if (experienceType != 'palm' && experienceType != 'coffee') {
      throw ArgumentError.value(experienceType, 'experienceType');
    }
    final json = await _client.postMultipartBytes(
      '/api/explorer/$experienceType',
      field: 'photo',
      filename: '$experienceType.jpg',
      contentType: http.MediaType('image', 'jpeg'),
      bytes: jpegBytes,
      fields: {'idempotency_key': idempotencyKey},
      bearer: bearer,
      timeout: ApiClient.aiTimeout,
    );
    return StructuredExplorerReading.fromJson(json);
  }

  Future<StructuredExplorerReading> latest({
    required String bearer,
    required String experienceType,
  }) async {
    final json = await _client.getJson(
      '/api/explorer/$experienceType/latest',
      bearer: bearer,
    );
    return StructuredExplorerReading.fromJson(json);
  }

  Future<StructuredExplorerReading> get({
    required String bearer,
    required String experienceType,
    required String readingId,
  }) async {
    final json = await _client.getJson(
      '/api/explorer/$experienceType/$readingId',
      bearer: bearer,
    );
    return StructuredExplorerReading.fromJson(json);
  }
}
