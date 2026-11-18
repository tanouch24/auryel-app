import '../config/app_mode.dart';

class StructuredExplorerReading {
  const StructuredExplorerReading({
    required this.readingId,
    required this.experienceType,
    required this.advisorId,
    required this.input,
    required this.result,
    required this.createdAt,
  });

  final String readingId;
  final String experienceType;
  final String advisorId;
  final Map<String, dynamic> input;
  final Map<String, dynamic> result;
  final DateTime createdAt;

  factory StructuredExplorerReading.fromJson(Map<String, dynamic> json) {
    final input = json['input'];
    final result = json['result'];
    return StructuredExplorerReading(
      readingId: (json['reading_id'] ?? '').toString(),
      experienceType: (json['experience_type'] ?? '').toString(),
      advisorId: (json['advisor_id'] ?? '').toString(),
      input: input is Map
          ? Map<String, dynamic>.from(input)
          : const <String, dynamic>{},
      result: result is Map
          ? Map<String, dynamic>.from(result)
          : const <String, dynamic>{},
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  String value(String key) => (result[key] ?? '').toString();
}

class PalmReadingPresentation {
  const PalmReadingPresentation({
    required this.hook,
    required this.sections,
    required this.guideQuestion,
  });

  final String hook;
  final List<(String, String)> sections;
  final String guideQuestion;

  factory PalmReadingPresentation.fromResult(Map<String, dynamic> result) {
    final hook = (result['hook'] ?? '').toString().trim();
    final reading = result['reading'];
    final sections = <(String, String)>[];
    final entries = const [
      ('TA LIGNE DE CŒUR', 'heart_line'),
      ('TA LIGNE DE TÊTE', 'head_line'),
      ('TA LIGNE DE VIE', 'life_line'),
      ('CE QUI RESSORT DE TA MAIN', 'synthesis'),
    ];
    if (reading is Map) {
      for (final (title, key) in entries) {
        final text = (reading[key] ?? '').toString().trim();
        if (text.isNotEmpty) sections.add((title, text));
      }
      return PalmReadingPresentation(
        hook: hook,
        sections: List.unmodifiable(sections),
        guideQuestion: (reading['guide_question'] ?? '').toString().trim(),
      );
    }

    // Backward-compatible view of saved results from the previous schema.
    final legacy = result['interpretation'];
    if (legacy is Map) {
      for (final (title, key) in [
        ...entries.take(3),
        ('CE QUI RESSORT DE TA MAIN', 'overall'),
      ]) {
        final text = (legacy[key] ?? '').toString().trim();
        if (text.isNotEmpty && !_isPlaceholder(text)) {
          sections.add((title, text));
        }
      }
    }
    if (sections.isEmpty) {
      sections.add((
        'TA LECTURE',
        coachText(
          'Cette première lecture est restée très prudente. Tu peux en parler avec ton guide à partir de ce qui t’interpelle dans ta main.',
        ),
      ));
    }
    return PalmReadingPresentation(
      hook: hook,
      sections: List.unmodifiable(sections),
      guideQuestion: '',
    );
  }

  static bool _isPlaceholder(String text) {
    final normalized = text.toLowerCase();
    return normalized == 'visible' ||
        normalized == 'ligne visible' ||
        normalized == 'les lignes sont nettes' ||
        normalized == 'non lisible';
  }
}
