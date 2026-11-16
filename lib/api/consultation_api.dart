import 'dart:async';

import 'api_client.dart';
import '../data/consultation.dart';
import '../data/consultation_recap.dart';
import '../data/accueil_jeux.dart';

/// Endpoint de consultation (F3/F4). Réutilise l'[ApiClient] F1 — aucun second
/// client HTTP.
///
///   POST /api/consultation/message    (Bearer) { "message", "consultation_id"?, "tirage_id"? }
///   POST /api/consultation/open       (Bearer) { "advisor_id" }              — J6
///   GET  /api/consultation/state      (Bearer)  — lecture seule, F4
///   GET  /api/consultation/messages   (Bearer)  — lecture seule, historique
///   GET  /api/consultation/list       (Bearer)  — lecture seule, tous les fils — J6
///   GET  /api/consultation/recap      (Bearer)  — « Ce qu'on retient » (01/11/2026)
///   GET  /api/consultation/journal    (Bearer)  — journal des séances
///   POST /api/consultation/journal/<id>/outcome, POST /api/consultation/feedback
///
/// T3 : `tirageId` optionnel. Fourni, il ajoute `tirage_id` au body (contexte
/// tirage injecté serveur AVANT toute consommation de crédit). Absent, le body
/// est EXACTEMENT `{ "message": ... }` — comportement historique inchangé.
///
/// J6 : `consultationId` optionnel sur [sendMessage] / [getMessages] — cible un
/// fil précis (une discussion par conseiller). Absent -> comportement legacy
/// (fil le plus récent, choisi par le backend). Les écrans existants
/// (ChatScreen) restent compatibles tant que J6-F2 n'a pas migré leurs appels.
///
/// Erreurs propagées telles quelles par [ApiClient] :
///  - 401 -> [ApiUnauthorizedException]  (purge session + retour login)
///  - 402 -> [ApiNoCreditException]       (mur Premium, `body['quota']`)
///  - réseau / timeout / TLS -> [ApiNetworkException]
///  - 5xx / autre -> [ApiException]
class ConsultationApi {
  ConsultationApi(this._client);

  final ApiClient _client;

  Future<ConsultationMessageResponse> sendMessage({
    required String bearer,
    required String message,
    String? consultationId,
    String? tirageId,
    String? explorerContextId,
    String? idempotencyKey,
    bool rewardedMicro = false,
    String? teaserId,
  }) async {
    // Jeux d'accueil : joints une seule fois, au 1er message réussi.
    final accueil = AccueilJeuxStore.aEnvoyer();
    final json = await _client.postJson(
      '/api/consultation/message',
      {
        'message': message,
        'accueil': ?accueil,
        if (consultationId != null && consultationId.isNotEmpty)
          'consultation_id': consultationId,
        if (tirageId != null && tirageId.isNotEmpty) 'tirage_id': tirageId,
        if (explorerContextId != null && explorerContextId.isNotEmpty)
          'explorer_context_id': explorerContextId,
        if (idempotencyKey != null && idempotencyKey.isNotEmpty)
          'idempotency_key': idempotencyKey,
        if (rewardedMicro) 'response_mode': 'rewarded_micro',
        if (teaserId != null && teaserId.isNotEmpty) 'teaser_id': teaserId,
      },
      bearer: bearer,
      timeout: ApiClient.aiTimeout,
    );
    final reponse = ConsultationMessageResponse.fromJson(json);
    if (accueil != null) unawaited(AccueilJeuxStore.marquerEnvoye());
    return reponse;
  }

  /// Réponse en suspens (09/10/2026) : temps épuisé -> le serveur renvoie la
  /// 1re phrase de la réponse du guide (jamais le reste). Une fois par jour.
  Future<ConsultationTeaser> fetchTeaser({
    required String bearer,
    required String message,
  }) async {
    final json = await _client.postJson(
      '/api/consultation/teaser',
      {'message': message},
      bearer: bearer,
      timeout: ApiClient.aiTimeout,
    );
    return ConsultationTeaser.fromJson(json);
  }

  /// État courant de la consultation active + quota. Aucun crédit consommé,
  /// aucun appel LLM côté serveur.
  Future<ConsultationStateResponse> getState({required String bearer}) async {
    final json = await _client.getJson(
      '/api/consultation/state',
      bearer: bearer,
    );
    return ConsultationStateResponse.fromJson(json);
  }

