import 'package:auryel/data/birth_date_parser.dart';
import 'package:auryel/widgets/birth_date_input_formatter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Saisie de la date de naissance : barres automatiques (19/10/2026).
void main() {
  const f = BirthDateInputFormatter();

  String typeAll(String keys) {
    var v = TextEditingValue.empty;
    for (final ch in keys.split('')) {
      final t = v.text + ch;
      v = f.formatEditUpdate(
        v,
        TextEditingValue(
          text: t,
          selection: TextSelection.collapsed(offset: t.length),
        ),
      );
    }
    return v.text;
  }

  String backspace(String text) {
    final t = text.substring(0, text.length - 1);
    return f
        .formatEditUpdate(
          TextEditingValue(text: text),
          TextEditingValue(
            text: t,
            selection: TextSelection.collapsed(offset: t.length),
          ),
        )
        .text;
  }

  test('frappe chiffre par chiffre', () {
    expect(typeAll('1'), '1');
    expect(typeAll('14'), '14');
    expect(typeAll('140'), '14/0');
    expect(typeAll('14031994'), '14/03/1994');
    expect(parseBirthDate(typeAll('14031994')), isNotNull);
    expect(typeAll('140319941'), '14/03/1994', reason: '8 chiffres au plus');
  });

  test('barres tapées à la main et effacement', () {
    expect(typeAll('14/03/1994'), '14/03/1994');
    expect(typeAll('4/3/1994'), '4/3/1994');
    expect(backspace('14/03/1'), '14/03');
    expect(backspace('14/0'), '14');
  });

  test('saisies en lettres ou autres séparateurs : intactes', () {
    expect(typeAll('17 mai 2000'), '17 mai 2000');
    expect(typeAll('14-03-1994'), '14-03-1994');
    expect(typeAll('14.03.1994'), '14.03.1994');
  });

  test('collage de 8 chiffres', () {
    final v = f.formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: '14031994'),
    );
    expect(v.text, '14/03/1994');
  });
}
