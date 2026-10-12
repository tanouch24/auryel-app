import 'package:auryel/services/app_update_alert.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('fenêtre « mis à jour » : nouveautés et fermeture', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const AppUpdateDialog(),
              ),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('app-update-dialog')), findsOneWidget);
    expect(find.text('Auryel a été mis à jour'), findsOneWidget);
    for (final item in kWhatsNew) {
      expect(find.text(item), findsOneWidget);
    }
    await t.tap(find.text('C’est parti'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('app-update-dialog')), findsNothing);
  });
}
