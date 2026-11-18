import 'chat_tirage.dart';
import 'content_recommendation.dart';

/// Message content is already transported as JSON text and persisted as-is.
/// There is no reliable legacy-format marker, so display must never guess
/// whether a literal `%XX` belongs to an URL or to an old encoded message.
String displayMessageContent(Object? raw) {
  return (raw ?? '').toString();
}

/// Portefeuille de temps de consultation renvoyé par le backend (bloc `time`
/// de `GET /api/consultation/state`, `POST /api/consultation/message` et du
/// corps d'un 402 `time_exhausted`).
///
/// TIMER-D.1 — c'est désormais LA SOURCE DE VÉRITÉ du temps disponible :
///   - `totalRemainingSeconds` = temps total exploitable (somme des buckets)
///   - `firstFree/premium/earned/purchased` = détail par bucket (1 h offerte /
///     Premium par période / temps gagné via le parcours / heures achetées).
///     Ordre de débit backend : first_free -> premium -> earned -> purchased.
///   - `windowActive` / `windowExpiresAt` = fenêtre d'activité de 5 min (le
///     backend facture le temps par tranche de 5 min ; cette fenêtre ne
///     détermine PAS si la consultation est « finie »).
///
/// On ne dérive JAMAIS le temps de `expiresAt - now` : `expiresAt` n'est plus
/// qu'une valeur de compat backend.
class ConsultationTimeState {
  const ConsultationTimeState({
    required this.firstFreeRemainingSeconds,
    required this.premiumRemainingSeconds,
    required this.purchasedRemainingSeconds,
    required this.totalRemainingSeconds,
    required this.windowActive,
    required this.windowExpiresAt,
    this.earnedRemainingSeconds = 0,
    this.repliesFree = 0,
    this.repliesPremium = 0,
    this.repliesPurchased = 0,
    this.repliesPerConsultation = 20,
    this.tirageCredits = 0,
  });

  /// 11/11/2026 (étape 5) : réponses du guide restantes (bloc `time.replies`
  /// du serveur). On vend des réponses : 15 par consultation, 3 offertes à
  /// l'arrivée, Premium = 5 consultations par mois. Débitées avant le temps.
  final int repliesFree;
  final int repliesPremium;
  final int repliesPurchased;
  final int repliesPerConsultation;

  /// 18/11/2026 : tirages écrits par le guide disponibles hors abonnement
  /// (achetés à 0,99 € ou offerts avec les consultations).
  final int tirageCredits;
  int get repliesTotal => repliesFree + repliesPremium + repliesPurchased;

  final int firstFreeRemainingSeconds;
  final int premiumRemainingSeconds;

  /// Temps gagné via le parcours bien-être (`earned_remaining_seconds`). Champ
  /// absent d'un backend ancien -> 0.
  final int earnedRemainingSeconds;
  final int purchasedRemainingSeconds;
  final int totalRemainingSeconds;
  final bool windowActive;
  final DateTime? windowExpiresAt;

  /// État « aucun temps » (utilisé pour un 402 `time_exhausted` sans bloc
  /// `time` exploitable, ou comme valeur neutre).
  static const empty = ConsultationTimeState(
    firstFreeRemainingSeconds: 0,
    premiumRemainingSeconds: 0,
    earnedRemainingSeconds: 0,
    purchasedRemainingSeconds: 0,
    totalRemainingSeconds: 0,
    windowActive: false,
    windowExpiresAt: null,
  );

  /// Crédit disponible : du temps OU des réponses (étape 5).
  bool get hasTime => totalRemainingSeconds > 0 || repliesTotal > 0;

  /// Somme des buckets (first_free + premium + earned + purchased) — filet si
  /// le backend n'envoie pas `total`.
  int get bucketSum =>
      firstFreeRemainingSeconds +
      premiumRemainingSeconds +
      earnedRemainingSeconds +
      purchasedRemainingSeconds;

