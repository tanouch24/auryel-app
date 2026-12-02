import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/heure_paris.dart';

void main() {
  test('hiver : UTC+1, la date change à minuit de Paris', () {
    expect(jourParis(DateTime.utc(2026, 12, 2, 22, 59)), '2026-12-02');
    expect(jourParis(DateTime.utc(2026, 12, 2, 23, 0)), '2026-12-03');
  });

  test('été : UTC+2', () {
    expect(jourParis(DateTime.utc(2026, 7, 14, 21, 59)), '2026-07-14');
    expect(jourParis(DateTime.utc(2026, 7, 14, 22, 0)), '2026-07-15');
  });

  test('changements d’heure 2026 (29 mars, 25 octobre)', () {
    expect(decalageParis(DateTime.utc(2026, 3, 29, 0, 59)).inHours, 1);
    expect(decalageParis(DateTime.utc(2026, 3, 29, 1, 0)).inHours, 2);
    expect(decalageParis(DateTime.utc(2026, 10, 25, 0, 59)).inHours, 2);
    expect(decalageParis(DateTime.utc(2026, 10, 25, 1, 0)).inHours, 1);
  });

  test('téléphone à New York : la date suit Paris', () {
    // 20 h à New York le 2 décembre = 2 h du matin le 3 à Paris.
    expect(jourParis(DateTime.utc(2026, 12, 3, 1, 0)), '2026-12-03');
  });

  test('temps restant avant minuit à Paris', () {
    expect(
      avantMinuitParis(DateTime.utc(2026, 12, 2, 22, 30)),
      const Duration(minutes: 30),
    );
  });
}
