import 'package:auryel/widgets/explorer_screen_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Explorer back button pops to the previous Explorer route', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: const Key('open-experience'),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(
                      leading: const ExplorerBackButton(),
                      automaticallyImplyLeading: false,
                    ),
                    body: const Text('Crystal'),
                  ),
                ),
              ),
              child: const Text('Explorer'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open-experience')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('explorer-back-button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('explorer-back-button')));
    await tester.pumpAndSettle();
    expect(find.text('Explorer'), findsOneWidget);
    expect(find.text('Crystal'), findsNothing);
  });

  testWidgets('Dreams and Compatibility use contextual input prompts', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: ListView(
            children: [
              TextField(
                decoration: explorerInputDecoration(
                  label: 'Ton rêve',
                  hint: 'Raconte ton rêve ici…',
                ),
              ),
              TextField(
                decoration: explorerInputDecoration(
                  label: 'Prénom de l’autre personne',
                  hint: 'Ex. Camille',
                ),
              ),
              TextField(
                decoration: explorerInputDecoration(
                  label: 'Contexte (facultatif)',
                  hint: 'Ami·e, rencontre, relation…',
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Raconte ton rêve ici…'), findsOneWidget);
    expect(find.text('Ex. Camille'), findsOneWidget);
    expect(find.text('Ami·e, rencontre, relation…'), findsOneWidget);
  });

  testWidgets(
    'Explorer input stays legible, focused, and scrollable on small screens',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);

      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: ListView(
              children: [
                const SizedBox(height: 420),
                TextField(
                  focusNode: focusNode,
                  maxLength: 280,
                  minLines: 2,
                  maxLines: 4,
                  scrollPadding: const EdgeInsets.only(bottom: 128),
                  onTapOutside: (_) => focusNode.unfocus(),
                  decoration: explorerInputDecoration(
                    label: 'Ta question ou ton intention',
                    hint: 'Écris ta question ici…',
                  ),
                ),
                const SizedBox(height: 32),
                const Text('CTA'),
              ],
            ),
          ),
        ),
      );

      final field = find.byType(TextField);
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      expect(focusNode.hasFocus, isTrue);
      expect(find.text('Ta question ou ton intention'), findsOneWidget);
      expect(find.text('Écris ta question ici…'), findsOneWidget);
      expect(find.text('0/280'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('CTA'));
      await tester.pump();
      expect(focusNode.hasFocus, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
