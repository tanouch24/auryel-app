// Étape 7 (11/11/2026) : carte du jour à partager. Construite UNIQUEMENT à
// partir de la carte tirée (jamais de prénom, de question ni de lecture).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/widgets/carte_a_partager.dart';

void main() {
  test('carte connue -> nom, image et phrase générique de la carte', () {
    final c = CarteDuJour.depuis('l_etoile', guide: 'Luna')!;
    expect(c.nom, "L'Étoile");
    expect(c.image, 'assets/images/tarot/l_etoile.png');
    expect(c.message, contains('Étoile'));
    expect(c.guide, 'Luna');
  });

  test('carte inconnue -> rien à partager', () {
    expect(CarteDuJour.depuis('inconnue', guide: 'Luna'), isNull);
  });

  testWidgets('affiche : titre, carte, message du guide, sans prénom', (
    t,
  ) async {
    final c = CarteDuJour.depuis('l_etoile', guide: 'Luna')!;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 360, child: CarteDuJourPoster(carte: c)),
        ),
      ),
    );
    expect(find.text('TA CARTE DU JOUR'), findsOneWidget);
    expect(find.text("L'Étoile"), findsOneWidget);
    expect(find.text('Le message de Luna pour toi'), findsOneWidget);
    expect(find.textContaining('virtuel'), findsNothing);
    expect(find.textContaining('intelligence'), findsNothing);
  });

  testWidgets('feuille : bouton « Partager ma carte »', (t) async {
    final c = CarteDuJour.depuis('la_lune', guide: 'Orion')!;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => ouvrirCarteAPartager(context, carte: c),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('carte-du-jour-poster')), findsOneWidget);
    expect(find.text('Partager ma carte'), findsOneWidget);
  });
}
