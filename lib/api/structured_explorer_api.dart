import '../data/structured_explorer.dart';
import 'api_client.dart';

import 'dart:typed_data';

import 'package:http/http.dart' as http;

class DailyExplorerFeature {
  const DailyExplorerFeature({
    required this.experienceType,
    required this.serverDay,
  });
  final String experienceType;
  final DateTime serverDay;

  factory DailyExplorerFeature.fromJson(Map<String, dynamic> json) =>
      DailyExplorerFeature(
        experienceType: (json['experience_type'] ?? 'tarot').toString(),
        serverDay:
            DateTime.tryParse((json['server_day'] ?? '').toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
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
