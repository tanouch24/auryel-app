import 'dart:async';
import 'dart:io';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/auth_api.dart';
import 'package:auryel/api/consultation_api.dart';
import 'package:auryel/api/profile_api.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/api/tirage_api.dart';
import 'package:auryel/data/auth_repository.dart';
import 'package:auryel/data/token_store.dart';
import 'package:auryel/state/auth_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:auryel/config/app_mode.dart';
import 'package:auryel/state/consultation_controller.dart';
import 'package:auryel/widgets/gold_button.dart';
import 'package:auryel/widgets/machine_echange_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _deux = [
  MachineEchangeOffre(choix: 'reponse', cout: 10),
  MachineEchangeOffre(choix: 'tirage', cout: 25),
];

final _uuid4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

MachineEchangeResultat _ok(String choix, [int jetons = 2]) =>
    MachineEchangeResultat(choix: choix, jetons: jetons, dejaFait: false);

Future<void> _ouvrir(
  WidgetTester t, {
  int jetons = 12,
  List<MachineEchangeOffre> offres = _deux,
  required Future<MachineEchangeResultat> Function(String, String) onEchanger,
  void Function(MachineEchangeResultat?)? onFerme,
  void Function(String)? onSuite,
  VoidCallback? onEtatObsolete,
  ConsultationController? consultation,
}) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  Widget app = MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          key: const Key('ouvrir'),
          onPressed: () async {
            final r = await montrerMachineEchange(
              context,
              jetons: jetons,
              offres: offres,
              onEchanger: onEchanger,
              onSuite: onSuite,
              onEtatObsolete: onEtatObsolete,
              retryDelays: const [
                Duration(milliseconds: 5),
                Duration(milliseconds: 5),
              ],
            );
            onFerme?.call(r);
          },
          child: const Text('ouvrir'),
        ),
      ),
    ),
  );
  if (consultation != null) {
    app = ConsultationScope(controller: consultation, child: app);
  }
  await t.pumpWidget(app);
  await t.tap(find.byKey(const Key('ouvrir')));
  await t.pumpAndSettle();
}

