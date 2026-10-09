import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/consultation_intro.dart';
import 'package:auryel/data/personality_sketch.dart';
import 'package:auryel/widgets/advisors_carousel.dart';

void main() {
  test('signes : mêmes plages que le serveur (calcul_signe)', () {
    expect(zodiacSignFor(DateTime(1990, 1, 19)), 'Capricorne');
    expect(zodiacSignFor(DateTime(1990, 1, 20)), 'Verseau');
    expect(zodiacSignFor(DateTime(1990, 5, 17)), 'Taureau');
    expect(zodiacSignFor(DateTime(1990, 8, 23)), 'Vierge');
    expect(zodiacSignFor(DateTime(1990, 12, 22)), 'Capricorne');
    expect(kSignTraits.length, 12);
    for (final traits in kSignTraits.values) {
      expect(traits.length, 3);
    }
  });

  test('esquisse : trois traits, élision devant une voyelle', () {
    expect(
      personalitySketch(DateTime(1990, 5, 17)),
      'J’ai déjà quelques intuitions sur toi. Je te vois comme quelqu’un '
      'de fidèle, patient et attaché à ce qui est vrai.',
    );
    expect(
      personalitySketch(DateTime(1990, 9, 1)),
      contains('quelqu’un d’attentionné, précis et toujours là'),
    );
  });

  test('accueil : présentation, esquisse puis « ça te correspond ? »', () {
    final advisor = kAdvisors.first;
    final lines = ConsultationIntroStore.introLines(
      advisor,
      DateTime(1990, 5, 17),
    );
    expect(lines, hasLength(3));
    expect(lines[0], contains(advisor.name));
    expect(lines[1], contains('Je te vois comme'));
    expect(lines[2], ConsultationIntroStore.sketchQuestionLine);
    // Sans date de naissance : l'ancien accueil.
    expect(
      ConsultationIntroStore.introLines(advisor, null).last,
      ConsultationIntroStore.questionLine,
    );
  });

  test('esquisse une seule fois par compte, retrouvée dans son fil', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ConsultationIntroStore(
      prefs: await SharedPreferences.getInstance(),
    );
    expect(await store.isSketchShown(userId: 'a'), isFalse);
    await store.markSketchShown(userId: 'a');
    expect(await store.isSketchShown(userId: 'a'), isTrue);
    expect(await store.isSketchShown(userId: 'b'), isFalse);
    final birth = DateTime(1990, 5, 17);
    await store.rememberSketchThread(
      userId: 'a',
      consultationId: 't1',
      birthDate: birth,
    );
    expect(
      await store.sketchBirthDateFor(userId: 'a', consultationId: 't1'),
      birth,
    );
    expect(
      await store.sketchBirthDateFor(userId: 'a', consultationId: 't2'),
      isNull,
    );
  });
}
