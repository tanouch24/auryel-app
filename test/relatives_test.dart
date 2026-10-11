import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/api/rewards_api.dart';

// « Mes proches » (11/10/2026).
void main() {
  test('Relative lit la réponse serveur', () {
    final r = Relative.fromJson({
      'id': 'a1',
      'name': 'Karim',
      'relation': 'mon copain',
      'birth_date': '1994-08-05',
      'sign': 'Lion',
    });
    expect(r.name, 'Karim');
    expect(r.relation, 'mon copain');
    expect(r.birthDate, DateTime(1994, 8, 5));
    expect(r.sign, 'Lion');
    final minimal = Relative.fromJson({'id': 'b', 'name': 'Léa'});
    expect(minimal.birthDate, isNull);
    expect(minimal.relation, '');
  });
}