Future<void> _choisirReponse(WidgetTester t) async {
  await t.tap(find.byKey(const Key('echange-reponse')));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('deux offres, solde 12 : réponse active, tirage grisé', (
    t,
  ) async {
    await _ouvrir(t, onEchanger: (c, r) async => _ok(c));
    expect(find.text('1 réponse de ton guide — 10 jetons'), findsOneWidget);
    expect(find.text('1 tirage au choix — 25 jetons'), findsOneWidget);
    expect(find.text('Encore 13 jetons'), findsOneWidget);
    expect(find.text('Encore 13 jetons'), findsOneWidget);
    final reponse = t.widget<InkWell>(
      find.descendant(
        of: find.byKey(const Key('echange-reponse')),
        matching: find.byType(InkWell),
      ),
    );
    final tirage = t.widget<InkWell>(
      find.descendant(
        of: find.byKey(const Key('echange-tirage')),
        matching: find.byType(InkWell),
      ),
    );
    expect(reponse.onTap, isNotNull);
    expect(tirage.onTap, isNull);
  });

  testWidgets('une seule offre : pas de ligne tirage', (t) async {
    await _ouvrir(
      t,
      offres: const [MachineEchangeOffre(choix: 'reponse', cout: 10)],
      onEchanger: (c, r) async => _ok(c),
    );
    expect(find.byKey(const Key('echange-reponse')), findsOneWidget);
    expect(find.byKey(const Key('echange-tirage')), findsNothing);
    expect(find.textContaining('tirage'), findsNothing);
  });

  testWidgets('confirmer appelle onEchanger avec un UUID v4', (t) async {
    final appels = <(String, String)>[];
    await _ouvrir(
      t,
      onEchanger: (c, r) async {
        appels.add((c, r));
        return _ok(c, 2);
      },
    );
    await _choisirReponse(t);
    expect(find.text('Échanger 10 jetons contre 1 réponse ?'), findsOneWidget);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(appels, hasLength(1));
    expect(appels.single.$1, 'reponse');
    expect(_uuid4.hasMatch(appels.single.$2), isTrue);
    expect(find.text("C'est ajouté à ton compte."), findsOneWidget);
  });

  testWidgets('échec réseau puis succès : même ref', (t) async {
    final refs = <String>[];
    await _ouvrir(
      t,
      onEchanger: (c, r) async {
        refs.add(r);
        if (refs.length == 1) throw const SocketException('coupé');
        return _ok(c);
      },
    );
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(refs, hasLength(2));
    expect(refs[0], refs[1]);
    expect(find.text("C'est ajouté à ton compte."), findsOneWidget);
  });

  testWidgets('réseau coupé de bout en bout : ref réutilisée au nouvel essai', (
    t,
  ) async {
    final refs = <String>[];
    var coupe = true;
    await _ouvrir(
      t,
      onEchanger: (c, r) async {
        refs.add(r);
        if (coupe) throw const SocketException('coupé');
        return _ok(c);
      },
    );
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(refs, hasLength(3)); // 1 essai + 2 reprises
    expect(find.text("Ça n'a pas pu se faire. Réessaie."), findsOneWidget);
    coupe = false;
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(refs, hasLength(4));
    expect(refs.toSet(), hasLength(1));
  });

  testWidgets('retour puis nouvelle confirmation après un échec : même ref', (
    t,
  ) async {
    final refs = <String>[];
    var coupe = true;
    await _ouvrir(
      t,
      onEchanger: (c, r) async {
        refs.add(r);
        if (coupe) throw const SocketException('coupé');
        return _ok(c);
      },
    );
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('echange-retour')));
    await t.pumpAndSettle();
    coupe = false;
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(refs, hasLength(4));
    expect(refs.toSet(), hasLength(1));
  });

  testWidgets('après un succès : nouvelle ref pour l’échange suivant', (
    t,
  ) async {
    final refs = <String>[];
    await _ouvrir(
      t,
      jetons: 30,
      onEchanger: (c, r) async {
        refs.add(r);
        return _ok(c, 20);
      },
    );
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(refs, hasLength(2));
    expect(refs[0], isNot(refs[1]));
  });

  testWidgets('après un 409 : nouvelle ref au prochain essai', (t) async {
    final refs = <String>[];
    await _ouvrir(
      t,
      onEchanger: (c, r) async {
        refs.add(r);
        throw ApiException(409, code: 'insufficient_tokens');
      },
    );
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('echange-retour')));
    await t.pumpAndSettle();
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(refs, hasLength(2));
    expect(refs[0], isNot(refs[1]));
  });

  testWidgets('libellé de la réponse : « coach » sur iPhone', (t) async {
    debugSetModeReflexion(true);
    addTearDown(() => debugSetModeReflexion(null));
    await _ouvrir(t, onEchanger: (c, r) async => _ok(c));
    expect(find.text('1 réponse de ton coach — 10 jetons'), findsOneWidget);
    expect(find.textContaining('guide'), findsNothing);
  });

  testWidgets('libellé de la réponse : « guide » ailleurs', (t) async {
    debugSetModeReflexion(false);
    addTearDown(() => debugSetModeReflexion(null));
    await _ouvrir(t, onEchanger: (c, r) async => _ok(c));
    expect(find.text('1 réponse de ton guide — 10 jetons'), findsOneWidget);
  });

  testWidgets('succès : la consultation est relue', (t) async {
    final ctrl = _FauxConsultation();
    await _ouvrir(t, consultation: ctrl, onEchanger: (c, r) async => _ok(c, 2));
    await _choisirReponse(t);
    expect(ctrl.relectures, 0);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(ctrl.relectures, 1);
  });

  testWidgets('échec : la consultation n’est pas relue', (t) async {
    final ctrl = _FauxConsultation();
    await _ouvrir(
      t,
      consultation: ctrl,
      onEchanger: (c, r) async =>
          throw ApiException(409, code: 'insufficient_tokens'),
    );
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(ctrl.relectures, 0);
  });

  testWidgets('succès réponse : bouton vers la consultation', (t) async {
    final suites = <String>[];
    await _ouvrir(
      t,
      onSuite: suites.add,
      onEchanger: (c, r) async => _ok(c, 2),
    );
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(find.text('Parler à ton guide'), findsOneWidget);
    expect(find.byKey(const Key('echange-suite-tirage')), findsNothing);
    await t.tap(find.byKey(const Key('echange-suite-reponse')));
    await t.pumpAndSettle();
    expect(suites, ['reponse']);
    expect(find.byKey(const Key('echange-feuille')), findsNothing);
  });

  testWidgets('succès réponse sur iPhone : « ton coach »', (t) async {
    debugSetModeReflexion(true);
    addTearDown(() => debugSetModeReflexion(null));
    await _ouvrir(t, onSuite: (_) {}, onEchanger: (c, r) async => _ok(c, 2));
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(find.text('Parler à ton coach'), findsOneWidget);
  });

  testWidgets('succès tirage : bouton vers les tirages', (t) async {
    final suites = <String>[];
    await _ouvrir(
      t,
      jetons: 30,
      onSuite: suites.add,
      onEchanger: (c, r) async => _ok(c, 5),
    );
    await t.tap(find.byKey(const Key('echange-tirage')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(find.text('Choisir mon tirage'), findsOneWidget);
    await t.tap(find.byKey(const Key('echange-suite-tirage')));
    await t.pumpAndSettle();
    expect(suites, ['tirage']);
  });

  testWidgets('sans destination : pas de bouton de suite', (t) async {
    await _ouvrir(t, onEchanger: (c, r) async => _ok(c, 2));
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('echange-suite-reponse')), findsNothing);
  });

  testWidgets('double appui sur confirmer : un seul appel', (t) async {
    final c = Completer<MachineEchangeResultat>();
    var appels = 0;
    await _ouvrir(
      t,
      onEchanger: (choix, r) {
        appels++;
        return c.future;
      },
    );
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pump();
    await t.tap(
      find.byKey(const Key('echange-confirmer')),
      warnIfMissed: false,
    );
    await t.pump();
    expect(appels, 1);
    c.complete(_ok('reponse'));
    await t.pumpAndSettle();
    expect(appels, 1);
  });

  testWidgets('409 : message, pas de fermeture, solde relu', (t) async {
    await _ouvrir(
      t,
      onEchanger: (c, r) async => throw ApiException(
        409,
        code: 'insufficient_tokens',
        details: const {'jetons': 4, 'cout': 10},
      ),
    );
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(find.text('Il te manque des jetons.'), findsOneWidget);
    expect(find.byKey(const Key('echange-confirmer')), findsOneWidget);
    expect(find.text('Tu as 4 jetons'), findsOneWidget);
    // 4 jetons < 10 : plus d'échange possible, le bouton est inactif.
    expect(
      t
          .widget<AuryelGoldButton>(find.byKey(const Key('echange-confirmer')))
          .enabled,
      isFalse,
    );
  });

  testWidgets('403 premium_reply_only : la ligne tirage disparaît', (t) async {
    var obsolete = 0;
    await _ouvrir(
      t,
      jetons: 30,
      onEtatObsolete: () => obsolete++,
      onEchanger: (c, r) async => throw ApiForbiddenException(const {
        'error': 'premium_reply_only',
      }, code: 'premium_reply_only'),
    );
    await t.tap(find.byKey(const Key('echange-tirage')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('echange-tirage')), findsNothing);
    expect(find.byKey(const Key('echange-reponse')), findsOneWidget);
    expect(
      find.text('Avec Premium, tes jetons se changent en réponses.'),
      findsOneWidget,
    );
    expect(obsolete, 1);
  });

  testWidgets('403 distress : message neutre, rien de stigmatisant', (t) async {
    await _ouvrir(
      t,
      onEchanger: (c, r) async =>
          throw ApiForbiddenException(const {}, code: 'distress'),
    );
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    expect(
      find.text("Ce n'est pas disponible pour le moment."),
      findsOneWidget,
    );
    expect(find.textContaining('détresse'), findsNothing);
    expect(find.textContaining('mineur'), findsNothing);
  });

  testWidgets('succès : le résultat est rendu à la fermeture', (t) async {
    MachineEchangeResultat? recu;
    await _ouvrir(
      t,
      onEchanger: (c, r) async => _ok(c, 2),
      onFerme: (r) => recu = r,
    );
    await _choisirReponse(t);
    await t.tap(find.byKey(const Key('echange-confirmer')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('echange-fermer')));
    await t.pumpAndSettle();
    expect(recu?.jetons, 2);
  });

  test('aucun mot interdit dans la feuille', () {
    final source = File('lib/widgets/machine_echange_sheet.dart')
        .readAsStringSync();
    expect(
      RegExp(
        r'machine à sous|casino|jackpot|\bmise\b|\bpari\b|777|pièce',
        caseSensitive: false,
      ).hasMatch(source),
      isFalse,
    );
  });
}

class _FauxConsultation extends ConsultationController {
  _FauxConsultation._(ConsultationApi api, AuthController auth)
    : super(api: api, auth: auth);

  factory _FauxConsultation() {
    final client = ApiClient(
      httpClient: MockClient((_) async => http.Response('{}', 404)),
      baseUrl: 'http://test.local',
    );
    final api = ConsultationApi(client);
    final auth = AuthController(
      repository: AuthRepository(
        api: AuthApi(client),
        tokenStore: InMemoryTokenStore('tok'),
      ),
      profileApi: ProfileApi(client),
      consultationApi: api,
      tirageApi: TirageApi(client),
    );
    return _FauxConsultation._(api, auth);
  }

  int relectures = 0;

  @override
  Future<void> refresh() async {
    relectures++;
  }
}
