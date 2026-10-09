import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/widgets/gift_wheel_dialog.dart';

// Roue cadeau (09/10/2026) : toutes les cases sont des minutes, la roue
// s'arrête toujours sur « +3 min », le crédit vient du serveur.

Widget _host(Future<GiftWheelResult?> Function() onSpin) => MaterialApp(
  home: Scaffold(
    body: GiftWheelDialog(
      guideName: 'Raphaël',
      onSpin: onSpin,
      spinDuration: const Duration(milliseconds: 300),
    ),
  ),
);

void main() {
  test('aucune case perdante, la case gagnante vaut 3 minutes', () {
    expect(GiftWheelDialog.segments.every((m) => m > 0), isTrue);
    expect(GiftWheelDialog.segments[GiftWheelDialog.winningIndex], 3);
  });

  testWidgets('lancer la roue -> 1 appel serveur -> +3 minutes offertes', (
    t,
  ) async {
    var calls = 0;
    await t.pumpWidget(
      _host(() async {
        calls++;
        return const GiftWheelResult(
          eligible: true,
          credited: true,
          creditedSeconds: 180,
        );
      }),
    );
    expect(find.text('Attends, Raphaël a un cadeau pour toi'), findsOneWidget);

    await t.tap(find.byKey(const Key('gift-wheel-spin')));
    await t.pump();
    // Un 2e appui pendant que la roue tourne ne relance rien.
    await t.tap(find.byKey(const Key('gift-wheel-spin')));
    await t.pumpAndSettle();

    expect(calls, 1);
    expect(find.text('+3 minutes offertes avec Raphaël.'), findsOneWidget);
    expect(find.text('Continuer avec Raphaël'), findsOneWidget);
  });

  testWidgets('refus ou panne serveur -> message neutre, bouton Fermer', (
    t,
  ) async {
    await t.pumpWidget(_host(() async => throw Exception('réseau')));
    await t.tap(find.byKey(const Key('gift-wheel-spin')));
    await t.pumpAndSettle();
    expect(find.text('Ce cadeau n’est plus disponible.'), findsOneWidget);
    expect(find.text('Fermer'), findsOneWidget);
  });

  test('roue question : la case gagnante est une question', () {
    expect(
      GiftWheelDialog.questionLabels[GiftWheelDialog.winningIndex],
      'Question',
    );
    expect(
      GiftWheelDialog.questionLabels,
      hasLength(GiftWheelDialog.segments.length),
    );
  });

  testWidgets('roue question -> « Poser ma question à Luna »', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GiftWheelDialog(
            guideName: 'Luna',
            variant: GiftWheelVariant.question,
            spinDuration: const Duration(milliseconds: 200),
            onSpin: () async => const GiftWheelResult(
              eligible: true,
              credited: true,
              creditedSeconds: 0,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Luna t’a réservé un tirage'), findsOneWidget);
    await t.tap(find.byKey(const Key('gift-wheel-spin')));
    await t.pumpAndSettle();
    expect(find.text('Une question offerte à Luna.'), findsOneWidget);
    expect(find.text('Poser ma question à Luna'), findsOneWidget);
  });

  test('GiftWheelResult lit la réponse serveur', () {
    final r = GiftWheelResult.fromJson({
      'eligible': true,
      'credited': true,
      'credited_seconds': 180,
      'reason': null,
      'time': {'total_remaining_seconds': 180},
    });
    expect(r.credited, isTrue);
    expect(r.creditedSeconds, 180);
    expect(r.time!['total_remaining_seconds'], 180);
  });
}
