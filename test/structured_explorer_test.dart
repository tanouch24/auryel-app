import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/api/structured_explorer_api.dart';
import 'package:auryel/data/structured_explorer.dart';

void main() {
  test(
    'parses a persisted structured Explorer result without losing sections',
    () {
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
    },
  );

  test('daily feature accepts only the server-selected experience', () {
    final feature = DailyExplorerFeature.fromJson({
      'experience_type': 'compatibility',
      'server_day': '2026-10-06',
    });
    expect(feature.experienceType, 'compatibility');
    expect(feature.serverDay.toIso8601String(), startsWith('2026-10-06'));
  });

  test('Palm presentation separates editorial readings from observations', () {
    final presentation = PalmReadingPresentation.fromResult({
      'hook': 'Sur ta photo, les lignes se distinguent par leurs courbes et leur rythme.',
      'observations': {
        'heart_line': {'visible': true, 'description': 'Courbe régulière'},
      },
      'reading': {
        'heart_line': 'Sur ta photo, ta ligne de cœur paraît régulière. Symboliquement, cela évoque une sensibilité qui cherche un lien sincère.',
        'head_line': 'Ta ligne de tête suit une trajectoire légèrement inclinée, qui invite à écouter aussi ton intuition.',
        'life_line': 'Ta ligne de vie forme un arc ouvert; sa lecture reste symbolique et ne renseigne pas sur la durée de vie.',
        'synthesis': 'Le contraste entre courbe douce et trajectoire inclinée fait ressortir une alliance entre sensibilité et réflexion.',
        'guide_question': 'Quelle place veux-tu laisser à ton ressenti dans une décision actuelle ?',
      },
      'guide_summary': 'Résumé compact, sans photographie.',
    });

    expect(presentation.hook, startsWith('Sur ta photo'));
    expect(presentation.sections.map((section) => section.$1), [
      'TA LIGNE DE CŒUR',
      'TA LIGNE DE TÊTE',
      'TA LIGNE DE VIE',
      'CE QUI RESSORT DE TA MAIN',
    ]);
    expect(presentation.sections.first.$2, contains('Symboliquement'));
    expect(presentation.guideQuestion, endsWith('?'));
    expect(
      presentation.sections.join(' '),
      isNot(contains('Courbe régulière')),
    );
  });

  test('legacy Palm visible-only result is not exposed as a reading', () {
    final presentation = PalmReadingPresentation.fromResult({
      'visible_elements': ['ligne de cœur · ligne de tête · ligne de vie'],
      'interpretation': {
        'heart_line': 'visible',
        'head_line': 'visible',
        'life_line': 'visible',
        'overall': 'les lignes sont nettes',
      },
    });

    expect(presentation.sections, hasLength(1));
    expect(presentation.sections.single.$1, 'TA LECTURE');
    expect(presentation.sections.single.$2, isNot(contains('visible')));
    expect(presentation.guideQuestion, isEmpty);
  });
}
