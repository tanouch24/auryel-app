import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/widgets/action_feedback.dart';

void main() {
  testWidgets('showRetrySnackBar affiche un message sobre « … Réessaie. »', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showRetrySnackBar(
                context,
                'Impossible de retirer ce proche. Réessaie.',
              ),
              child: const Text('agir'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('agir'));
    await t.pump();
    expect(find.byKey(const Key('action-error-snackbar')), findsOneWidget);
    expect(
      find.text('Impossible de retirer ce proche. Réessaie.'),
      findsOneWidget,
    );
  });

  testWidgets('sans ScaffoldMessenger : aucune exception', (t) async {
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (context) {
            showRetrySnackBar(context, 'x');
            return const SizedBox();
          },
        ),
      ),
    );
    expect(t.takeException(), isNull);
  });

  test('les erreurs d’actions signalées passent par le helper commun', () {
    for (final path in const [
      'lib/screens/relatives_screen.dart',
      'lib/screens/wellbeing_program_screen.dart',
      // tirage_screen : son seul appel (déblocage par vidéo) est retiré le
      // 11/11/2026.
      'lib/screens/rewards_wallet_screen.dart',
    ]) {
      expect(
        File(path).readAsStringSync().contains('showRetrySnackBar('),
        isTrue,
        reason: path,
      );
    }
  });

  test('Explorer : un seul libellé « En parler à mon guide »', () {
    for (final path in const [
      'lib/screens/photo_explorer_screen.dart',
      'lib/screens/dreams_screen.dart',
      'lib/screens/compatibility_screen.dart',
      'lib/screens/crystal_ball_screen.dart',
      'lib/screens/tirage_screen.dart',
      'lib/screens/yes_no_screen.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src.contains('En parler à mon guide'), isTrue, reason: path);
      expect(src.contains('En parler avec'), isFalse, reason: path);
    }
  });
}
