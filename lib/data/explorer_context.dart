import '../config/app_mode.dart';

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'tirage.dart';

/// Contexte d'une expérience Explorer : distinct d'un message et de la
/// mémoire relationnelle. Il est borné à un compte + un guide et ne contient
/// pas le texte d'une conversation.
class ExplorerContext {
  const ExplorerContext({
    required this.sourceType,
    required this.sourceId,
    required this.userId,
    required this.advisorId,
    required this.createdAt,
    required this.title,
    required this.summary,
    this.payload = const <String, String>{},
  });

  final String sourceType;
  final String sourceId;
  final String userId;
  final String advisorId;
  final DateTime createdAt;
  final String title;
  final String summary;
  final Map<String, String> payload;

  /// Un contexte reste proposé pendant 7 jours, puis doit être recréé depuis
  /// l'expérience. Cette règle évite une injection implicite indéfinie.
  bool isExpired({DateTime? now}) =>
      (now ?? DateTime.now()).toUtc().difference(createdAt.toUtc()) >=
      const Duration(days: 7);

  Map<String, dynamic> toJson() => {
    'source_type': sourceType,
    'source_id': sourceId,
    'user_id': userId,
    'advisor_id': advisorId,
    'created_at': createdAt.toUtc().toIso8601String(),
    'title': title,
    'summary': summary,
    'payload': payload,
  };

  factory ExplorerContext.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload'];
    return ExplorerContext(
      sourceType: (json['source_type'] ?? '').toString(),
      sourceId: (json['source_id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      advisorId: (json['advisor_id'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      title: (json['title'] ?? '').toString(),
      summary: (json['summary'] ?? '').toString(),
      payload: rawPayload is Map
          ? rawPayload.map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            )
          : const <String, String>{},
    );
  }

  factory ExplorerContext.fromTirage({
    required TirageResult result,
    required String userId,
    required String advisorId,
  }) => ExplorerContext(
    sourceType: 'tarot',
    sourceId: result.tirageId,
    userId: userId,
    advisorId: advisorId,
    createdAt: result.createdAt,
    title: pourIphone('Tirage de Tarot', 'Cartes de réflexion'),
    summary: pourIphone(
      'Un tirage de Tarot est disponible pour cette conversation.',
      'Tes cartes de réflexion sont disponibles pour cette conversation.',
    ),
    payload: {'tirage_id': result.tirageId},
  );

  factory ExplorerContext.fromCrystalBall({
    required String readingId,
    required String userId,
    required String advisorId,
    required DateTime createdAt,
    required String theme,
  }) => ExplorerContext(
    sourceType: 'crystal_ball',
    sourceId: readingId,
    userId: userId,
    advisorId: advisorId,
    createdAt: createdAt,
    title: 'Lecture Boule de cristal',
    summary:
        'Une lecture Boule de cristal est disponible pour cette conversation.',
    payload: {'crystal_reading_id': readingId, 'theme': theme},
  );

  factory ExplorerContext.fromStructuredReading({
    required String sourceType,
    required String readingId,
    required String userId,
    required String advisorId,
    required DateTime createdAt,
    required String title,
    required String summary,
  }) => ExplorerContext(
    sourceType: sourceType,
    sourceId: readingId,
    userId: userId,
    advisorId: advisorId,
    createdAt: createdAt,
    title: title,
    summary: summary,
    payload: {'explorer_reading_id': readingId, 'experience_type': sourceType},
  );

  bool get isValid =>
      sourceType.isNotEmpty &&
      sourceId.isNotEmpty &&
      userId.isNotEmpty &&
      advisorId.isNotEmpty &&
      title.isNotEmpty &&
      summary.isNotEmpty;
}

class ExplorerContextStore {
  static const _keyPrefix = 'auryel_explorer_context_v1:';

  String _key(String userId, String advisorId) =>
      '$_keyPrefix${Uri.encodeComponent(userId)}:${Uri.encodeComponent(advisorId)}';

  Future<void> save(ExplorerContext context) async {
    if (!context.isValid) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(context.userId, context.advisorId),
      jsonEncode(context.toJson()),
    );
  }

  Future<ExplorerContext?> load({
    required String userId,
    required String advisorId,
    DateTime? now,
  }) async {
    if (userId.isEmpty || advisorId.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString(_key(userId, advisorId));
    if (encoded == null) return null;
    try {
      final context = ExplorerContext.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );
      if (!context.isValid || context.isExpired(now: now)) {
        await clear(userId: userId, advisorId: advisorId);
        return null;
      }
      if (context.userId != userId || context.advisorId != advisorId) {
        return null;
      }
      return context;
    } catch (_) {
      await clear(userId: userId, advisorId: advisorId);
      return null;
    }
  }

  Future<void> clear({
    required String userId,
    required String advisorId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(userId, advisorId));
  }
}
