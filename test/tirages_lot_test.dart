import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/consultation.dart';
import 'package:auryel/data/purchase.dart';
import 'package:auryel/data/tarot_deck.dart';
import 'package:auryel/data/tirages_du_jour.dart';
import 'package:auryel/screens/yes_no_screen.dart';
import 'package:auryel/widgets/explorer_share.dart';

// Onglet Tirages (18/11/2026, décisions de Nathanyel).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> grandEcran(WidgetTester t) async {
    t.view.physicalSize = const Size(1080, 3200);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
  }

  test('chaque arcane : ce que dit la carte et un conseil développé, sans '
      'certitude ni émoticône', () {
    final emoji = RegExp(r'[\u{1F300}-\u{1FAFF}]', unicode: true);
    for (final a in kTarotMajorArcana) {
      final c = kYesNoConseils[a.key];
      expect(c, isNotNull, reason: a.key);
      for (final t in [c!.$1, c.$2]) {
        expect(t.length, greaterThan(60), reason: a.key);
        expect(t, isNot(contains('certain')), reason: a.key);
        expect(t, isNot(contains('Reviens demain')), reason: a.key);
        expect(emoji.hasMatch(t), isFalse, reason: a.key);
      }
    }
    for (final v in YesNo.values) {
      expect(yesNoInvitationGuide(v), contains('avec ton guide'));
    }
  });

  testWidgets('Oui / Non : conseil, partage, plus de « Nouveau tirage »', (
    t,
  ) async {
    await grandEcran(t);
    await t.pumpWidget(MaterialApp(home: YesNoScreen(random: math.Random(3))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('yesno-deck')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('yesno-answer')), findsOneWidget);
    expect(find.byKey(const Key('yesno-sens')), findsOneWidget);
    expect(find.byKey(const Key('yesno-conseil')), findsOneWidget);
    expect(find.textContaining('avec ton guide'), findsOneWidget);
    expect(find.text('En parler à mon guide'), findsOneWidget);
    expect(find.byKey(const Key('partager-oui_non')), findsOneWidget);
    expect(find.text('Nouveau tirage'), findsNothing);
    // Toucher la carte une 2e fois ne retire pas la même question.
    await t.tap(find.byKey(const Key('yesno-deck')));
    await t.pumpAndSettle();
    expect(await YesNoQuota.faitesAujourdhui(), 1);
    expect(find.text('Poser une autre question (2 restantes)'), findsOneWidget);
  });

  testWidgets('Oui / Non : 3 questions par jour, puis « reviens demain »', (
    t,
  ) async {
    await grandEcran(t);
    await t.pumpWidget(MaterialApp(home: YesNoScreen(random: math.Random(5))));
    await t.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await t.tap(find.byKey(const Key('yesno-deck')));
      await t.pumpAndSettle();
      if (i < 2) {
        await t.tap(find.byKey(const Key('yesno-autre')));
        await t.pumpAndSettle();
      }
    }
    expect(find.byKey(const Key('yesno-autre')), findsNothing);
    expect(find.byKey(const Key('yesno-dernier')), findsOneWidget);
    expect(await YesNoQuota.faitesAujourdhui(), 3);

    // Réouverture le même jour : plus de question possible.
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: YesNoScreen(random: math.Random(5))));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('yesno-fini')), findsOneWidget);
    await t.tap(find.byKey(const Key('yesno-deck')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('yesno-answer')), findsNothing);
  });

  test('Oui / Non : le compteur repart à zéro le lendemain', () async {
    final hier = DateTime(2026, 11, 17, 22);
    await YesNoQuota.ajouter(now: hier);
    await YesNoQuota.ajouter(now: hier);
    expect(await YesNoQuota.faitesAujourdhui(now: hier), 2);
    expect(
      await YesNoQuota.faitesAujourdhui(now: DateTime(2026, 11, 18, 8)),
      0,
    );
  });

  test('carte du jour : faite aujourd’hui, revient demain', () async {
    final jour = DateTime(2026, 11, 18, 9);
    expect(
      await TiragesDuJour.fait(TiragesDuJour.carteDuJour, now: jour),
      isFalse,
    );
    await TiragesDuJour.marquer(TiragesDuJour.carteDuJour, now: jour);
    expect(
      await TiragesDuJour.fait(TiragesDuJour.carteDuJour, now: jour),
      isTrue,
    );
    expect(
      await TiragesDuJour.fait(
        TiragesDuJour.carteDuJour,
        now: DateTime(2026, 11, 19, 7),
      ),
      isFalse,
    );
  });

  test('#auryel ajouté une seule fois à chaque partage', () {
    expect(avecHashtagAuryel('Ma pensée du jour'), 'Ma pensée du jour #auryel');
    expect(avecHashtagAuryel('Déjà #auryel'), 'Déjà #auryel');
  });

  test('achat « 1 tirage » branché comme les consultations', () {
    expect(kTirageProductId, 'auryel_tirage');
    expect(kConsumableProductIds, contains(kTirageProductId));
  });

  test('crédits « tirage » lus dans le bloc time.replies', () {
    final s = ConsultationTimeState.fromJson({
      'first_free_remaining_seconds': 0,
      'premium_remaining_seconds': 0,
      'purchased_remaining_seconds': 0,
      'total_remaining_seconds': 0,
      'window_active': false,
      'window_expires_at': null,
      'replies': {
        'free_remaining': 0,
        'premium_remaining': 0,
        'purchased_remaining': 20,
        'per_consultation': 20,
        'tirage_credits': 2,
      },
    });
    expect(s.tirageCredits, 2);
    expect(s.repliesPerConsultation, 20);
    expect(s.toJson()['replies']['tirage_credits'], 2);
  });
}
