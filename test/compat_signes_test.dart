import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/signes_zodiaque.dart';
import 'package:auryel/data/tirages_du_jour.dart';
import 'package:auryel/screens/compat_signes_screen.dart';

// Compatibilité par signes (18/11/2026) : gratuite, sans IA.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('12 signes, noms affichés -> slugs du serveur', () {
    expect(kSignesZodiaque.length, 12);
    expect(slugDuSigne('Bélier'), 'belier');
    expect(slugDuSigne('Gémeaux'), 'gemeaux');
    expect(slugDuSigne('Lion'), 'lion');
    expect(slugDuSigne(''), isNull);
  });

  testWidgets('choisir les deux signes, lire, partager, en parler', (t) async {
    t.view.physicalSize = const Size(1080, 4200);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final demandes = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: CompatSignesScreen(
          monSigne: 'lion',
          charger: (a, b) async {
            demandes.add('$a-$b');
            return {
              'titre': 'Lion et Scorpion',
              'resume': 'Une association intense mais délicate.',
              'sections': [
                {
                  'titre': 'En amour',
                  'texte': 'Le Lion aime de façon généreuse.',
                },
                {'titre': 'Au quotidien', 'texte': 'Deux caractères forts.'},
                {'titre': 'Conseil', 'texte': 'Dites ce que vous ressentez.'},
              ],
              'rapproche': ['Une attirance forte'],
              'eloigne': ['La jalousie'],
              'mention': 'Une lecture symbolique.',
            };
          },
        ),
      ),
    );
    await t.tap(find.byKey(const Key('compat-SON SIGNE-scorpion')));
    await t.pump();
    await t.tap(find.byKey(const Key('compat-lire')));
    await t.pumpAndSettle();
    expect(demandes, ['lion-scorpion']);
    expect(find.byKey(const Key('compat-resultat')), findsOneWidget);
    expect(find.text('CE QUI VOUS RAPPROCHE'), findsOneWidget);
    expect(find.byKey(const Key('partager-compat_signes')), findsOneWidget);
    expect(find.text('En parler à mon guide'), findsOneWidget);
    expect(await TiragesDuJour.fait(TiragesDuJour.compatSignes), isTrue);
  });
}
