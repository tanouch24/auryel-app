/// Types logiques de notification Auryel. La valeur `wire` est celle envoyée
/// par le backend dans `data.type`. Toute valeur absente/inconnue -> [unknown]
/// (ignorée proprement, jamais de crash).
enum NotificationType {
  dailyThought(wire: 'daily_thought'),
  dailyMeditation(wire: 'daily_meditation'),
  personalGuidance(wire: 'personal_guidance'),
  weeklySleep(wire: 'weekly_sleep'),
  wellbeingDaily(wire: 'wellbeing_daily'),
  wellbeingSession(wire: 'wellbeing_session'),
  ebookMonthly(wire: 'ebook_monthly'),

  /// Relance « offre exceptionnelle » (09/10/2026) : ouvre la page Premium.
  premiumOffer(wire: 'premium_offer'),

  /// Notification « question offerte » : ouvre la roue (09/10/2026).
  giftQuestion(wire: 'gift_question'),

  /// Roue en réponses envoyée depuis Auryel Control (21/11/2026) : ouvre la
  /// roue du droit `grant_id` (+1, +2 ou +3 réponses).
  giftWheel(wire: 'gift_wheel'),

  /// Pleine / nouvelle lune : ouvre Bien-être (« Ton ciel du jour »).
  moonPhase(wire: 'moon_phase'),

  /// « Une amie a peut-être besoin de cette pensée aujourd'hui » (22/10/2026) :
  /// ouvre directement la feuille de partage de la pensée du jour (TikTok,
  /// Instagram, WhatsApp…). Jamais en détresse (cf. MainNavShell).
  shareThought(wire: 'share_thought'),

  /// Expérience du jour de l'Explorer (11/11/2026) : ouvre l'Explorer.
  dailyExplorer(wire: 'daily_explorer'),

  /// Un dimanche sur deux (18/11/2026) : « Avis de recherche gratuit
  /// aujourd'hui », ouvre l'onglet Tirages.
  avisGratuit(wire: 'avis_gratuit'),

  /// Après la création du compte depuis la page web (18/11/2026) :
  /// « Voir mon résultat », ouvre le résultat du tirage web.
  resultatWeb(wire: 'resultat_web'),
  unknown(wire: '');

  const NotificationType({required this.wire});

  final String wire;

  static NotificationType fromWire(String? raw) {
    final v = (raw ?? '').trim();
    for (final t in NotificationType.values) {
      if (t != NotificationType.unknown && t.wire == v) return t;
    }
    return NotificationType.unknown;
  }
}

/// Charge utile normalisée d'une notification. Seul [type] compte pour le
/// routing V1 ; les autres champs sont facultatifs et tolérants (une clé
/// absente ou d'un type inattendu est ignorée, jamais une exception).
class NotificationPayload {
  const NotificationPayload({
    required this.type,
    this.title,
    this.body,
    this.consultationId,
    this.advisor,
    this.contentId,
    this.raw = const {},
  });

  final NotificationType type;
  final String? title;
  final String? body;
  final String? consultationId;
  final String? advisor;
  final String? contentId;

  /// Données brutes reçues (diagnostic / évolutions). Jamais loggées telles
  /// quelles en production.
  final Map<String, Object?> raw;

  bool get isActionable => type != NotificationType.unknown;

  /// Droit de roue porté par une notification `gift_wheel` (sinon `null`).
  String? get grantId {
    final v = raw['grant_id']?.toString().trim();
    return v == null || v.isEmpty ? null : v;
  }

  /// Construit depuis le bloc `data` d'un message FCM (ou tout `Map` équivalent).
  /// `null` / map vide -> payload [NotificationType.unknown] (aucun crash).
  factory NotificationPayload.fromData(Map<String, Object?>? data) {
    final d = data ?? const <String, Object?>{};
    String? str(String key) {
      final v = d[key];
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    return NotificationPayload(
      type: NotificationType.fromWire(str('type')),
      title: str('title'),
      body: str('body'),
      consultationId: str('consultation_id'),
      advisor: str('advisor'),
      contentId: str('content_id'),
      raw: Map<String, Object?>.unmodifiable(d),
    );
  }

  @override
  String toString() => 'NotificationPayload(${type.name})';
}
