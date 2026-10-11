import 'package:auryel/data/thought_widget_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('titre de la rubrique ciel du jour du widget', () {
    expect(ThoughtWidgetSync.skyLabel('Gémeaux'), 'TON CIEL DU JOUR · GÉMEAUX');
    expect(ThoughtWidgetSync.skyLabel(null), 'TON CIEL DU JOUR');
    expect(ThoughtWidgetSync.skyLabel('  '), 'TON CIEL DU JOUR');
  });

  test('horoscope vide : rien envoyé, aucune erreur', () async {
    await ThoughtWidgetSync.updateSky(sign: 'Lion', horoscope: '  ');
  });
}
