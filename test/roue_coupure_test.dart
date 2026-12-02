import 'dart:io';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/widgets/roue_reponses.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 409 `already_used` avec le gain crédité, comme le serveur le renvoie.
class _DejaTourne extends ApiException {
  _DejaTourne() : super(409, code: 'already_used');
  @override
  // ignore: overridden_fields
  final Map<String, dynamic> details = const {
    'error': 'already_used',
    'prize': 2,
    'free_replies_remaining': 2,
  };
}

Widget _roue(Future<RoueTour> Function() onSpin) => MaterialApp(
  home: Scaffold(
    body: RoueReponsesDialog(
      guideName: 'Léa',
      onSpin: onSpin,
      spinDuration: const Duration(milliseconds: 10),
      retryDelays: const [Duration(milliseconds: 5), Duration(milliseconds: 5)],
    ),
  ),
);

void main() {
  testWidgets('coupure puis reprise : le tour est rejoué et le gain affiché', (
    t,
  ) async {
    var appels = 0;
    await t.pumpWidget(
      _roue(() async {
        appels++;
        if (appels == 1) throw const SocketException('coupé');
        return const RoueTour(prize: 3, freeRepliesRemaining: 3);
      }),
    );
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pumpAndSettle();
    expect(appels, 2);
    expect(find.text('+3 réponses'), findsOneWidget);
  });

  testWidgets('coupure, crédité côté serveur : 409 relu, gain affiché', (
    t,
  ) async {
    var appels = 0;
    await t.pumpWidget(
      _roue(() async {
        appels++;
        if (appels == 1) throw const SocketException('coupé');
        throw _DejaTourne();
      }),
    );
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pumpAndSettle();
    expect(find.text('+2 réponses'), findsOneWidget);
    expect(find.byKey(const Key('roue-continuer')), findsOneWidget);
  });

  testWidgets('réseau toujours coupé : message, roue relançable', (t) async {
    var appels = 0;
    await t.pumpWidget(
      _roue(() async {
        appels++;
        throw const SocketException('coupé');
      }),
    );
    await t.tap(find.byKey(const Key('roue-lancer')));
    await t.pumpAndSettle();
    expect(appels, 3);
    expect(find.textContaining('Pas de connexion'), findsOneWidget);
    expect(find.byKey(const Key('roue-lancer')), findsOneWidget);
  });
}