  factory ConsultationTimeState.fromJson(Map<String, dynamic> json) {
    // A short-lived production compatibility response used
    // `welcome_seconds`/`welcome_remaining_seconds` for the same server
    // bucket. Accept those aliases only when the canonical key is absent;
    // the backend remains the authority and no welcome time is invented.
    final firstFreeRaw = json.containsKey('first_free_remaining_seconds')
        ? json['first_free_remaining_seconds']
        : (json.containsKey('welcome_remaining_seconds')
              ? json['welcome_remaining_seconds']
              : json['welcome_seconds']);
    final ff = _clampPos(_int(firstFreeRaw));
    final pr = _clampPos(_int(json['premium_remaining_seconds']));
    final ea = _clampPos(_int(json['earned_remaining_seconds']));
    final pu = _clampPos(_int(json['purchased_remaining_seconds']));
    final total = json.containsKey('total_remaining_seconds')
        ? _clampPos(_int(json['total_remaining_seconds']))
        : ff + pr + ea + pu;
    final r = json['replies'];
    final replies = r is Map<String, dynamic> ? r : const <String, dynamic>{};
    final perConsultation = _clampPos(_int(replies['per_consultation']));
    return ConsultationTimeState(
      repliesFree: _clampPos(_int(replies['free_remaining'])),
      repliesPremium: _clampPos(_int(replies['premium_remaining'])),
      repliesPurchased: _clampPos(_int(replies['purchased_remaining'])),
      repliesPerConsultation: perConsultation > 0 ? perConsultation : 20,
      tirageCredits: _clampPos(_int(replies['tirage_credits'])),
      firstFreeRemainingSeconds: ff,
      premiumRemainingSeconds: pr,
      earnedRemainingSeconds: ea,
      purchasedRemainingSeconds: pu,
      totalRemainingSeconds: total,
      windowActive: json['window_active'] == true,
      windowExpiresAt: _date(json['window_expires_at']),
    );
  }

  /// `null` quand la clé `time` est absente / n'est pas un objet : le backend
  /// distant peut être ANCIEN (avant le déploiement coordonné du modèle
  /// temps). L'appelant applique alors son fallback legacy — il ne doit PAS
  /// interpréter ça comme « 0 seconde ». Après le déploiement coordonné, le
  /// bloc `time` est toujours présent.
  static ConsultationTimeState? maybeFromJson(Object? raw) =>
      raw is Map<String, dynamic> ? ConsultationTimeState.fromJson(raw) : null;

  Map<String, dynamic> toJson() => {
    'first_free_remaining_seconds': firstFreeRemainingSeconds,
    'premium_remaining_seconds': premiumRemainingSeconds,
    'earned_remaining_seconds': earnedRemainingSeconds,
    'purchased_remaining_seconds': purchasedRemainingSeconds,
    'total_remaining_seconds': totalRemainingSeconds,
    'window_active': windowActive,
    'window_expires_at': windowExpiresAt?.toIso8601String(),
    'replies': {
      'free_remaining': repliesFree,
      'premium_remaining': repliesPremium,
      'purchased_remaining': repliesPurchased,
      'per_consultation': repliesPerConsultation,
      'tirage_credits': tirageCredits,
    },
  };
}

/// DTO d'une consultation renvoyée par `POST /api/consultation/message` /
/// `GET /api/consultation/state`.
class ConsultationDto {
  const ConsultationDto({
    required this.id,
    required this.advisorId,
    required this.startedAt,
    required this.expiresAt,
    required this.secondsRemaining,
    required this.creditSource,
    required this.openedNow,
  });

  final String id;

  /// Clé conseiller backend (`selena`…`raphael`) — SOURCE DE VÉRITÉ du header
  /// pendant la session, prime sur le conseiller du profil. Pendant une
  /// fenêtre d'activité, le backend FIGE ce conseiller même si le préféré
  /// local a changé : ne jamais présumer que c'est le préféré local.
  final String advisorId;
  final DateTime? startedAt;

  /// TIMER-D.1 — COMPAT UNIQUEMENT. Le backend renvoie encore `expires_at`
  /// (colonne NOT NULL, valeur = `started_at + 2 h`) mais elle n'est PLUS un
  /// cutoff : ne jamais l'utiliser pour décider si la consultation est active
  /// ni pour calculer le temps restant.
  final DateTime? expiresAt;

  /// TIMER-D.1 — vaut désormais `time.total_remaining_seconds` (portefeuille
  /// de temps TOTAL, tous buckets), et non plus `expiresAt - now`. Pas de
  /// décompte local seconde par seconde sur ce total.
  final int secondsRemaining;

  /// `"time"` pour une consultation ouverte par le moteur temps.
  final String creditSource;
  final bool openedNow;

  factory ConsultationDto.fromJson(Map<String, dynamic> json) =>
      ConsultationDto(
        id: (json['id'] ?? '').toString(),
        advisorId: (json['advisor_id'] ?? '').toString(),
        startedAt: _date(json['started_at']),
        expiresAt: _date(json['expires_at']),
        secondsRemaining: _int(json['seconds_remaining']),
        creditSource: (json['credit_source'] ?? '').toString(),
        openedNow: json['opened_now'] == true,
      );
}

