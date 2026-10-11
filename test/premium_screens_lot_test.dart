import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/screens/ebook_reader_screen.dart';
import 'package:auryel/theme/auryel_theme.dart';
import 'package:auryel/widgets/premium_decor.dart';
import 'package:auryel/widgets/premium_page_scaffold.dart';

void main() {
  test('écrans repris en premium : plus de Material par défaut', () {
    for (final path in const [
      'lib/screens/exercise_detail_screen.dart',
      'lib/screens/wellbeing_library_screen.dart',
      'lib/screens/ebook_reader_screen.dart',
      'lib/screens/photo_explorer_screen.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(
        RegExp(r'(?<![A-Za-z])Icons\.').hasMatch(src),
        isFalse,
        reason: '$path : icône Material',
      );
      expect(src.contains('FilledButton'), isFalse, reason: path);
      expect(
        RegExp(r'(?<![A-Za-z_])Card\(').hasMatch(src),
        isFalse,
        reason: path,
      );
      expect(
        RegExp(r'(?<![A-Za-z_])ListTile\(').hasMatch(src),
        isFalse,
        reason: path,
      );
      expect(
        src.contains('Color(0x'),
        isFalse,
        reason: '$path : couleur en dur',
      );
    }
  });

  testWidgets('PremiumPageScaffold : fond nuit étoilé + titre', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: PremiumPageScaffold(title: 'Titre', body: Text('corps')),
      ),
    );
    expect(find.byType(NightSkyBackground), findsOneWidget);
    expect(find.text('Titre'), findsOneWidget);
    expect(find.text('corps'), findsOneWidget);
  });

  testWidgets('lecteur PDF : indicateur de chargement avec progression', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AuryelTheme.dark,
        home: const Scaffold(
          body: EbookLoadingIndicator(bytesDownloaded: 50, totalBytes: 200),
        ),
      ),
    );
    expect(find.byKey(const Key('ebook-loading')), findsOneWidget);
    expect(find.text('25 %'), findsOneWidget);
    final spinner = t.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(spinner.value, closeTo(0.25, 0.001));
  });

  testWidgets('lecteur PDF : taille inconnue -> indicateur indéterminé', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: EbookLoadingIndicator(bytesDownloaded: 10, totalBytes: null),
        ),
      ),
    );
    expect(find.text('Un instant.'), findsOneWidget);
    final spinner = t.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(spinner.value, isNull);
  });

  testWidgets('lecteur PDF : lien invalide -> message premium, pas de crash', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: EbookReaderScreen(title: 'Guide', url: 'ftp://x'),
      ),
    );
    expect(
      find.text('Ce guide est momentanément indisponible. Réessaie plus tard.'),
      findsOneWidget,
    );
    expect(find.byType(NightSkyBackground), findsOneWidget);
  });
}
