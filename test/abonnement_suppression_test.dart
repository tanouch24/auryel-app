import 'package:auryel/data/legal_link_launcher.dart';
import 'package:auryel/widgets/abonnement_apres_suppression.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Launcher implements LegalLinkLauncher {
  final opened = <String>[];
  @override
  Future<bool> open(String url) async {
    opened.add(url);
    return true;
  }
}

Future<_Launcher> _pump(WidgetTester t) async {
  final l = _Launcher();
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(body: AbonnementApresSuppression(launcher: l)),
    ),
  );
  return l;
}

void main() {
  testWidgets('iOS : avertissement App Store et lien Apple', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final l = await _pump(t);
    expect(find.textContaining('App Store'), findsOneWidget);
    await t.tap(find.byKey(const Key('gerer-abonnement-magasin')));
    expect(l.opened, [AbonnementApresSuppression.appleUrl]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Android : avertissement Google Play et lien Play', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final l = await _pump(t);
    expect(find.textContaining('Google Play'), findsOneWidget);
    await t.tap(find.byKey(const Key('gerer-abonnement-magasin')));
    expect(l.opened, [AbonnementApresSuppression.googleUrl]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('autre plateforme : rien', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    await _pump(t);
    expect(find.byKey(const Key('gerer-abonnement-magasin')), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
