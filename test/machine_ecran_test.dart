import 'dart:io';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/screens/machine_arcanes_screen.dart';
import 'package:auryel/widgets/gold_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _tirage = MachineTirage(
  cartes: ['le_fou', 'la_lune', 'le_fou'],
  figure: 'paire',
  gain: 3,
  message: 'Une porte s’ouvre aujourd’hui : avance avec confiance.',
);

const _etatLibre = MachineEtat(
  disponible: true,
  jetons: 10,
  echanges: [MachineEchangeOffre(choix: 'reponse', cout: 10)],
);

const _etatJoue = MachineEtat(
  disponible: true,
  jetons: 13,
  tirageDuJour: _tirage,
);

const _resultat = MachineResultat(tirage: _tirage, jetons: 13, dejaJoue: false);

/// Écran ouvert par-dessus une page d'accueil, pour voir le `pop`.
Widget _app({
  MachineEtat etat = _etatLibre,
  required Future<MachineResultat> Function() onTirer,
  Future<MachineEtat> Function()? chargerEtat,
  Future<MachineEchangeResultat> Function(String, String)? onEchanger,
  void Function(String)? onSuite,
}) => MaterialApp(
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          key: const Key('ouvrir'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => MachineArcanesScreen(
                chargerEtat: chargerEtat ?? () async => etat,
                onTirer: onTirer,
                onSuite: onSuite,
                onEchanger:
                    onEchanger ??
                    (choix, ref) async => MachineEchangeResultat(
                      choix: choix,
                      jetons: 0,
                      dejaFait: false,
                    ),
                dureeRouleau: const Duration(milliseconds: 20),
                decalageArret: const Duration(milliseconds: 10),
                retryDelays: const [
                  Duration(milliseconds: 5),
                  Duration(milliseconds: 5),
                ],
                sons: false,
              ),
            ),
          ),
          child: const Text('ouvrir'),
        ),
      ),
    ),
  ),
);

Future<void> _ouvrir(
  WidgetTester t, {
  MachineEtat etat = _etatLibre,
  required Future<MachineResultat> Function() onTirer,
  Future<MachineEtat> Function()? chargerEtat,
  Future<MachineEchangeResultat> Function(String, String)? onEchanger,
  void Function(String)? onSuite,
}) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    _app(
      etat: etat,
      onTirer: onTirer,
      chargerEtat: chargerEtat,
      onEchanger: onEchanger,
      onSuite: onSuite,
    ),
  );
  await t.tap(find.byKey(const Key('ouvrir')));
  await t.pumpAndSettle();
}

bool _tirerActif(WidgetTester t) =>
    t.widget<AuryelGoldButton>(find.byKey(const Key('machine-tirer'))).enabled;

Finder _dans(String cle, Finder f) =>
    find.descendant(of: find.byKey(Key(cle)), matching: f);

void _cartesAffichees() {
  expect(_dans('machine-rouleau-0', find.text('Le Fou')), findsOneWidget);
  expect(_dans('machine-rouleau-1', find.text('La Lune')), findsOneWidget);
  expect(_dans('machine-rouleau-2', find.text('Le Fou')), findsOneWidget);
}

final _interdits = RegExp(
  r'machine à sous|casino|jackpot|\bmises?\b|\bparis?\b|777|pièce|loterie|'
  r'tombola|\bloto\b|gros lot',
  caseSensitive: false,
);

void _aucunMotInterdit(WidgetTester t) {
  for (final w in t.widgetList<Text>(find.byType(Text))) {
    final s = w.data ?? w.textSpan?.toPlainText() ?? '';
    expect(_interdits.hasMatch(s), isFalse, reason: 'texte interdit : $s');
  }
}

