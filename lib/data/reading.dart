/// Lectures approfondies à l'unité (11/10/2026) : achats CONSOMMABLES
/// Google Play, une lecture écrite par le guide attitré par achat, conservée
/// dans « Mes lectures ». Aucun prix ici : il vient toujours du Store
/// (`ProductDetails.price`).
library;

/// « Ton année à venir ».
const String kReportYearProductId = 'auryel_report_year';

/// « Lecture de couple » (avec un proche de « Mes proches »).
const String kReportCoupleProductId = 'auryel_report_couple';

/// Produits de lecture, dans l'ordre d'affichage.
const List<String> kReadingProductIds = [
  kReportYearProductId,
  kReportCoupleProductId,
];

/// Entrée du catalogue serveur (`GET /api/app/readings/catalog`).
class ReadingProduct {
  const ReadingProduct({
    required this.productId,
    required this.kind,
    required this.title,
    required this.description,
    this.includes = const [],
    this.needsRelative = false,
  });

  final String productId;
  final String kind;
  final String title;
  final String description;
  final List<String> includes;
  final bool needsRelative;

  factory ReadingProduct.fromJson(Map<String, dynamic> j) => ReadingProduct(
    productId: (j['product_id'] ?? '').toString(),
    kind: (j['kind'] ?? '').toString(),
    title: (j['title'] ?? '').toString(),
    description: (j['description'] ?? '').toString(),
    includes: [
      for (final x
          in (j['includes'] is List ? j['includes'] as List : const []))
        x.toString(),
    ],
    needsRelative: j['needs_relative'] == true,
  );
}

/// Catalogue : vide en détresse (aucune mise en avant commerciale).
class ReadingCatalog {
  const ReadingCatalog({required this.distress, required this.products});

  final bool distress;
  final List<ReadingProduct> products;

  factory ReadingCatalog.fromJson(Map<String, dynamic> j) => ReadingCatalog(
    distress: j['distress'] == true,
    products: [
      for (final p
          in (j['products'] is List ? j['products'] as List : const []))
        if (p is Map<String, dynamic>) ReadingProduct.fromJson(p),
    ],
  );
}

enum ReadingStatus { pending, needsRelative, generating, failed, ready }

ReadingStatus _parseStatus(Object? raw) => switch (raw) {
  'ready' => ReadingStatus.ready,
  'generating' => ReadingStatus.generating,
  'failed' => ReadingStatus.failed,
  'needs_relative' => ReadingStatus.needsRelative,
  _ => ReadingStatus.pending,
};

/// Une lecture achetée (liste ou lecture complète).
class Reading {
  const Reading({
    required this.id,
    required this.productId,
    required this.kind,
    required this.status,
    required this.title,
    this.content,
    this.excerpt,
    this.relativeName,
    this.advisorName,
    this.createdAt,
  });

  final String id;
  final String productId;
  final String kind;
  final ReadingStatus status;
  final String title;
  final String? content;
  final String? excerpt;
  final String? relativeName;
  final String? advisorName;
  final DateTime? createdAt;

  bool get isReady =>
      status == ReadingStatus.ready && (content ?? '').isNotEmpty;

  factory Reading.fromJson(Map<String, dynamic> j) => Reading(
    id: (j['id'] ?? '').toString(),
    productId: (j['product_id'] ?? '').toString(),
    kind: (j['kind'] ?? '').toString(),
    status: _parseStatus(j['status']),
    title: (j['title'] ?? '').toString(),
    content: j['content']?.toString(),
    excerpt: j['excerpt']?.toString(),
    relativeName: j['relative_name']?.toString(),
    advisorName: j['advisor_name']?.toString(),
    createdAt: DateTime.tryParse((j['created_at'] ?? '').toString()),
  );
}

/// Section d'une lecture : titre (« ## … ») et paragraphes.
class ReadingSection {
  const ReadingSection({required this.title, required this.paragraphs});

  final String title;
  final List<String> paragraphs;
}

/// Découpe le texte du guide en sections (« ## Titre »). Le texte avant le
/// premier titre forme une section sans titre. Les marqueurs Markdown simples
/// (`**`, `#`) sont retirés des paragraphes.
List<ReadingSection> parseReadingSections(String text) {
  final sections = <ReadingSection>[];
  var title = '';
  var paragraphs = <String>[];
  var buffer = <String>[];

  void flushParagraph() {
    final p = buffer.join(' ').trim();
    if (p.isNotEmpty) paragraphs.add(p);
    buffer = <String>[];
  }

  void flushSection() {
    flushParagraph();
    if (title.isNotEmpty || paragraphs.isNotEmpty) {
      sections.add(ReadingSection(title: title, paragraphs: paragraphs));
    }
    paragraphs = <String>[];
  }

  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('#')) {
      flushSection();
      title = line.replaceAll(RegExp(r'^#+\s*'), '').replaceAll('*', '').trim();
    } else if (line.isEmpty) {
      flushParagraph();
    } else {
      buffer.add(line.replaceAll('**', '').replaceAll('__', ''));
    }
  }
  flushSection();
  return sections;
}
