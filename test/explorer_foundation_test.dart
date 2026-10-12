import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/explorer_context.dart';
import 'package:auryel/data/explorer_experience.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('catalogue Explorer exposes the seven planned experiences', () {
    expect(
      kExplorerExperiences.map((experience) => experience.sourceType),
      <String>[
        'tarot',
        'crystal_ball',
        'coffee',
        'palm',
        'dreams',
        'compatibility',
        'soulmate',
      ],
    );
    expect(
      kExplorerExperiences
          .where((experience) => experience.isAvailable)
          .map((experience) => experience.sourceType),
      ['tarot', 'crystal_ball', 'coffee', 'palm', 'dreams', 'compatibility'],
    );
    expect(
      kExplorerExperiences
          .where((experience) => !experience.isAvailable)
          .length,
      1,
    );
  });

  test('Explorer context is structured, bounded, and round-trips', () {
    final createdAt = DateTime.utc(2026, 10, 5, 12);
    final context = ExplorerContext(
      sourceType: 'tarot',
      sourceId: 'tir-123',
      userId: 'user-a',
      advisorId: 'luna',
      createdAt: createdAt,
      title: 'Ton tirage',
      summary: 'Un tirage de Tarot est disponible pour cette conversation.',
      payload: const {'tirage_id': 'tir-123'},
    );

    final restored = ExplorerContext.fromJson(context.toJson());
    expect(restored.sourceType, context.sourceType);
    expect(restored.sourceId, context.sourceId);
    expect(restored.userId, context.userId);
    expect(restored.advisorId, context.advisorId);
    expect(restored.createdAt, context.createdAt);
    expect(restored.payload, context.payload);
    expect(restored.isValid, isTrue);
    expect(restored.payload.keys, ['tirage_id']);
    expect(
      restored.isExpired(now: createdAt.add(const Duration(days: 7))),
      isTrue,
    );
    expect(
      restored.isExpired(now: createdAt.add(const Duration(days: 6))),
      isFalse,
    );
  });

  test('Explorer context storage is isolated by account and guide', () async {
    final store = ExplorerContextStore();
    final context = ExplorerContext(
      sourceType: 'tarot',
      sourceId: 'tir-123',
      userId: 'user-a',
      advisorId: 'luna',
      // Date du jour : un contexte expire au bout de 7 jours.
      createdAt: DateTime.now().toUtc(),
      title: 'Ton tirage',
      summary: 'Résumé structuré',
      payload: const {'tirage_id': 'tir-123'},
    );

    await store.save(context);
    expect(
      (await store.load(userId: 'user-a', advisorId: 'luna'))?.sourceId,
      'tir-123',
    );
    expect(await store.load(userId: 'user-b', advisorId: 'luna'), isNull);
    expect(await store.load(userId: 'user-a', advisorId: 'selena'), isNull);
  });
}
