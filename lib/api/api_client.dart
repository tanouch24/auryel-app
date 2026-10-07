import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';

/// Erreur applicative renvoyée par le backend (statut HTTP hors 2xx, réponse
/// lisible). `code` reprend le champ `error` du JSON quand il existe.
class ApiException implements Exception {
  ApiException(this.statusCode, {this.code, this.message});

  final int statusCode;
  final String? code;
  final String? message;

  @override
  String toString() =>
      'ApiException($statusCode${code != null ? ', code: $code' : ''})';
}

/// 401 — la session (Bearer) n'est plus valide. Traité à part pour permettre
/// la purge du token + retour au login.
class ApiUnauthorizedException extends ApiException {
  ApiUnauthorizedException({super.code, super.message}) : super(401);
}

/// 402 — le backend refuse faute de crédit de consultation disponible.
/// Porte le corps décodé (contient `quota`, et `consultation: null`) pour
/// permettre l'affichage du mur Premium sans nouvel appel.
class ApiNoCreditException extends ApiException {
  ApiNoCreditException(this.body, {super.code, super.message}) : super(402);

  final Map<String, dynamic> body;
}

/// 403 — le backend refuse l'action (droit manquant). Sur les mutations de
/// consultation, le `code` vaut notamment `age_verification_required` (date de
/// naissance absente / invalide côté serveur) ou `adult_required` (moins de
/// 18 ans, ou date future). Porte le corps décodé pour permettre un routage UX
/// (retour au parcours 18+) sans nouvel appel — jamais présenté comme une
/// panne serveur générique.
class ApiForbiddenException extends ApiException {
  ApiForbiddenException(this.body, {super.code, super.message}) : super(403);

  final Map<String, dynamic> body;
}

/// Réponse « brute » d'un GET conditionnel ([ApiClient.getRaw]) : statut HTTP,
/// corps décodé (vide sur 304), et `ETag` s'il est présent. `notModified` ->
/// l'appelant conserve son cache.
class ApiRawResponse {
  ApiRawResponse({required this.statusCode, required this.body, this.etag});

  final int statusCode;
  final Map<String, dynamic> body;
  final String? etag;

  bool get ok => statusCode >= 200 && statusCode < 300;
  bool get notModified => statusCode == 304;
}

/// Le serveur n'a pas pu être joint (DNS, socket, timeout, TLS...). Ne signifie
/// PAS que la session est invalide : on ne détruit jamais le token là-dessus.
class ApiNetworkException implements Exception {
  ApiNetworkException(this.cause);

  final Object cause;

  @override
  String toString() => 'ApiNetworkException($cause)';
}

