import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/services/review_prompter.dart';

class _FakeRequester implements ReviewRequester {
  _FakeRequester({this.available = true});
  bool available;
  int requests = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<void> request() async => requests++;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('jamais au premier résultat, demandé au deuxième', () async {
    final r = _FakeRequester();
    final p = ReviewPrompter(requester: r, clock: () => DateTime(2026, 10, 8));
    expect(await p.onExplorerResultViewed(), isFalse);
    expect(r.requests, 0);
    expect(await p.onExplorerResultViewed(), isTrue);
    expect(r.requests, 1);
  });

  test('au plus une demande tous les 30 jours', () async {
    var now = DateTime(2026, 10, 8);
    final r = _FakeRequester();
    final p = ReviewPrompter(requester: r, clock: () => now);
    await p.onExplorerResultViewed();
    await p.onExplorerResultViewed(); // demandé
    now = now.add(const Duration(days: 29));
    expect(await p.onExplorerResultViewed(), isFalse);
    now = now.add(const Duration(days: 2));
    expect(await p.onExplorerResultViewed(), isTrue);
    expect(r.requests, 2);
  });

  test(
    'fenêtre native indisponible : rien, et pas de délai consommé',
    () async {
      final r = _FakeRequester(available: false);
      final p = ReviewPrompter(
        requester: r,
        clock: () => DateTime(2026, 10, 8),
      );
      await p.onExplorerResultViewed();
      expect(await p.onExplorerResultViewed(), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(ReviewPrompter.kLastPromptKey), isNull);
      r.available = true;
      expect(await p.onExplorerResultViewed(), isTrue);
    },
  );
}