/// J6 — résumé d'un fil de discussion pour l'écran « Consultations en cours »
/// (`GET /api/consultation/list`). Modèle V1 : UN fil par conseiller.
///
/// Parsing tolérant : `id` et `advisor_id` sont REQUIS (une entrée sans eux est
/// inexploitable) ; `started_at` / `last_activity_at` ne sont parsés que s'ils
/// portent une date valide ; `preview` absent / vide -> `null` (jamais de
/// crash). `window_active` faux par défaut.
class ConsultationSummaryDto {
  const ConsultationSummaryDto({
    required this.id,
    required this.advisorId,
    required this.startedAt,
    required this.lastActivityAt,
    required this.windowActive,
    required this.preview,
  });

  final String id;
  final String advisorId;
  final DateTime? startedAt;
  final DateTime? lastActivityAt;
  final bool windowActive;

  /// Extrait du dernier message du fil — `null` si le backend n'en fournit pas.
  final String? preview;

  /// `null` si l'entrée est inexploitable (`id` ou `advisor_id` absent) : la
  /// couche API filtre alors la ligne au lieu de lever (même esprit que
  /// [ConsultationMessagesResponse.fromJson]).
  static ConsultationSummaryDto? tryFromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = (raw['id'] ?? '').toString();
    final advisorId = (raw['advisor_id'] ?? '').toString();
    if (id.isEmpty || advisorId.isEmpty) return null;
    final preview = raw['preview'];
    return ConsultationSummaryDto(
      id: id,
      advisorId: advisorId,
      startedAt: _date(raw['started_at']),
      lastActivityAt: _date(raw['last_activity_at']),
      windowActive: raw['window_active'] == true,
      preview: (preview is String && preview.isNotEmpty) ? preview : null,
    );
  }

  /// Liste depuis le corps `{ "consultations": [ … ] }`. Les entrées
  /// inexploitables (voir [tryFromJson]) sont ignorées.
  static List<ConsultationSummaryDto> listFromJson(Map<String, dynamic> json) {
    final raw = json['consultations'];
    if (raw is! List) return const [];
    return raw
        .map(ConsultationSummaryDto.tryFromJson)
        .whereType<ConsultationSummaryDto>()
        .toList(growable: false);
  }
}

/// Un message d'historique renvoyé par `GET /api/consultation/messages`.
class ConsultationMessageDto {
  const ConsultationMessageDto({
    required this.role,
    required this.content,
    required this.timestamp,
    this.messageId,
    this.llmStatus,
    this.recommendation,
    this.tirage,
  });

  /// `user` ou `assistant`. Toute autre valeur est traitée côté UI comme
  /// « conseiller » (bulle gauche) — jamais comme un message utilisateur.
  final String role;
  final String content;
  final DateTime? timestamp;

  /// Identifiant stable du message côté backend (`message_id`, ou `id` en
  /// repli). `null` pour une réponse ANCIENNE d'un backend qui ne l'expose pas
  /// encore — l'UI reste fonctionnelle, le signalement retombe sur le
  /// `consultation_id`.
  final String? messageId;

  /// `llm_status` — état de génération LLM de la réponse assistant (ex.
  /// `ok`, `fallback`, `error`). `null` si absent / non pertinent (message
  /// utilisateur, backend ancien).
  final String? llmStatus;
  final ContentRecommendation? recommendation;

  /// Tirage de cartes montré avant le texte (messages du guide).
  final ChatTirage? tirage;

  bool get isUser => role == 'user';

  factory ConsultationMessageDto.fromJson(Map<String, dynamic> json) {
    ContentRecommendation? recommendation;
    try {
      if (json['recommendation'] != null) {
        recommendation = ContentRecommendation.tryFromJson(
          json['recommendation'],
        );
      }
    } on FormatException {
      recommendation = null;
    }
    return ConsultationMessageDto(
      role: (json['role'] ?? '').toString(),
      content: displayMessageContent(json['content']),
      timestamp: _date(json['timestamp']),
      messageId: _str(json['message_id']) ?? _str(json['id']),
      llmStatus: _str(json['llm_status']),
      recommendation: recommendation,
      tirage: ChatTirage.fromMessageJson(json),
    );
  }
}