  /// Historique des messages. J6 : `consultationId` fourni -> messages de CE fil
  /// (`?consultation_id=<uuid>`). Absent -> fil le plus récent (legacy). Lecture
  /// seule : aucun crédit, aucun appel LLM, aucun POST.
  Future<ConsultationMessagesResponse> getMessages({
    required String bearer,
    String? consultationId,
  }) async {
    final path = (consultationId != null && consultationId.isNotEmpty)
        ? '/api/consultation/messages?consultation_id='
              '${Uri.encodeQueryComponent(consultationId)}'
        : '/api/consultation/messages';
    final json = await _client.getJson(path, bearer: bearer);
    return ConsultationMessagesResponse.fromJson(json);
  }

  /// J6 — TOUS les fils de discussion de l'utilisateur (un par conseiller),
  /// triés « le plus récemment actif d'abord » côté backend. Lecture seule :
  /// aucun crédit, aucun débit, aucun POST, aucun cutoff `expires_at`.
  Future<List<ConsultationSummaryDto>> listConsultations({
    required String bearer,
  }) async {
    final json = await _client.getJson(
      '/api/consultation/list',
      bearer: bearer,
    );
    return ConsultationSummaryDto.listFromJson(json);
  }

  /// J6 — ouvre (ou REPREND) la discussion avec `advisorId`. Le backend renvoie
  /// le fil EXISTANT s'il y en a un pour ce conseiller, sinon en crée un NEUF
  /// (`consultation.opened_now`). Ne consomme aucun temps, n'ouvre aucune
  /// fenêtre facturable, ne modifie PAS le conseiller préféré du profil.
  Future<ConsultationDto> openConsultation({
    required String bearer,
    required String advisorId,
  }) async {
    final json = await _client.postJson('/api/consultation/open', {
      'advisor_id': advisorId,
    }, bearer: bearer);
    final c = json['consultation'];
    if (c is! Map<String, dynamic>) {
      throw ApiException(200, message: 'open: réponse sans objet consultation');
    }
    return ConsultationDto.fromJson(c);
  }

  /// « Ce qu'on retient » de la séance du jour sur ce fil ; `null` si la
  /// séance est trop courte ou en détresse (aucun résumé).
  Future<ConsultationRecap?> getRecap({
    required String bearer,
    required String consultationId,
  }) async {
    final json = await _client.getJson(
      '/api/consultation/recap?consultation_id='
      '${Uri.encodeQueryComponent(consultationId)}',
      bearer: bearer,
      timeout: ApiClient.aiTimeout,
    );
    return ConsultationRecap.tryFromJson(json['recap']);
  }

  /// Journal des séances (50 plus récentes, tous guides).
  Future<List<ConsultationRecap>> getJournal({required String bearer}) async {
    final json = await _client.getJson(
      '/api/consultation/journal',
      bearer: bearer,
    );
    return [
      for (final e in (json['entries'] as List?) ?? const [])
        ?ConsultationRecap.tryFromJson(e),
    ];
  }

  /// « C'est arrivé ? » : `yes` / `partly` / `no`, ou `null` pour effacer.
  Future<void> setRecapOutcome({
    required String bearer,
    required String recapId,
    required String? outcome,
  }) async {
    await _client.postJson(
      '/api/consultation/journal/${Uri.encodeComponent(recapId)}/outcome',
      {'outcome': outcome},
      bearer: bearer,
    );
  }

  /// « Ça t'a aidé ? » en fin de séance (suivi de la qualité des guides).
  Future<void> sendFeedback({
    required String bearer,
    required String consultationId,
    required bool helpful,
  }) async {
    await _client.postJson('/api/consultation/feedback', {
      'consultation_id': consultationId,
      'helpful': helpful,
    }, bearer: bearer);
  }

  Future<void> recordRecommendationEvent({
    required String bearer,
    required String recommendationId,
    required String event,
  }) async {
    await _client.postJson(
      '/api/app/content-recommendations/$recommendationId/event',
      {'event': event},
      bearer: bearer,
    );
  }
}

/// Aperçu d'une réponse verrouillée : seule la 1re phrase est connue.
class ConsultationTeaser {
  const ConsultationTeaser({
    required this.eligible,
    this.teaserId,
    this.firstSentence,
  });

  final bool eligible;
  final String? teaserId;
  final String? firstSentence;

  factory ConsultationTeaser.fromJson(Map<String, dynamic> json) {
    final id = json['teaser_id']?.toString();
    final first = json['first_sentence']?.toString();
    final ok =
        json['eligible'] == true &&
        id != null &&
        id.isNotEmpty &&
        first != null &&
        first.isNotEmpty;
    return ConsultationTeaser(
      eligible: ok,
      teaserId: ok ? id : null,
      firstSentence: ok ? first : null,
    );
  }
}
