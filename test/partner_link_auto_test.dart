import 'package:flutter_test/flutter_test.dart';
import 'package:auryel/data/partner_link_auto.dart';

void main() {
  test('code partenaire lu depuis la source d\'installation', () {
    expect(codePartenaireDepuis('source=partner&medium=link&campaign=luna'), 'LUNA');
    expect(codePartenaireDepuis('source=invite&campaign=ABCDEF'), isNull);
    expect(codePartenaireDepuis('source=partner&campaign=a'), isNull);
    expect(codePartenaireDepuis(null), isNull);
    expect(codePartenaireDepuis(''), isNull);
  });
}
