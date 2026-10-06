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
