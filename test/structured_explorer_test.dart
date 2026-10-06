import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/api/structured_explorer_api.dart';
import 'package:auryel/data/structured_explorer.dart';

void main() {
  test('parses a persisted structured Explorer result without losing sections', () {
    final reading = StructuredExplorerReading.fromJson({
      'reading_id': 'r1',
      'experience_type': 'dreams',
      'advisor_id': 'luna',
      'input': {'dream': 'une mer'},
      'result': {
        'title': 'Marée intérieure',
        'symbols': 'La mer',
        'atmosphere': 'Calme',
        'interpretation': 'Un espace à écouter',
        'reflection': 'Que veux-tu laisser circuler ?',
      },
      'created_at': '2026-10-06T08:00:00Z',
    });

    expect(reading.experienceType, 'dreams');
    expect(reading.value('symbols'), 'La mer');
    expect(reading.value('reflection'), contains('circuler'));
  });

  test('daily feature accepts only the server-selected experience', () {
    final feature = DailyExplorerFeature.fromJson({
      'experience_type': 'compatibility',
      'server_day': '2026-10-06',
    });
    expect(feature.experienceType, 'compatibility');
    expect(feature.serverDay.toIso8601String(), startsWith('2026-10-06'));
  });
}
