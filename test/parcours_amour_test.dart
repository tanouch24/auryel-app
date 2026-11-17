import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/lecture_api.dart';
import 'package:auryel/data/accueil_jeux.dart';
import 'package:auryel/data/cartes_amour.dart';
import 'package:auryel/data/mentalisme_amour.dart';
import 'package:auryel/data/tarot_deck.dart';
import 'package:auryel/screens/onboarding/entree_screens.dart';
import 'package:auryel/screens/onboarding/jeux/parcours_amour_screen.dart';

/// Parcours « Je cherche l'amour » (17/11/2026), chantier 1 : arrivée,
/// mentalisme et révélation calculés sur le téléphone.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AccueilJeuxStore.oublierPourTest();
  });

  Future<void> taille(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  group('mentalisme', () {
    final toutes = toutesLesCombinaisons().toList();

    test('3 branches × 27 = 81 révélations', () {
      expect(kBranchesAmour.map((b) => b.id), ['regard', 'sourire', 'energie']);
      expect(toutes.length, 81);
      final ids = <String>{};
      for (final b in kBranchesAmour) {
        expect(b.questions.length, 3);
        for (final q in b.questions) {
          expect(q.reponses.length, 3);
          for (final r in q.reponses) {
            expect(ids.add('${b.id}/${r.id}'), isTrue, reason: r.id);
            expect(RegExp(r'^[a-z_]{3,20}$').hasMatch(r.id), isTrue);
          }
        }
      }
    });

    test('chaque révélation est propre : majuscule, point, courte, sans répétition', () {
      final motsSurveilles = [
        'regard',
        'sourire',
        'rencontre',
        'énergie',
        'passion',
      ];
      for (final c in toutes) {
        final t = c.revelation;
        expect(t[0], t[0].toUpperCase(), reason: t);
        expect(t.endsWith('.'), isTrue, reason: t);
        expect(t.length, lessThan(170), reason: t);
        expect(t.contains('  '), isFalse, reason: t);
        expect(t.contains(', et '), isTrue, reason: t);
        final bas = t.toLowerCase();
        for (final m in motsSurveilles) {
          expect(
            RegExp(m).allMatches(bas).length,
            lessThanOrEqualTo(1),
            reason: '« $m » répété : $t',
          );
        }
        // Signalement de l'affiche : 3 phrases courtes.
        expect(c.signalement.split('. ').length, 3, reason: c.signalement);
        expect(c.signalement.length, lessThan(110), reason: c.signalement);
        expect(c.cles.keys, ['attirance', 'q2', 'q3', 'q4']);
      }
    });

    test('exemple du cahier : sourire lumineux, complicité, rire', () {
      final b = brancheAmour('sourire')!;
      final c = ChoixAmour(b, [
        b.questions[0].reponse('sourire_lumineux')!,
        b.questions[1].reponse('complicite')!,
        b.questions[2].reponse('rire')!,
      ]);
      expect(
        c.revelation,
        'Un sourire lumineux, une complicité naturelle, et ce rire qui pourrait tout déclencher dès la première rencontre.',
      );
      expect(
        c.signalement,
        'Sourire lumineux. Complicité naturelle. Fou rire dès la première rencontre.',
      );
      expect(
        phraseGuideAmour(c, 'L’Étoile'),
        'Je vois que tu rêves d’une complicité naturelle, avec un sourire lumineux… Et L’Étoile ouvre une piste intéressante. Dis-moi, aimerais-tu découvrir ce qui pourrait favoriser ta prochaine rencontre ?',
      );
    });

    test('phrase du guide : élision juste pour les 81 cas', () {
      for (final c in toutes) {
        final p = phraseGuideAmour(c, 'La Lune');
        expect(
          p.contains('de une') || p.contains('de un '),
          isFalse,
          reason: p,
        );
        expect(p.contains('La Lune ouvre'), isTrue);
      }
    });

    test('ni IA, ni virtuel, ni « prêt(e) » dans les textes', () {
      final textes = [
        for (final c in toutes) ...[c.revelation, c.signalement],
        ...kCartesAmour.values,
        kMentalismeTitre,
        kMentalismeQuestion1,
      ];
      for (final t in textes) {
        expect(
          RegExp(r'\bIA\b|virtuel|prête|prêt\(e\)').hasMatch(t),
          isFalse,
          reason: t,
        );
      }
    });
  });

  test('22 lectures « amour », sans promesse ni date', () {
    expect(
      kCartesAmour.keys.toSet(),
      kTarotMajorArcana.map((c) => c.key).toSet(),
    );
    for (final t in kCartesAmour.values) {
      expect(t.startsWith('Cette carte parle'), isTrue, reason: t);
      expect(
        RegExp(r'\bsera\b|certain|janvier|semaine|mois|demain|\d').hasMatch(t),
        isFalse,
        reason: t,
      );
    }
    final etoile = kTarotMajorArcana.firstWhere((c) => c.key == 'l_etoile');
    expect(texteCarteAmour(etoile), contains('ouverture possible'));
  });

  group('arrivée', () {
    testWidgets('4 raisons, une question', (tester) async {
      await taille(tester);
      await tester.pumpWidget(const MaterialApp(home: AmeneScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Qu’est-ce qui t’amène aujourd’hui ?'), findsOneWidget);
      for (final (id, label) in kRaisonsArrivee) {
        expect(find.byKey(Key('arrivee-$id')), findsOneWidget);
        expect(find.text(label), findsOneWidget);
      }
    });

    testWidgets(
      '« Je suis en couple » : le prénom de la personne qui partage ta vie',
      (tester) async {
        await taille(tester);
        await tester.pumpWidget(const MaterialApp(home: AmeneScreen()));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('arrivee-couple')));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Pense à la personne qui partage ta vie. Garde son prénom secret.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('« Une personne me manque » : le jeu du prénom habituel', (
      tester,
    ) async {
      await taille(tester);
      await tester.pumpWidget(const MaterialApp(home: AmeneScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('arrivee-manque')));
      await tester.pumpAndSettle();
      expect(find.text('Je suis prêt(e)'), findsOneWidget);
      expect(
        find.text(
          'Pense à une personne qui a marqué ta vie. Garde son prénom secret.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('« Mon avenir » : le chiffre, puis la carte, puis le guide', (
      tester,
    ) async {
      await taille(tester);
      await tester.pumpWidget(const MaterialApp(home: AmeneScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('arrivee-avenir')));
      await tester.pumpAndSettle();
      expect(
        find.text('Pense à un chiffre entre 1 et 31 et laisse-moi le deviner.'),
        findsOneWidget,
      );
      await tester.tap(find.text("C'est fait"));
      await tester.pumpAndSettle();
      for (final oui in [true, true, true, false, false]) {
        await tester.tap(find.text(oui ? 'Oui' : 'Non'));
        await tester.pumpAndSettle();
      }
      expect(find.text('TON CHIFFRE EST'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      await tester.tap(find.textContaining('Exactement'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Révéler ma carte'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pumpAndSettle();
      expect(find.text('Qu’aimerais-tu éclaircir aujourd’hui ?'), findsNothing);
      await tester.tap(find.byKey(const Key('jeux-decouvrir-guide')));
      await tester.pumpAndSettle();
      final a = AccueilJeuxStore.aEnvoyer()!;
      expect(a['parcours'], 'avenir');
      expect(a['theme'], 'theme_avenir');
      expect(a['nombre'], 7);
      expect(kTarotMajorArcana.map((c) => c.key), contains(a['carte']));
    });
  });

  Future<void> quatreQuestions(WidgetTester tester) async {
    await tester.pumpAndSettle();
    expect(find.text(kMentalismeTitre), findsOneWidget);
    expect(find.text(kMentalismeQuestion1), findsOneWidget);
    await tester.tap(find.byKey(const Key('amour-sourire')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Quel sourire t’attire'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('amour-sourire_lumineux')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('amour-complicite')));
    await tester.pumpAndSettle();
    expect(find.text('Imagine votre première rencontre…'), findsOneWidget);
    await tester.tap(find.byKey(const Key('amour-rire')));
    await tester.pumpAndSettle();
    // 17/11/2026 : plus de « Je commence à voir… » : le portrait directement.
    expect(find.text('Je commence à voir ce qui t’attire…'), findsNothing);
    expect(find.text('Tu imagines plutôt…'), findsOneWidget);
  }

  testWidgets('« Je cherche l’amour » : questions, portrait, puis le chiffre', (
    tester,
  ) async {
    await taille(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: ParcoursAmourScreen(
          random: Random(1),
          suite: (_) => const Text('SUITE'),
        ),
      ),
    );
    await quatreQuestions(tester);
    await tester.tap(find.byKey(const Key('jeux-passer'))); // sans portrait
    await tester.pumpAndSettle();
    expect(find.text('Avant de découvrir ton guide…'), findsOneWidget);
    expect(
      find.text('Pense à un chiffre et laisse-moi le deviner'),
      findsOneWidget,
    );
    expect(find.text('Choisis une carte'), findsOneWidget);
    await tester.tap(find.byKey(const Key('amour-choix-chiffre')));
    await tester.pumpAndSettle();
    expect(find.text('Pense à un chiffre entre 1 et 31.'), findsOneWidget);
    await tester.tap(find.text('C’est fait'));
    await tester.pumpAndSettle();
    for (final oui in [true, false, true, false, false]) {
      await tester.tap(find.text(oui ? 'Oui' : 'Non'));
      await tester.pumpAndSettle();
    }
    expect(find.text('5'), findsOneWidget);
    await tester.tap(find.textContaining('Exactement'));
    await tester.pumpAndSettle();
    // Un seul jeu : directement le guide, sans carte.
    expect(find.text('SUITE'), findsOneWidget);
    final a = AccueilJeuxStore.aEnvoyer()!;
    expect(a['parcours'], 'amour');
    expect(a['theme'], 'theme_amour');
    expect(a['nombre'], 5);
    expect(a.containsKey('carte'), isFalse);
    expect(a['amour'], {
      'attirance': 'sourire',
      'q2': 'sourire_lumineux',
      'q3': 'complicite',
      'q4': 'rire',
    });
  });

  testWidgets('« Je cherche l’amour » : ou la carte, seule, lue par le guide', (
    tester,
  ) async {
    await taille(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: ParcoursAmourScreen(
          random: Random(1),
          suite: (_) => const Text('SUITE'),
        ),
      ),
    );
    await quatreQuestions(tester);
    await tester.tap(find.byKey(const Key('jeux-passer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('amour-choix-carte')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Révéler ma carte'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pumpAndSettle();
    // La carte seule : c'est le guide qui la lit.
    expect(find.textContaining('Cette carte parle'), findsNothing);
    await tester.tap(find.byKey(const Key('jeux-decouvrir-guide')));
    await tester.pumpAndSettle();
    expect(find.text('SUITE'), findsOneWidget);
    final a = AccueilJeuxStore.aEnvoyer()!;
    expect(a.containsKey('nombre'), isFalse);
    expect(kTarotMajorArcana.map((c) => c.key), contains(a['carte']));
  });

  testWidgets('« Passer » ne bloque jamais : des questions jusqu’au guide', (
    tester,
  ) async {
    await taille(tester);
    await tester.pumpWidget(
      MaterialApp(home: ParcoursAmourScreen(suite: (_) => const Text('SUITE'))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('jeux-passer')));
    await tester.pumpAndSettle();
    expect(find.text('Tu imagines plutôt…'), findsOneWidget);
    await tester.tap(find.byKey(const Key('jeux-passer')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('amour-choix-chiffre')), findsOneWidget);
    await tester.tap(find.byKey(const Key('jeux-passer')));
    await tester.pumpAndSettle();
    expect(find.text('SUITE'), findsOneWidget);
    expect(AccueilJeuxStore.aEnvoyer()!['parcours'], 'amour');
  });

  testWidgets(
    'Séléna : « Ma prochaine rencontre » en un appui démarre la suite',
    (tester) async {
      await taille(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: EntreeQuestionScreen(
            theme: kEntreeThemes.first,
            phraseGuide: 'Je vois que tu rêves d’une complicité naturelle…',
            reponsesRapides: kReponsesRapidesAmour,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Séléna'), findsOneWidget);
      expect(find.text('Ma prochaine rencontre'), findsOneWidget);
      expect(find.text('Ce qui me retient en amour'), findsOneWidget);
      expect(find.text('Ou écris ta propre question'), findsOneWidget);
      await tester.tap(find.byKey(const Key('entree-rapide-0')));
      await tester.pumpAndSettle();
      expect(find.text('Ce qu’il faut savoir'), findsOneWidget);
      final b = await EntreeBrouillon.lire();
      expect(
        b!.question,
        'Qu’est-ce qui pourrait favoriser ma prochaine rencontre\u00a0?',
      );
    },
  );

  group('lecture commencée avant le compte', () {
    const debut =
        'Ton nombre 7 résonne avec La Papesse. Je vois aussi que tu recherches un sourire lumineux. Dans ton portrait se dessine une femme aux cheveux roux.';

    LectureSuivi suivi(LectureEtat e) =>
        LectureSuivi(coupure: coupureLecture(nombre: 7, carte: 'La Papesse'))
          ..mettre(e);

    test('coupure : nombre et carte, carte seule, rien', () {
      expect(
        coupureLecture(nombre: 7, carte: 'La Papesse'),
        'Mais ce que le 7 et La Papesse révèlent ensemble sur ta vie amoureuse va plus loin…',
      );
      expect(
        coupureLecture(carte: 'L’Étoile'),
        'Mais ce que L’Étoile révèle sur ta vie amoureuse va plus loin…',
      );
      expect(
        coupureLecture(),
        'Mais ce que je vois pour ta vie amoureuse va plus loin…',
      );
    });

    test('réponse du serveur : prête sans début = échec', () {
      expect(
        LectureEtat.depuisJson({'id': 'x', 'statut': 'pret', 'debut': debut})
            .debut,
        debut,
      );
      expect(
        LectureEtat.depuisJson({'id': 'x', 'statut': 'pret'}).statut,
        LectureStatut.echec,
      );
      expect(
        LectureEtat.depuisJson({'statut': '???'}).statut,
        LectureStatut.indisponible,
      );
    });

    test('phrases découpées une à une', () {
      expect(decouperPhrases(debut).length, 3);
      expect(decouperPhrases('Une. Deux ? Trois…  Quatre!').length, 4);
    });

    testWidgets('Séléna commence sa lecture puis « Recevoir la suite »', (
      tester,
    ) async {
      await taille(tester);
      await AccueilJeux.garderAmour(nombre: 7, carte: 'la_papesse');
      await tester.pumpWidget(
        MaterialApp(
          home: EntreeQuestionScreen(
            theme: kEntreeThemes.first,
            phraseGuide: 'phrase des questions',
            reponsesRapides: kReponsesRapidesAmour,
            lecture: suivi(
              const LectureEtat(LectureStatut.pret, id: 'lec-1', debut: debut),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(find.byKey(const Key('entree-lecture')), findsOneWidget);
      expect(find.textContaining('Ton nombre 7 résonne'), findsOneWidget);
      expect(
        find.textContaining('Mais ce que le 7 et La Papesse'),
        findsOneWidget,
      );
      expect(find.text('phrase des questions'), findsNothing);
      expect(find.text('Ma prochaine rencontre'), findsNothing);
      expect(find.byKey(const Key('entree-question')), findsNothing);
      expect(find.byKey(const Key('entree-prenom')), findsNothing);
      expect(
        find.text(
          'Tes 3 premières réponses sont offertes, sans obligation d’achat.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Recevoir la suite de ma lecture'));
      await tester.pumpAndSettle();
      expect(find.text('Ce qu’il faut savoir'), findsOneWidget);
      final b = await EntreeBrouillon.lire();
      expect(
        b!.question,
        'Qu’est-ce qui pourrait favoriser ma prochaine rencontre\u00a0?',
      );
      expect(AccueilJeuxStore.aEnvoyer()!['lecture'], 'lec-1');
    });

    testWidgets('lecture trop longue : retour aux questions', (tester) async {
      await taille(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: EntreeQuestionScreen(
            theme: kEntreeThemes.first,
            reponsesRapides: kReponsesRapidesAmour,
            attenteLecture: const Duration(seconds: 3),
            lecture: suivi(const LectureEtat(LectureStatut.enCours)),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('entree-lecture-attente')), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('Ma prochaine rencontre'), findsOneWidget);
      expect(find.byKey(const Key('entree-question')), findsOneWidget);
    });

    testWidgets('lecture indisponible : écran habituel', (tester) async {
      await taille(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: EntreeQuestionScreen(
            theme: kEntreeThemes.first,
            reponsesRapides: kReponsesRapidesAmour,
            lecture: suivi(const LectureEtat(LectureStatut.indisponible)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ma prochaine rencontre'), findsOneWidget);
      expect(find.byKey(const Key('entree-lecture')), findsNothing);
    });

    testWidgets('la lecture qui arrive pendant l’attente s’affiche', (
      tester,
    ) async {
      await taille(tester);
      final s = suivi(const LectureEtat(LectureStatut.enCours));
      await tester.pumpWidget(
        MaterialApp(
          home: EntreeQuestionScreen(
            theme: kEntreeThemes.first,
            reponsesRapides: kReponsesRapidesAmour,
            lecture: s,
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      s.mettre(const LectureEtat(LectureStatut.pret, id: 'l2', debut: debut));
      await tester.pump(const Duration(seconds: 5));
      expect(find.textContaining('Ton nombre 7 résonne'), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      expect(find.byKey(const Key('entree-lecture')), findsOneWidget);
    });
  });
}
