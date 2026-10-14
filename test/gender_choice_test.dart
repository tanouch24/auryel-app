import 'package:auryel/data/gender_prefs.dart';
import 'package:auryel/widgets/gender_choice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('trois choix, le choix tapé remonte', (t) async {
    String? picked;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GenderChoice(value: null, onChanged: (v) => picked = v),
        ),
      ),
    );
    expect(find.text('Femme'), findsOneWidget);
    expect(find.text('Homme'), findsOneWidget);
    expect(find.text('Ne pas préciser'), findsOneWidget);
    await t.tap(find.text('Homme'));
    expect(picked, 'm');
    await t.tap(find.text('Ne pas préciser'));
    expect(picked, '');
  });

  test(
    'GenderPrefs : enregistre et relit, ignore une valeur inconnue',
    () async {
      SharedPreferences.setMockInitialValues({});
      expect(await GenderPrefs.load(), isNull);
      await GenderPrefs.save('f');
      expect(await GenderPrefs.load(), 'f');
      SharedPreferences.setMockInitialValues({GenderPrefs.key: 'x'});
      expect(await GenderPrefs.load(), isNull);
    },
  );
}