/// Client HTTP minimal du backend Auryel : base URL, JSON, en-tête Bearer
/// optionnel, mapping d'erreurs typé. Aucune logique métier ici.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    String? baseUrl,
    this.timeout = const Duration(seconds: 15),
  }) : _http = httpClient ?? http.Client(),
       _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _http;
  final String _baseUrl;
  final Duration timeout;

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body, {
    String? bearer,
  }) {
    return _send(
      () => _http.post(
        _uri(path),
        headers: _headers(bearer: bearer, json: true),
        body: jsonEncode(body),
      ),
    );
  }

  Future<Map<String, dynamic>> postMultipartBytes(
    String path, {
    required String field,
    required String filename,
    required http.MediaType contentType,
    required List<int> bytes,
    required Map<String, String> fields,
    String? bearer,
  }) {
    return _send(() async {
      final request = http.MultipartRequest('POST', _uri(path))
        ..headers.addAll(_headers(bearer: bearer))
        ..fields.addAll(fields)
        ..files.add(
          http.MultipartFile.fromBytes(
            field,
            bytes,
            filename: filename,
            contentType: contentType,
          ),
        );
      final streamed = await _http.send(request).timeout(timeout);
      return http.Response.fromStream(streamed);
    });
  }

  Future<Map<String, dynamic>> patchJson(
    String path,
    Map<String, dynamic> body, {
    String? bearer,
  }) {
    return _send(
      () => _http.patch(
        _uri(path),
        headers: _headers(bearer: bearer, json: true),
        body: jsonEncode(body),
      ),
    );
  }

  Future<Map<String, dynamic>> getJson(String path, {String? bearer}) {
    return _send(
      () => _http.get(_uri(path), headers: _headers(bearer: bearer)),
    );
  }

  /// DELETE authentifié (suppression de compte B10). Même mapping d'erreurs que
  /// les autres verbes : 401 -> [ApiUnauthorizedException], réseau -> [ApiNetworkException],
  /// autre hors-2xx -> [ApiException]. Un corps vide (`204`) est accepté.
  Future<Map<String, dynamic>> deleteJson(String path, {String? bearer}) {
    return _send(
      () => _http.delete(_uri(path), headers: _headers(bearer: bearer)),
    );
  }

  /// GET « brut » pour le contenu distant conditionnel (cache HTTP) :
  /// renvoie statut + corps + `ETag`, et NE traite PAS le 304 comme une
  /// erreur. `ifNoneMatch` -> en-tête `If-None-Match`. 401 -> exception (comme
  /// les autres verbes) ; réseau -> [ApiNetworkException] ; 4xx/5xx (hors 401)
  /// -> [ApiRawResponse] avec le statut, à l'appelant de décider (le contenu
  /// distant ne doit jamais bloquer l'app).
  Future<ApiRawResponse> getRaw(
    String path, {
    String? bearer,
    String? ifNoneMatch,
  }) async {
    final headers = _headers(bearer: bearer);
    if (ifNoneMatch != null && ifNoneMatch.isNotEmpty) {
      headers['If-None-Match'] = ifNoneMatch;
    }
    final http.Response response;
    try {
      response = await _http.get(_uri(path), headers: headers).timeout(timeout);
    } on TimeoutException catch (e) {
      throw ApiNetworkException(e);
    } on SocketException catch (e) {
      throw ApiNetworkException(e);
    } on http.ClientException catch (e) {
      throw ApiNetworkException(e);
    } on HandshakeException catch (e) {
      throw ApiNetworkException(e);
    }
    if (response.statusCode == 401) {
      final decoded = _decode(response.body);
      throw ApiUnauthorizedException(
        code: decoded['error'] as String?,
        message: decoded['message'] as String?,
      );
    }
    return ApiRawResponse(
      statusCode: response.statusCode,
      body: response.statusCode == 304 ? const {} : _decode(response.body),
      etag: response.headers['etag'],
    );
  }

  void close() => _http.close();

  // ---------------------------------------------------------------------------

  Uri _uri(String path) => Uri.parse('$_baseUrl$path');

  Map<String, String> _headers({String? bearer, bool json = false}) {
    return {
      'Accept': 'application/json',
      if (json) 'Content-Type': 'application/json',
      if (bearer != null && bearer.isNotEmpty)
        'Authorization': 'Bearer $bearer',
    };
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
  ) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException catch (e) {
      throw ApiNetworkException(e);
    } on SocketException catch (e) {
      throw ApiNetworkException(e);
    } on http.ClientException catch (e) {
      throw ApiNetworkException(e);
    } on HandshakeException catch (e) {
      throw ApiNetworkException(e);
    }

    final decoded = _decode(response.body);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    final code = decoded['error'] as String?;
    final message = decoded['message'] as String?;
    if (response.statusCode == 401) {
      throw ApiUnauthorizedException(code: code, message: message);
    }
    if (response.statusCode == 402) {
      throw ApiNoCreditException(decoded, code: code, message: message);
    }
    if (response.statusCode == 403) {
      throw ApiForbiddenException(decoded, code: code, message: message);
    }
    throw ApiException(response.statusCode, code: code, message: message);
  }

  Map<String, dynamic> _decode(String body) {
    if (body.isEmpty) return const {};
    try {
      final parsed = jsonDecode(body);
      return parsed is Map<String, dynamic> ? parsed : {'data': parsed};
    } catch (_) {
      return const {};
    }
  }
}
