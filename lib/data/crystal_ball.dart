/// Lecture structurée renvoyée par le serveur pour l'expérience Boule de
/// cristal. La question reste privée au compte et n'est jamais envoyée aux
/// analytics.
class CrystalBallReading {
  const CrystalBallReading({
    required this.readingId,
    required this.question,
    required this.theme,
    required this.visionTitle,
    required this.vision,
    required this.interpretation,
    required this.guidance,
    required this.advisorId,
    required this.createdAt,
  });

  final String readingId;
  final String question;
  final String theme;
  final String visionTitle;
  final String vision;
  final String interpretation;
  final String guidance;
  final String advisorId;
  final DateTime createdAt;

  factory CrystalBallReading.fromJson(Map<String, dynamic> json) {
    return CrystalBallReading(
      readingId: (json['reading_id'] ?? '').toString(),
      question: (json['question'] ?? '').toString(),
      theme: (json['theme'] ?? '').toString(),
      visionTitle: (json['vision_title'] ?? '').toString(),
      vision: (json['vision'] ?? '').toString(),
      interpretation: (json['interpretation'] ?? '').toString(),
      guidance: (json['guidance'] ?? '').toString(),
      advisorId: (json['advisor_id'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}
