import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/daily_streak.dart';
import 'package:auryel/data/tarot_deck.dart';
import 'package:auryel/screens/yes_no_screen.dart';

// Tirage Oui / Non et série de jours (11/10/2026).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('chaque arcane majeur a une tendance et un éclairage', () {
    for (final a in kTarotMajorArcana) {
      expect(kYesNoReadings.containsKey(a.key), isTrue, reason: a.key);
      expect(kYesNoReadings[a.key]!.$2, isNot(contains('certain')));
    }
  });

  testWidgets('toucher la carte donne une réponse', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: YesNoScreen(random: math.Random(1))));
    expect(find.byKey(const Key('yesno-answer')), findsNothing);
    await t.tap(find.byKey(const Key('yesno-deck')));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('yesno-answer')), findsOneWidget);
  });

  test(
    'série : +1 le lendemain, 1 après un trou, inchangée le même jour',
    () async {
      expect(await DailyStreak.recordToday(now: DateTime(2026, 10, 1)), 1);
      expect(await DailyStreak.recordToday(now: DateTime(2026, 10, 1, 20)), 1);
      expect(await DailyStreak.recordToday(now: DateTime(2026, 10, 2)), 2);
      expect(await DailyStreak.recordToday(now: DateTime(2026, 10, 3)), 3);
      expect(await DailyStreak.current(now: DateTime(2026, 10, 4)), 3);
      expect(await DailyStreak.current(now: DateTime(2026, 10, 6)), 0);
      expect(await DailyStreak.recordToday(now: DateTime(2026, 10, 6)), 1);
    },
  );
}
