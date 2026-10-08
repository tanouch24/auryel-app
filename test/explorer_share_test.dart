import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/data/structured_explorer.dart';
import 'package:auryel/widgets/explorer_share.dart';

StructuredExplorerReading reading(String type, Map<String, dynamic> result) =>
    StructuredExplorerReading(
      readingId: 'r-1',
      experienceType: type,
      advisorId: 'luna',
      input: const {},
      result: result,
      createdAt: DateTime(2026, 10, 8),
    );

void main() {
  test('phrase clé par expérience, jamais la lecture complète', () {
    final palm = ExplorerShareContent.fromReading(
      reading('palm', {
        'hook': 'Tu aimes fort, mais tu choisis enfin qui mérite ton énergie.',
        'reading': {'heart_line': 'détail privé', 'synthesis': 'privé'},
      }),
    )!;
    expect(palm.phrase, startsWith('Tu aimes fort'));
    expect(palm.phrase, isNot(contains('privé')));
    expect(palm.invitation, 'Et toi, que dit ta main ?');

    final compat = ExplorerShareContent.fromReading(
      reading('compatibility', {'title': 'T', 'summary': 'Deux rythmes.'}),
    )!;
    expect(compat.phrase, 'Deux rythmes.');

    expect(
      ExplorerShareContent.fromReading(reading('dreams', const {})),
      isNull,
    );
  });

  test('coupe à la fin d’une phrase sous 170 caractères', () {
    final long =
        '${'Une première phrase assez longue pour remplir. ' * 3}'
        'Et une suite qui dépasse largement la limite fixée pour l’image.';
    final out = ExplorerShareContent.shorten(long);
    expect(out.length, lessThanOrEqualTo(170));
    expect(out, endsWith('.'));
  });

  test('lien Play Store suivi par expérience', () {
    final link = explorerShareStoreLink('palm');
    expect(
      link,
      startsWith(
        'https://play.google.com/store/apps/details?id=com.auryel.auryel',
      ),
    );
    expect(Uri.decodeComponent(link), contains('utm_campaign=palm'));
  });

  testWidgets('aperçu puis partage : image PNG + lien', (t) async {
    Uint8List? sharedImage;
    String? sharedText;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExplorerShareButton(
            reading: reading('palm', {'hook': 'Un nouveau cycle commence.'}),
            guideName: 'Luna',
            onShare: ({required image, required text}) async {
              sharedImage = image;
              sharedText = text;
            },
          ),
        ),
      ),
    );
    await t.tap(find.text('Partager mon résultat'));
    await t.pumpAndSettle();
    expect(find.text('«\u00A0Un nouveau cycle commence.\u00A0»'), findsOneWidget);
    expect(find.text('Luna, ton guide Auryel'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.byKey(const Key('explorer-share-confirm')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pumpAndSettle();
    expect(sharedImage, isNotNull);
    expect(sharedImage!.sublist(1, 4), [0x50, 0x4E, 0x47]); // « PNG »
    expect(sharedText, contains('play.google.com'));
  });
}