void main() {
  testWidgets('pas encore joué : Tirer lance un tirage et l’affiche', (
    t,
  ) async {
    var appels = 0;
    await _ouvrir(
      t,
      onTirer: () async {
        appels++;
        return _resultat;
      },
    );
    expect(_tirerActif(t), isTrue);
    expect(find.text('10 jetons'), findsOneWidget);
    // Les jetons du jour ont pu être pris par un autre jeu : rien de promis.
    expect(
      find.text("Chaque jour, trois arcanes t'apportent un message."),
      findsOneWidget,
    );
    expect(find.textContaining('des jetons'), findsNothing);
    final indice = t
        .widget<Semantics>(
          find
              .ancestor(
                of: find.byKey(const Key('machine-tirer')),
                matching: find.byType(Semantics),
              )
              .first,
        )
        .properties
        .hint;
    expect(indice, contains('le message'));
    expect(indice, isNot(contains('gain')));

    await t.tap(find.byKey(const Key('machine-tirer')));
    await t.pumpAndSettle();

    expect(appels, 1);
    _cartesAffichees();
    expect(
      _dans('machine-message', find.textContaining('Une porte s’ouvre')),
      findsOneWidget,
    );
    expect(
      t.widget<Text>(find.byKey(const Key('machine-solde'))).data,
      '13 jetons',
    );
    expect(find.text('+3 jetons'), findsOneWidget);
    expect(_tirerActif(t), isFalse);
  });

  testWidgets('deux appuis rapides puis le manche : un seul appel', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      onTirer: () async {
        appels++;
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return _resultat;
      },
    );
    await t.tap(find.byKey(const Key('machine-tirer')));
    await t.tap(find.byKey(const Key('machine-tirer')), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 5));
    await t.drag(
      find.byKey(const Key('machine-manche')),
      const Offset(0, 200),
      warnIfMissed: false,
    );
    await t.pumpAndSettle();
    expect(appels, 1);
    _cartesAffichees();
  });

  testWidgets('manche tiré au-delà de la moitié : déclenche', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      onTirer: () async {
        appels++;
        return _resultat;
      },
    );
    await t.drag(find.byKey(const Key('machine-manche')), const Offset(0, 140));
    await t.pumpAndSettle();
    expect(appels, 1);
    _cartesAffichees();
  });

  testWidgets('manche à peine tiré : rien ne part', (t) async {
    var appels = 0;
    await _ouvrir(
      t,
      onTirer: () async {
        appels++;
        return _resultat;
      },
    );
    await t.drag(find.byKey(const Key('machine-manche')), const Offset(0, 25));
    await t.pumpAndSettle();
    expect(appels, 0);
    expect(_tirerActif(t), isTrue);
  });

  testWidgets('coupure puis reprise : un seul résultat, aucune erreur', (
    t,
  ) async {
    var appels = 0;
    await _ouvrir(
      t,
      onTirer: () async {
        appels++;
        if (appels == 1) throw const SocketException('coupé');
        return const MachineResultat(
          tirage: _tirage,
          jetons: 13,
          dejaJoue: true,
        );
      },
    );
    await t.tap(find.byKey(const Key('machine-tirer')));
    await t.pumpAndSettle();
    expect(appels, 2);
    _cartesAffichees();
    expect(find.text('+3 jetons'), findsOneWidget);
    expect(find.textContaining('Connexion perdue'), findsNothing);
  });

  testWidgets('trois échecs : message, Réessayer relance', (t) async {
    var appels = 0;
    var reseau = false;
    await _ouvrir(
      t,
      onTirer: () async {
        appels++;
        if (!reseau) throw const SocketException('coupé');
        return _resultat;
      },
    );
    await t.tap(find.byKey(const Key('machine-tirer')));
    await t.pumpAndSettle();
    expect(appels, 3);
    expect(find.text("Connexion perdue. Ton tirage t'attend."), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(_tirerActif(t), isTrue);

    reseau = true;
    await t.tap(find.text('Réessayer'));
    await t.pumpAndSettle();
    expect(appels, 4);
    _cartesAffichees();
    expect(find.textContaining('Connexion perdue'), findsNothing);
  });

  testWidgets('déjà joué renvoyé par le serveur : affiché comme un tirage', (
    t,
  ) async {
    await _ouvrir(
      t,
      onTirer: () async =>
          const MachineResultat(tirage: _tirage, jetons: 13, dejaJoue: true),
    );
    await t.tap(find.byKey(const Key('machine-tirer')));
    await t.pumpAndSettle();
    _cartesAffichees();
    expect(find.text('+3 jetons'), findsOneWidget);
    expect(find.textContaining('Connexion perdue'), findsNothing);
  });

  testWidgets('tirage du jour déjà fait à l’ouverture : cartes posées', (
    t,
  ) async {
    var appels = 0;
    await _ouvrir(
      t,
      etat: _etatJoue,
      onTirer: () async {
        appels++;
        return _resultat;
      },
    );
    _cartesAffichees();
    expect(_tirerActif(t), isFalse);
    expect(find.textContaining('Reviens demain'), findsOneWidget);
    expect(
      t.widget<Text>(find.byKey(const Key('machine-solde'))).data,
      '13 jetons',
    );
    await t.drag(
      find.byKey(const Key('machine-manche')),
      const Offset(0, 200),
      warnIfMissed: false,
    );
    await t.pumpAndSettle();
    expect(appels, 0);
  });

  testWidgets('animations réduites : les cartes se posent directement', (
    t,
  ) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _ouvrir(t, onTirer: () async => _resultat);
    await t.tap(find.byKey(const Key('machine-tirer')));
    await t.pump();
    await t.pump();
    _cartesAffichees();
    expect(find.text('+3 jetons'), findsOneWidget);
  });

  testWidgets('403 détresse : l’écran se ferme sans message', (t) async {
    await _ouvrir(
      t,
      onTirer: () async =>
          throw ApiForbiddenException(const {}, code: 'distress'),
    );
    await t.tap(find.byKey(const Key('machine-tirer')));
    await t.pumpAndSettle();
    expect(find.byType(MachineArcanesScreen), findsNothing);
    expect(find.byKey(const Key('ouvrir')), findsOneWidget);
  });

  testWidgets('bouton son : coupe puis rétablit', (t) async {
    await _ouvrir(t, onTirer: () async => _resultat);
    final son = find.byKey(const Key('machine-son'));
    expect(find.byTooltip('Couper le son'), findsOneWidget);
    await t.tap(son);
    await t.pump();
    expect(find.byTooltip('Remettre le son'), findsOneWidget);
    await t.tap(son);
    await t.pump();
    expect(find.byTooltip('Couper le son'), findsOneWidget);
  });

  testWidgets('aucun mot interdit, avant, pendant et après le tirage', (
    t,
  ) async {
    var appels = 0;
    await _ouvrir(
      t,
      onTirer: () async {
        appels++;
        if (appels <= 3) throw const SocketException('coupé');
        return _resultat;
      },
    );
    _aucunMotInterdit(t);
    expect(find.text('La Machine des Arcanes'), findsOneWidget);
    await t.tap(find.byKey(const Key('machine-tirer')));
    await t.pump(const Duration(milliseconds: 2));
    _aucunMotInterdit(t);
    await t.pumpAndSettle();
    _aucunMotInterdit(t);
    await t.tap(find.text('Réessayer'));
    await t.pumpAndSettle();
    _aucunMotInterdit(t);
    expect(find.byKey(const Key('machine-echanger')), findsOneWidget);

    final source = File('lib/screens/machine_arcanes_screen.dart')
        .readAsStringSync();
    expect(_interdits.hasMatch(source), isFalse);
  });

  testWidgets(
    'manche : un geste annulé avant le glissé ne laisse rien d’armé',
    (t) async {
      var appels = 0;
      await _ouvrir(
        t,
        onTirer: () async {
          appels++;
          return _resultat;
        },
      );
      final manche = find.byKey(const Key('machine-manche'));
      final g = await t.startGesture(t.getCenter(manche));
      await g.cancel();
      await t.pumpAndSettle();
      expect(appels, 0);
      await t.drag(manche, const Offset(0, 25));
      await t.pumpAndSettle();
      expect(appels, 0);
    },
  );

  testWidgets('message du jour : les phrases sont lues séparées', (t) async {
    final handle = t.ensureSemantics();
    const collee = MachineTirage(
      cartes: ['le_fou', 'la_lune', 'le_fou'],
      figure: 'paire',
      gain: 3,
      message: 'Les ombres se lèvent.Une porte s’ouvre.\nAvance sans peur.',
    );
    await _ouvrir(
      t,
      onTirer: () async =>
          const MachineResultat(tirage: collee, jetons: 13, dejaJoue: false),
    );
    await t.tap(find.byKey(const Key('machine-tirer')));
    await t.pumpAndSettle();
    expect(
      find.bySemanticsLabel(
        'Les ombres se lèvent. Une porte s’ouvre. Avance sans peur.',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('403 premium_reply_only : l’état est relu à la fermeture', (
    t,
  ) async {
    var lectures = 0;
    await _ouvrir(
      t,
      chargerEtat: () async {
        lectures++;
        return _etatLibre;
      },
      onTirer: () async => _resultat,
      onEchanger: (c, r) async => throw ApiForbiddenException(const {
        'error': 'premium_reply_only',
      }, code: 'premium_reply_only'),
    );
    expect(lectures, 1);
    await t.tap(find.byKey(const Key('machine-echanger')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('echange-reponse')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(
      find.text('Avec Premium, tes jetons se changent en réponses.'),
      findsOneWidget,
    );
    expect(lectures, 1); // pas avant la fermeture
    await t.tap(find.byKey(const Key('echange-fermer')));
    await t.pumpAndSettle();
    expect(lectures, 2);
    expect(find.byType(MachineArcanesScreen), findsOneWidget);
  });

  testWidgets('échange réussi : « Parler à ton guide » ferme et route', (
    t,
  ) async {
    final suites = <String>[];
    await _ouvrir(
      t,
      onTirer: () async => _resultat,
      onSuite: suites.add,
      onEchanger: (c, r) async =>
          MachineEchangeResultat(choix: c, jetons: 0, dejaFait: false),
    );
    await t.tap(find.byKey(const Key('machine-echanger')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('echange-reponse')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(
      t.widget<Text>(find.byKey(const Key('machine-solde'))).data,
      '0 jeton',
    );
    await t.tap(find.byKey(const Key('echange-suite-reponse')));
    await t.pumpAndSettle();
    expect(suites, ['reponse']);
    expect(find.byType(MachineArcanesScreen), findsNothing);
  });

  testWidgets('liste d’offres vide : le bouton Échanger est absent', (t) async {
    await _ouvrir(
      t,
      etat: const MachineEtat(disponible: true, jetons: 10),
      onTirer: () async => _resultat,
    );
    expect(find.byKey(const Key('machine-echanger')), findsNothing);
  });

  testWidgets('gain 0 : pas de « +0 jeton », jetons du jour déjà gagnés', (
    t,
  ) async {
    const tirage0 = MachineTirage(
      cartes: ['le_fou', 'la_lune', 'le_fou'],
      figure: 'paire',
      gain: 0,
      message: 'Une porte s’ouvre aujourd’hui : avance avec confiance.',
    );
    await _ouvrir(
      t,
      onTirer: () async =>
          const MachineResultat(tirage: tirage0, jetons: 10, dejaJoue: false),
    );
    await t.tap(find.byKey(const Key('machine-tirer')));
    await t.pumpAndSettle();
    _cartesAffichees();
    expect(find.byKey(const Key('machine-gain')), findsNothing);
    expect(find.textContaining('+0'), findsNothing);
    expect(find.byKey(const Key('machine-gain-pris')), findsOneWidget);
    expect(find.text('Tes jetons du jour sont déjà gagnés'), findsOneWidget);
    expect(find.byKey(const Key('machine-serie')), findsNothing);
    _aucunMotInterdit(t);
  });

  testWidgets('bonus de série : annoncé sous le gain', (t) async {
    await _ouvrir(
      t,
      onTirer: () async => const MachineResultat(
        tirage: _tirage,
        jetons: 18,
        dejaJoue: false,
        serie: SalleSerie(jours: 7),
        bonusSerie: 5,
      ),
    );
    await t.tap(find.byKey(const Key('machine-tirer')));
    await t.pumpAndSettle();
    expect(find.text('+3 jetons'), findsOneWidget);
    expect(
      t.widget<Text>(find.byKey(const Key('machine-serie'))).data,
      'Série de 7 jours : +5 jetons',
    );
  });
}
