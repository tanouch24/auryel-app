import 'package:auryel/data/thought_widget_sync.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<MethodCall> calls;

  setUp(() {
    calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), (
          call,
        ) async {
          calls.add(call);
          return true;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), null);
  });

  Map<String, Object?> saved() => {
    for (final c in calls.where((c) => c.method == 'saveWidgetData'))
      (c.arguments as Map)['id'] as String: (c.arguments as Map)['data'],
  };

  test('titre de la rubrique ciel du jour du widget', () {
    expect(ThoughtWidgetSync.skyLabel('Gémeaux'), 'TON CIEL DU JOUR · GÉMEAUX');
    expect(ThoughtWidgetSync.skyLabel(null), 'TON CIEL DU JOUR');
    expect(ThoughtWidgetSync.skyLabel('  '), 'TON CIEL DU JOUR');
  });

  test('horoscope vide : rien envoyé, aucune erreur', () async {
    await ThoughtWidgetSync.updateSky(sign: 'Lion', horoscope: '  ');
    expect(calls, isEmpty);
  });

  test('horoscope daté : sky_day = jour de l’horoscope (AAAA-MM-JJ)', () async {
    await ThoughtWidgetSync.updateSky(
      sign: 'Lion',
      horoscope: 'Belle journée.',
      now: DateTime(2026, 10, 11, 9),
    );
    expect(saved()['sky_text'], 'Belle journée.');
    expect(saved()['sky_day'], '2026-10-11');
    expect(calls.last.method, 'updateWidget');
  });

  test('clear : efface toutes les clés du widget puis le rafraîchit', () async {
    await ThoughtWidgetSync.clear();
    final s = saved();
    for (final k in const [
      'thought_text',
      'thought_guide',
      'thought_moon',
      'sky_label',
      'sky_text',
      'sky_day',
    ]) {
      expect(s.containsKey(k), isTrue, reason: k);
      expect(s[k], isNull, reason: k);
    }
    final update = calls.last;
    expect(update.method, 'updateWidget');
    expect((update.arguments as Map)['android'], 'ThoughtWidgetProvider');
    expect((update.arguments as Map)['ios'], 'ThoughtWidget');
  });

  test('après clear, la série ne réécrit plus la ligne du guide', () async {
    await ThoughtWidgetSync.clear();
    calls.clear();
    await ThoughtWidgetSync.refreshStreak(12);
    expect(saved().containsKey('thought_guide'), isFalse);
  });
}
