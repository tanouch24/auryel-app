import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/data/install_referrer.dart';
import 'package:auryel/data/tirage_web.dart';
import 'package:auryel/screens/avis_de_recherche_screen.dart';
import 'package:auryel/screens/chiffre_mystere_screen.dart';
import 'package:auryel/screens/compat_signes_screen.dart';
import 'package:auryel/screens/onboarding/tirage_web_arrivee_screen.dart';
import 'package:auryel/screens/tirage_screen.dart';
import 'package:auryel/screens/yes_no_screen.dart';

// Arrivée depuis la page web des tirages (18/11/2026, Nathanyel).
const _code = 'wabcdefghijkmnopqrstu';

http.Response _json(Object b, [int s = 200]) => http.Response(
  jsonEncode(b),
  s,
  headers: {'content-type': 'application/json'},
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TirageWebArrivee.reinitialiser();
  });

  test('code « web » lu dans le referrer Google Play', () {
    expect(webCodeFromReferrer('web=$_code'), _code);
    expect(webCodeFromReferrer('web%3D$_code'), _code);
    expect(webCodeFromReferrer('utm_source=x&web=$_code'), _code);
    expect(webCodeFromReferrer('web=pasbon'), isNull);
    expect(webCodeFromReferrer('wa=abc'), isNull);
    expect(webCodeFromReferrer(null), isNull);
  });

  test(
    'referrer lu une fois : le code web est gardé jusqu’au rattachement',
    () async {
      await InstallReferrerWa.readOnce(
        reader: () async => 'web=$_code',
        isAndroid: true,
      );
      expect(TirageWebArrivee.code, _code);
      TirageWebArrivee.code = null;
      await TirageWebArrivee.charger();
      expect(TirageWebArrivee.code, _code);
      await TirageWebArrivee.oublier();
      TirageWebArrivee.code = null;
      await TirageWebArrivee.charger();
      expect(TirageWebArrivee.code, isNull);
    },
  );

  test(
    'attendre : rendu tout de suite après la lecture, sinon délai max',
    () async {
      final debut = DateTime.now();
      await TirageWebArrivee.attendre(max: const Duration(milliseconds: 50));
      expect(TirageWebArrivee.lu, isTrue);
      expect(DateTime.now().difference(debut).inMilliseconds, lessThan(1000));
    },
  );

  test('chaque expérience ouvre le bon écran de résultat', () {
    expect(
      ecranResultatWeb({'experience': 'chiffre', 'nombre': 17}),
      isA<ChiffreMystereScreen>(),
    );
    expect(
      ecranResultatWeb({'experience': 'oui_non', 'carte': 'le_soleil'}),
      isA<YesNoScreen>(),
    );
    expect(
      ecranResultatWeb({
        'experience': 'compat',
        'compat': {'titre': 'Lion et Scorpion'},
      }),
      isA<CompatSignesScreen>(),
    );
    expect(
      ecranResultatWeb({
        'experience': 'tarot',
        'cles': ['le_fou', 'l_etoile', 'le_monde'],
        'cartes': [],
        'interpretation': 'Lecture',
      }),
      isA<TirageScreen>(),
    );
    expect(
      ecranResultatWeb({
        'experience': 'avis',
        'portrait_id': 'p1',
        'portrait': {'sexe': 'femme', 'age': '25_34', 'detail': 'peu_importe'},
      }),
      isA<AvisDeRechercheScreen>(),
    );
    expect(ecranResultatWeb({'experience': 'inconnue'}), isNull);
  });

  testWidgets('arrivée : prénom, e-mail pré-rempli, accord, un seul bouton', (
    t,
  ) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final api = TirageWebApi(
      client: ApiClient(
        baseUrl: 'http://test.local',
        httpClient: MockClient((req) async {
          if (req.url.path == '/api/public/tirages-web/$_code/profil') {
            return _json({
              'experience': 'tarot',
              'prenom': 'Camille',
              'email': 'camille@exemple.test',
              'naissance': '1992-08-12',
            });
          }
          return _json({}, 404);
        }),
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        home: TirageWebArriveeScreen(code: _code, api: api),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Ton tirage t’attend, Camille'), findsOneWidget);
    expect(find.text('camille@exemple.test'), findsOneWidget);
    expect(find.byKey(const Key('tirage-web-accord')), findsOneWidget);
    expect(find.byKey(const Key('tirage-web-creer')), findsOneWidget);
    // Mot de passe trop court : message, rien n'est envoyé.
    await t.enterText(find.byKey(const Key('tirage-web-mdp')), 'court');
    await t.tap(find.byKey(const Key('tirage-web-creer')));
    await t.pump();
    expect(find.byKey(const Key('tirage-web-erreur')), findsOneWidget);
  });
}
