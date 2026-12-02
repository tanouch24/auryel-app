// « Ton compte aujourd'hui » (19/11/2026) : ce qu'il reste, sans heures.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/avis_compte_api.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/widgets/motivation_du_jour.dart';
import 'package:auryel/widgets/ton_compte.dart';

TonCompteEtat _etat({
  bool premium = false,
  int reponses = 0,
  bool offertes = false,
  int tirages = 0,
  int ouiNon = 0,
  bool carte = false,
}) => TonCompteEtat(
  premium: premium,
  reponses: reponses,
  reponsesOffertes: offertes,
  tirages: tirages,
  ouiNonFaits: ouiNon,
  carteFaite: carte,
  avisGratuit: false,
);

void main() {
  group('valeurs affichées', () {
    test('B16 : pendant le chargement, jamais « 0 »', () {
      const e = TonCompteEtat(
        premium: false,
        reponses: 0,
        reponsesOffertes: false,
        tirages: 0,
        ouiNonFaits: 0,
        carteFaite: false,
        avisGratuit: false,
        chargement: true,
      );
      expect(e.valeurReponses, '…');
    });

    test('compte gratuit', () {
      final e = _etat(reponses: 3, offertes: true, ouiNon: 1);
      expect(e.valeurReponses, '3 offertes');
      expect(e.valeurOuiNon, '0 sur 1');
      expect(e.valeurCarte, 'À tirer');
      expect(e.valeurTirages, '0');
    });

    test('Premium', () {
      final e = _etat(premium: true, reponses: 87, carte: true);
      expect(e.valeurReponses, '87 ce mois-ci');
      expect(e.valeurOuiNon, '1 sur 1');
      expect(e.valeurCarte, 'Tirée');
      expect(e.valeurTirages, '1 par jour chacun');
    });

    test('jamais moins de 0 Oui / Non', () {
      expect(_etat(ouiNon: 5).valeurOuiNon, '0 sur 1');
    });
  });

  group('ancien temps en réponses (1 réponse ~ 4 min)', () {
    test('arrondi au-dessus, jamais d’heures', () {
      expect(ConsultationController.reponsesPour(0), 0);
      expect(ConsultationController.reponsesPour(1), 1);
      expect(ConsultationController.reponsesPour(240), 1);
      expect(ConsultationController.reponsesPour(241), 2);
      expect(ConsultationController.formatEnReponses(14220), '60 réponses');
    });
  });

  testWidgets('Accueil compact : 4 cases, avis gratuit à la place des '
      'tirages', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TonCompteCarte(
            prefixe: 'home-compte',
            onglet: 0,
            compact: true,
            avisLoader: () async =>
                const AvisStatut(actif: true, gratuit: true),
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();
    expect(find.text('TON COMPTE AUJOURD’HUI'), findsOneWidget);
    expect(find.byKey(const Key('home-compte-reponses')), findsOneWidget);
    expect(find.byKey(const Key('home-compte-oui-non')), findsOneWidget);
    expect(find.text('1 sur 1'), findsOneWidget);
    expect(find.text('À tirer'), findsOneWidget);
    expect(find.text('1 gratuit'), findsOneWidget);
    expect(find.byKey(const Key('home-compte-tirages')), findsNothing);
    expect(find.textContaining(' min'), findsNothing);
  });

  group('mot de motivation du jour', () {
    test('numéro retiré', () {
      expect(
        phraseSansNumero('001 — Debout. Une nouvelle journée commence.'),
        'Debout. Une nouvelle journée commence.',
      );
    });

    test('même phrase toute la journée, une autre le lendemain', () {
      final phrases = List.generate(50, (i) => 'P$i');
      final matin = phraseDuJour(phrases, DateTime(2026, 11, 19, 7));
      final soir = phraseDuJour(phrases, DateTime(2026, 11, 19, 23));
      final demain = phraseDuJour(phrases, DateTime(2026, 11, 20, 7));
      expect(matin, soir);
      expect(demain, isNot(matin));
    });

    testWidgets('carte affichée avec la phrase du jour', (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MotivationDuJour(
              chargeur: () async => ['Avance, même doucement.'],
              maintenant: () => DateTime(2026, 11, 19),
            ),
          ),
        ),
      );
      await t.pump();
      expect(find.text('TON MOT DE MOTIVATION'), findsOneWidget);
      expect(find.text('Avance, même doucement.'), findsOneWidget);
    });
  });
}
