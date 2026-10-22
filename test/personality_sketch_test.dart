import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/consultation_intro.dart';
import 'package:auryel/data/paris_time.dart';
import 'package:auryel/data/personality_sketch.dart';
import 'package:auryel/widgets/advisors_carousel.dart';

AdvisorInfo _guide(String key) =>
    kAdvisors.firstWhere((a) => a.guideKey == key);

void main() {
  test('signes : mêmes plages que le serveur (calcul_signe)', () {
    expect(zodiacSignFor(DateTime(1990, 1, 19)), 'Capricorne');
    expect(zodiacSignFor(DateTime(1990, 1, 20)), 'Verseau');
    expect(zodiacSignFor(DateTime(1990, 5, 17)), 'Taureau');
    expect(zodiacSignFor(DateTime(1990, 8, 23)), 'Vierge');
    expect(zodiacSignFor(DateTime(1990, 12, 22)), 'Capricorne');
  });

  test('intuitions : 12 signes, au moins 2 variantes, questions', () {
    expect(kSignIntuitions.length, 12);
    for (final entry in kSignIntuitions.entries) {
      expect(entry.value.length, greaterThanOrEqualTo(2), reason: entry.key);
      for (final v in entry.value) {
        for (final g in const ['f', 'm', null]) {
          final t = v.forGender(g);
          expect(t, startsWith('${entry.key}…'));
          expect(t, endsWith('?'));
          expect(t, isNot(contains('·')), reason: 'pas d’écriture inclusive');
          expect(t, anyOf(contains('en ce moment'), contains('ces')));
        }
      }
    }
  });

  test('variante stable par compte, identique partout', () {
    final birth = DateTime(1995, 6, 1); // Gémeaux
    final a = personalitySketch(birth, seed: 'compte-123');
    expect(personalitySketch(birth, seed: 'compte-123'), a);
    expect(
      stableVariantIndex('compte-123', 2),
      stableVariantIndex('compte-123', 2),
    );
    final seen = {
      for (var i = 0; i < 20; i++) personalitySketch(birth, seed: 'u$i'),
    };
    expect(seen.length, 2, reason: 'les deux variantes sortent');
    expect(
      personalitySketch(birth),
      startsWith('Gémeaux… je parie que ta tête'),
    );
  });

  test('accords : neutre sans genre, accordé si genre connu', () {
    final capricorne = kSignIntuitions['Capricorne']!.first;
    expect(capricorne.forGender(null), isNot(contains(' seul')));
    expect(capricorne.forGender('m'), contains('avances seul '));
    expect(capricorne.forGender('f'), contains('avances seule '));
    final poissons = kSignIntuitions['Poissons']!.first;
    expect(poissons.forGender(null), isNot(contains('épuisé')));
    expect(poissons.forGender('m'), contains('épuisé.'));
    expect(poissons.forGender('f'), contains('épuisée.'));
  });

  test('heure de Paris : été / hiver', () {
    expect(parisTime(DateTime.utc(2026, 7, 1, 10)).hour, 12);
    expect(parisTime(DateTime.utc(2026, 12, 1, 10)).hour, 11);
    // Changement d'heure : dimanche 25/10/2026 à 01:00 UTC.
    expect(parisTime(DateTime.utc(2026, 10, 25, 0, 30)).hour, 2);
    expect(parisTime(DateTime.utc(2026, 10, 25, 1, 30)).hour, 2);
    expect(parisTime(DateTime.utc(2026, 3, 29, 1, 30)).hour, 3);
  });

  test('salutation selon l’heure de Paris, prénom, ton du guide', () {
    final selena = _guide('selena');
    expect(
      ConsultationIntroStore.greetingLine(
        selena,
        firstName: 'Léa',
        now: DateTime.utc(2026, 10, 19, 7), // 9 h à Paris
      ),
      'Bonjour Léa, moi c’est Séléna. Prends ton temps, ici rien ne presse.',
    );
    expect(
      ConsultationIntroStore.greetingLine(
        _guide('myriam'),
        firstName: 'Léa',
        now: DateTime.utc(2026, 10, 19, 18), // 20 h
      ),
      startsWith('Bonsoir Léa, moi c’est Myriam. Avec moi, on parle'),
    );
    expect(
      ConsultationIntroStore.greetingLine(
        _guide('orion'),
        firstName: 'Léa',
        now: DateTime.utc(2026, 10, 19, 23), // 1 h
      ),
      startsWith('Tu ne dors pas, Léa ? Moi c’est Orion.'),
    );
    expect(
      ConsultationIntroStore.greetingLine(
        selena,
        now: DateTime.utc(2026, 10, 19, 7),
      ),
      startsWith('Bonjour, moi c’est Séléna.'),
    );
    for (final a in kAdvisors) {
      expect(
        ConsultationIntroStore.guideTone(a).toLowerCase(),
        isNot(contains('je suis là')),
      );
    }
  });

  test('accueil : une seule bulle (avec ou sans date de naissance)', () {
    final advisor = _guide('selena');
    final lines = ConsultationIntroStore.introLines(
      advisor,
      DateTime(1990, 5, 17),
      firstName: 'Léa',
      gender: 'f',
      seed: 'a',
      now: DateTime.utc(2026, 10, 19, 7),
    );
    expect(lines, hasLength(1));
    expect(lines[0], contains('Séléna'));
    expect(lines[0], contains(' Taureau…'));
    expect(lines[0], isNot(contains('Je me trompe')));
    expect(lines[0], endsWith(ConsultationIntroStore.invitationLine));
    for (final theme in ['l’amour', 'le travail', 'l’argent', 'la famille']) {
      expect(ConsultationIntroStore.invitationLine, contains(theme));
    }
    final short = ConsultationIntroStore.introLines(advisor, null);
    expect(short, hasLength(1));
    expect(short.last, endsWith(ConsultationIntroStore.tellMeLine));
  });

  test(
    'esquisse une seule fois par compte, accueil retrouvé dans son fil',
    () async {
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
      await store.rememberIntroLines(
        userId: 'a',
        consultationId: 't1',
        lines: const ['un', 'deux', 'trois'],
      );
      expect(await store.introLinesFor(userId: 'a', consultationId: 't1'), [
        'un',
        'deux',
        'trois',
      ]);
      expect(
        await store.introLinesFor(userId: 'a', consultationId: 't2'),
        isNull,
      );
    },
  );
}
