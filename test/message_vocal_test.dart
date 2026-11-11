// 11/11/2026 : la présentation du guide est un message vocal, jamais joué
// tout seul ; il se lance seulement quand la personne appuie dessus.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/advisor_audio.dart';
import 'package:auryel/widgets/message_vocal.dart';

class _FauxLecteur implements AdvisorAudio {
  final lus = <String>[];
  int arrets = 0;

  @override
  Future<void> play(
    String assetPath, {
    Duration fadeIn = Duration.zero,
  }) async => lus.add(assetPath);

  @override
  Future<void> stop() async => arrets++;

  @override
  void dispose() {}
}

void main() {
  testWidgets('vocal : durée affichée, rien ne joue sans appui', (t) async {
    final lecteur = _FauxLecteur();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageVocal(
            assetPath: 'vocaux/luna_presentation.mp3',
            audio: lecteur,
          ),
        ),
      ),
    );
    expect(find.text('0:16'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(lecteur.lus, isEmpty);

    await t.tap(find.byKey(const Key('message-vocal')));
    await t.pump();
    expect(lecteur.lus, ['vocaux/luna_presentation.mp3']);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('0:15'), findsOneWidget);

    // Deuxième appui : arrêt.
    await t.tap(find.byKey(const Key('message-vocal')));
    await t.pump();
    expect(lecteur.arrets, 1);
    expect(find.text('0:16'), findsOneWidget);
  });

  testWidgets('vocal : revient au début à la fin de l’écoute', (t) async {
    final lecteur = _FauxLecteur();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageVocal(
            assetPath: 'vocaux/kael_presentation.mp3',
            audio: lecteur,
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const Key('message-vocal')));
    await t.pump();
    await t.pump(const Duration(seconds: 14));
    expect(find.text('0:13'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });
}
