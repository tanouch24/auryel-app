import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Question restée « en suspens » (temps épuisé) au moment de partir payer.
///
/// VERSION WEB : le paiement Stripe recharge la page, l'écran de discussion
/// perd donc sa question en attente. Elle est gardée ici (par compte et par
/// consultation, 24 h au plus), puis relancée telle quelle (même clé
/// d'idempotence, même `teaser_id`) au retour `?paiement=ok`.
class PendingQuestion {
  const PendingQuestion({
    required this.userId,
    required this.guideKey,
    required this.message,
    required this.savedAt,
    this.consultationId,
    this.teaserId,
    this.idempotencyKey,
  });

  final String userId;
  final String? consultationId;
  final String guideKey;
  final String message;
  final String? teaserId;
  final String? idempotencyKey;
  final DateTime savedAt;

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'consultation_id': consultationId,
    'guide_key': guideKey,
    'message': message,
    'teaser_id': teaserId,
    'idempotency_key': idempotencyKey,
    'saved_at': savedAt.millisecondsSinceEpoch,
  };

  static PendingQuestion? fromJson(Object? raw) {
    if (raw is! Map) return null;
    String? s(String k) {
      final v = raw[k];
      return (v is String && v.trim().isNotEmpty) ? v : null;
    }

    final user = s('user_id');
    final guide = s('guide_key');
    final message = s('message');
    final at = raw['saved_at'];
    if (user == null || guide == null || message == null || at is! int) {
      return null;
    }
    return PendingQuestion(
      userId: user,
      consultationId: s('consultation_id'),
      guideKey: guide,
      message: message,
      teaserId: s('teaser_id'),
      idempotencyKey: s('idempotency_key'),
      savedAt: DateTime.fromMillisecondsSinceEpoch(at),
    );
  }
}

class PendingQuestionStore {
  const PendingQuestionStore();

  static const String key = 'web_pending_question';
  static const Duration lifetime = Duration(hours: 24);

  Future<void> save(PendingQuestion q) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(q.toJson()));
    } catch (_) {}
  }

  /// Lit ET efface la question de [userId] si elle a moins de 24 h (une
  /// reprise ne se fait qu'une fois). Autre compte ou trop vieille : effacée,
  /// `null`.
  Future<PendingQuestion?> take({required String userId, DateTime? now}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null) return null;
      await prefs.remove(key);
      final q = PendingQuestion.fromJson(jsonDecode(raw));
      if (q == null || q.userId != userId) return null;
      final age = (now ?? DateTime.now()).difference(q.savedAt);
      if (age.isNegative || age > lifetime) return null;
      return q;
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (_) {}
  }
}
