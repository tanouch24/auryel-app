/// « Ce qu'on retient » d'une séance (01/11/2026) : 2 ou 3 phrases du guide,
/// une entrée par fil et par jour (Paris). Le journal des consultations est
/// la liste de ces entrées ; on peut y noter plus tard si c'est arrivé.
///
///   GET  /api/consultation/recap?consultation_id=<uuid>
///   GET  /api/consultation/journal
///   POST /api/consultation/journal/<id>/outcome  { "outcome" }
///   POST /api/consultation/feedback              { "consultation_id", "helpful" }
class ConsultationRecap {
  const ConsultationRecap({
    required this.id,
    required this.consultationId,
    required this.advisorId,
    required this.day,
    required this.points,
    this.createdAt,
    this.outcome,
  });

  final String id;
  final String consultationId;
  final String advisorId;

  /// Jour de Paris de la séance (« 2026-11-01 »).
  final String day;
  final List<String> points;
  final DateTime? createdAt;

  /// `yes` / `partly` / `no`, ou `null` tant que rien n'est noté.
  final String? outcome;

  static const outcomes = ['yes', 'partly', 'no'];

  static ConsultationRecap? tryFromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final points = [
      for (final p in (json['points'] as List?) ?? const [])
        if (p is String && p.trim().isNotEmpty) p.trim(),
    ];
    final id = (json['id'] ?? '').toString();
    if (id.isEmpty || points.isEmpty) return null;
    final outcome = json['outcome']?.toString();
    return ConsultationRecap(
      id: id,
      consultationId: (json['consultation_id'] ?? '').toString(),
      advisorId: (json['advisor_id'] ?? '').toString(),
      day: (json['day'] ?? '').toString(),
      points: points,
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()),
      outcome: outcomes.contains(outcome) ? outcome : null,
    );
  }

  ConsultationRecap withOutcome(String? value) => ConsultationRecap(
    id: id,
    consultationId: consultationId,
    advisorId: advisorId,
    day: day,
    points: points,
    createdAt: createdAt,
    outcome: value,
  );
}
