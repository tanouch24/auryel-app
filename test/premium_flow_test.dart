import 'dart:io';

import 'package:flutter_test/flutter_test.dart';


void main() {
  // O — aucune constante debug de bloc consultation ne subsiste dans l'accueil.
  test('O — home_screen.dart ne contient plus _debugConsultationState', () {
    final src = File('lib/screens/home_screen.dart').readAsStringSync();
    expect(src.contains('_debugConsultationState'), isFalse);
    expect(src.contains('Variable de test pour visualiser'), isFalse);
  });
}