/// Réponse 200 de `GET /api/consultation/messages`. Lecture seule : aucun
/// crédit consommé, aucun appel LLM, aucun POST. `consultationId` vaut `null`
/// quand le backend n'a aucune consultation rattachée à renvoyer.
class ConsultationMessagesResponse {
  const ConsultationMessagesResponse({
    required this.consultationId,
    required this.messages,
  });

  final String? consultationId;
  final List<ConsultationMessageDto> messages;

  factory ConsultationMessagesResponse.fromJson(Map<String, dynamic> json) {
    final rawId = json['consultation_id'];
    final rawList = json['messages'];
    return ConsultationMessagesResponse(
      consultationId: (rawId is String && rawId.isNotEmpty) ? rawId : null,
      messages: rawList is List
          ? rawList
                .whereType<Map<String, dynamic>>()
                .map(ConsultationMessageDto.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

/// DTO du quota de consultations.
class QuotaDto {
  const QuotaDto({
    required this.isPremium,
    required this.monthlyLimit,
    required this.monthlyUsed,
    required this.monthlyRemaining,
    required this.earnedAvailable,
    this.questionsAvailable = 0,
    required this.periodStart,
    required this.periodEnd,
    this.firstFreeAvailable = false,
    this.distress = false,
  });

  final bool isPremium;
  final int monthlyLimit;
  final int monthlyUsed;
  final int monthlyRemaining;
  final int earnedAvailable;
  final int questionsAvailable;
  final DateTime? periodStart;
  final DateTime? periodEnd;

  /// `first_free_available` du backend : `true` tant que la 1re consultation
  /// offerte (1×/compte, à vie) n'a pas été consommée. Absent des anciennes
  /// réponses / fixtures -> `false` (comportement sûr : pas de gratuite).
  final bool firstFreeAvailable;

  /// `distress` du backend : `true` quand l'utilisateur est en détresse.
  /// Lu de façon tolérante (absent -> `false`). Quand il vaut `true`, l'app
  /// masque toute promotion (offre exceptionnelle, prix barré, badge) et
  /// affiche une ligne d'aide (3114).
  final bool distress;

  /// SHIM DE COMPAT UI. `monthlyLimit` vaut 8 = HEURES Premium / mois, PAS un
  /// nombre de consultations. `monthlyRemaining` / `monthlyUsed` ne pilotent
  /// PLUS l'accès au chat (c'est `ConsultationTimeState.totalRemainingSeconds`
  /// qui décide). Gardé parsé pour les écrans existants uniquement.
  static const empty = QuotaDto(
    isPremium: false,
    monthlyLimit: 0,
    monthlyUsed: 0,
    monthlyRemaining: 0,
    earnedAvailable: 0,
    questionsAvailable: 0,
    periodStart: null,
    periodEnd: null,
  );

  factory QuotaDto.fromJson(Map<String, dynamic> json) => QuotaDto(
    isPremium: json['is_premium'] == true,
    monthlyLimit: _int(json['monthly_limit']),
    monthlyUsed: _int(json['monthly_used']),
    monthlyRemaining: _int(json['monthly_remaining']),
    earnedAvailable: _int(json['earned_available']),
    questionsAvailable: _int(
      json['questions_available'] ??
          (json['rewarded'] is Map
              ? json['rewarded']['questions_available']
              : 0),
    ),
    periodStart: _date(json['period_start']),
    periodEnd: _date(json['period_end']),
    firstFreeAvailable: json['first_free_available'] == true,
    distress: json['distress'] == true,
  );

  Map<String, dynamic> toJson() => {
    'is_premium': isPremium,
    'monthly_limit': monthlyLimit,
    'monthly_used': monthlyUsed,
    'monthly_remaining': monthlyRemaining,
    'earned_available': earnedAvailable,
    'questions_available': questionsAvailable,
    'period_start': periodStart?.toIso8601String(),
    'period_end': periodEnd?.toIso8601String(),
    'first_free_available': firstFreeAvailable,
    'distress': distress,
  };
}

/// Réponse 200 de `POST /api/consultation/message`.
class ConsultationMessageResponse {
  const ConsultationMessageResponse({
    required this.reply,
    required this.consultation,
    required this.quota,
    this.time,
    this.replyMessageId,
    this.llmStatus,
    this.recommendation,
    this.tirage,
  });

  final String reply;
  final ConsultationDto? consultation;
  final QuotaDto quota;

  /// TIMER-D.1 — bloc `time` (source de vérité). `null` si le backend distant
  /// est encore ancien (fallback legacy côté contrôleur).
  final ConsultationTimeState? time;

  /// Identifiant stable de LA réponse assistant renvoyée dans `reply`. Sert à
  /// cibler le signalement (`POST /api/app/ai/report { message_id }`).
  ///
  /// Parsing TOLÉRANT : `message_id` à la racine, sinon `message.message_id` /
  /// `message.id` si le backend imbrique la réponse dans un objet `message`.
  /// `null` si aucune de ces formes n'est présente (backend ancien) — le
  /// signalement retombe alors sur `consultation_id`.
  final String? replyMessageId;

  /// `llm_status` de la réponse assistant (racine ou `message.llm_status`).
  /// `null` si absent.
  final String? llmStatus;
  final ContentRecommendation? recommendation;

  /// Tirage de cartes de la réponse (racine ou `message.tirage`).
  final ChatTirage? tirage;

  factory ConsultationMessageResponse.fromJson(Map<String, dynamic> json) {
    final c = json['consultation'];
    final q = json['quota'];
    final m = json['message'];
    final msg = m is Map<String, dynamic> ? m : const <String, dynamic>{};
    ContentRecommendation? recommendation;
    try {
      if (json['recommendation'] != null) {
        recommendation = ContentRecommendation.tryFromJson(
          json['recommendation'],
        );
      }
    } on FormatException {
      recommendation = null;
    }
    return ConsultationMessageResponse(
      reply: (json['reply'] ?? '').toString(),
      consultation: c is Map<String, dynamic>
          ? ConsultationDto.fromJson(c)
          : null,
      quota: q is Map<String, dynamic> ? QuotaDto.fromJson(q) : QuotaDto.empty,
      time: ConsultationTimeState.maybeFromJson(json['time']),
      replyMessageId:
          _str(json['message_id']) ??
          _str(msg['message_id']) ??
          _str(msg['id']),
      llmStatus: _str(json['llm_status']) ?? _str(msg['llm_status']),
      recommendation: recommendation,
      tirage:
          ChatTirage.fromMessageJson(json) ?? ChatTirage.fromMessageJson(msg),
    );
  }
}

/// Réponse 200 de `GET /api/consultation/state` (F4). Lecture seule : aucun
/// crédit consommé, `consultation` vaut `null` s'il n'y a pas de session active.
class ConsultationStateResponse {
  const ConsultationStateResponse({
    required this.consultation,
    required this.quota,
    this.time,
  });

  final ConsultationDto? consultation;
  final QuotaDto quota;

  /// TIMER-D.1 — bloc `time` (source de vérité). `null` si backend ancien.
  final ConsultationTimeState? time;

  factory ConsultationStateResponse.fromJson(Map<String, dynamic> json) {
    final c = json['consultation'];
    final q = json['quota'];
    final rawTime = json['time'];
    // Compatibilité avec la courte période où le backend exposait le bucket
    // bienvenue au niveau racine. On ne synthétise rien : ces valeurs doivent
    // être présentes dans la réponse serveur et les clés canoniques restent
    // prioritaires dès que le bloc `time` existe.
    final timeJson = rawTime is Map<String, dynamic>
        ? rawTime
        : {
            if (json.containsKey('welcome_seconds'))
              'first_free_remaining_seconds': json['welcome_seconds'],
            if (json.containsKey('welcome_remaining_seconds'))
              'first_free_remaining_seconds': json['welcome_remaining_seconds'],
            if (json.containsKey('consultation_seconds'))
              'total_remaining_seconds': json['consultation_seconds'],
          };
    return ConsultationStateResponse(
      consultation: c is Map<String, dynamic>
          ? ConsultationDto.fromJson(c)
          : null,
      quota: q is Map<String, dynamic> ? QuotaDto.fromJson(q) : QuotaDto.empty,
      time: timeJson.isEmpty ? null : ConsultationTimeState.fromJson(timeJson),
    );
  }
}

int _int(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? 0;
}

int _clampPos(int v) => v < 0 ? 0 : v;

DateTime? _date(Object? v) =>
    (v is String && v.isNotEmpty) ? DateTime.tryParse(v) : null;

/// Chaîne non vide, sinon `null`. Fail-safe : n'accepte QUE des `String`
/// (les identifiants backend en sont), jamais de coercion depuis un nombre /
/// objet.
String? _str(Object? v) => (v is String && v.isNotEmpty) ? v : null;
