import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/portrait_api.dart';
import 'package:auryel/data/accueil_jeux.dart';
import 'package:auryel/data/mentalisme_amour.dart';
import 'package:auryel/data/portrait_amour.dart';
import 'package:auryel/data/portrait_store.dart';
import 'package:auryel/screens/onboarding/jeux/parcours_amour_screen.dart';
import 'package:auryel/widgets/avis_de_recherche.dart';

/// Portrait + affiche « Avis de recherche » (17/11/2026, chantier 2).

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class _FauxPortrait extends PortraitApi {
  _FauxPortrait(this.reponses)
    : super(client: ApiClient(baseUrl: 'http://test.invalid'));

  /// Réponses successives : la 1re pour `demander`, les suivantes pour `etat`.
  final List<PortraitEtat> reponses;
  final List<Map<String, Object>> demandes = [];
  final List<String> signalements = [];
  final List<String> suppressions = [];
  int _i = 0;

  PortraitEtat _suivante() =>
      reponses[_i < reponses.length ? _i++ : reponses.length - 1];

  @override
  Future<PortraitEtat> demander({
    required String installationId,
    required DemandePortrait demande,
  }) async {
    demandes.add({'installation_id': installationId, ...demande.toJson()});
    return _suivante();
  }

  @override
  Future<PortraitEtat> etat({
    required String id,
    required String installationId,
  }) async => _suivante();

  @override
  Future<bool> signaler({
    required String id,
    required String installationId,
    required String raison,
  }) async {
    signalements.add('$id/$raison');
    return true;
  }

  @override
  Future<bool> supprimer({
    required String id,
    required String installationId,
  }) async {
    suppressions.add(id);
    return true;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AccueilJeuxStore.oublierPourTest();
  });

  Future<void> taille(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  test('listes fermées : clés courtes, pas de tranche sous 25 ans', () {
    expect(kPortraitAges.map((a) => a.id), [
      '25_34',
      '35_44',
      '45_54',
      '55_plus',
    ]);
    for (final sexe in ['homme', 'femme', 'surprise']) {
      final d = detailsPour(sexe);
      expect(d.last.id, 'peu_importe');
      for (final o in d) {
        expect(RegExp(r'^[a-z_]{3,20}$').hasMatch(o.id), isTrue, reason: o.id);
      }
    }
    final b = brancheAmour('regard')!;
    final demande = DemandePortrait(
      sexe: 'femme',
      age: '35_44',
      detail: 'cheveux_roux',
      choix: ChoixAmour(b, [for (final q in b.questions) q.reponses.first]),
    );
    expect(demande.toJson(), {
      'sexe': 'femme',
      'age': '35_44',
      'detail': 'cheveux_roux',
      'amour': {
        'attirance': 'regard',
        'q2': 'regard_doux',
        'q3': 'compris',
        'q4': 'yeux',
      },
    });
    expect(demande.resume, 'Une femme · 35 à 44 ans · cheveux roux');
    final fiche = FicheAvis.depuis(demande, le: DateTime(2026, 11, 17));
    expect(fiche.recherche, 'RECHERCHÉE');
    expect(fiche.dossier, startsWith('1711-'));
    expect(fiche.lignes.map((l) => l.$1), [
      'ATTIRANCE',
      'RESSENTI',
      'RENCONTRE',
      'ÂGE ESTIMÉ',
      'SIGNE PARTICULIER',
    ]);
    expect(fiche.lignes.last.$2, 'Cheveux roux');
    expect(FicheAvis.depuisJson(fiche.toJson())!.dossier, fiche.dossier);
    expect(fiche.inconnu, "L'Inconnue");
    expect(fiche.ageCourt, '35-44');
    expect(fiche.pastilles, [
      'Regard doux et profond',
      'Compréhension sans un mot',
      'Des yeux qui ne se quittent plus',
      'Cheveux roux',
    ]);
    expect(FicheAvis.depuisJson(fiche.toJson())!.pastilles, fiche.pastilles);
    expect(
      FicheAvis.depuis(
        const DemandePortrait(
          sexe: 'surprise',
          age: '55_plus',
          detail: 'peu_importe',
        ),
      ).recherche,
      'RECHERCHÉ(E)',
    );
  });

  test('état serveur : « prêt » sans image devient un échec', () {
    expect(
      PortraitEtat.depuisJson({'statut': 'pret', 'id': 'a'}).statut,
      PortraitStatut.echec,
    );
    final ok = PortraitEtat.depuisJson({
      'statut': 'pret',
      'id': 'a',
      'image_b64': base64Encode(_png),
    });
    expect(ok.statut, PortraitStatut.pret);
    expect(ok.image, _png);
    expect(
      PortraitEtat.depuisJson({'statut': '???'}).statut,
      PortraitStatut.indisponible,
    );
  });

  testWidgets('affiche : titres, signalement et mention en petit', (
    tester,
  ) async {
    await taille(tester);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AvisDeRecherchePoster(
            fiche: FicheAvis(
              lignes: [
                ('ATTIRANCE', 'Sourire lumineux'),
                ('ÂGE ESTIMÉ', '35 à 44 ans'),
              ],
              recherche: 'RECHERCHÉE',
              dossier: '1711-482',
              inconnu: "L'Inconnue",
              ageCourt: '35-44',
              pastilles: ['Sourire lumineux', 'Cheveux roux'],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('AVIS DE RECHERCHE'), findsOneWidget);
    expect(find.text('Je cherche mon amour idéal'), findsOneWidget);
    expect(find.text('N° 1711-482'), findsOneWidget);
    expect(find.text("L'Inconnue"), findsOneWidget);
    expect(find.text('35-44'), findsOneWidget);
    expect(find.text('Sourire lumineux'), findsOneWidget);
    expect(find.text('Cheveux roux'), findsOneWidget);
    expect(find.text('« $kAccrocheAffiche »'), findsOneWidget);
    expect(find.text('Crée ton avis de recherche sur Auryel'), findsOneWidget);
    expect(find.text('Portrait imaginé à titre indicatif'), findsOneWidget);
    // Sans portrait : une silhouette, jamais un écran vide.
    expect(find.byKey(const Key('affiche-repli')), findsOneWidget);
    // Décision du 17/11 : ni « fictif » ni « IA » sur l'affiche.
    expect(find.textContaining('fictif'), findsNothing);
    expect(find.textContaining(RegExp(r'\bIA\b')), findsNothing);
    expect(lienAffiche(), contains('utm_medium%3Daffiche'));
  });

  Future<void> jusquAuPortrait(WidgetTester tester, PortraitApi api) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ParcoursAmourScreen(
          portraitApi: api,
          installationId: () async => 'inst-1',
          intervalle: const Duration(milliseconds: 10),
          attenteMax: const Duration(milliseconds: 200),
          suite: (_) => const Text('SUITE'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('amour-sourire')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('amour-sourire_lumineux')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('amour-complicite')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('amour-rire')));
    await tester.pumpAndSettle();
    // 17/11/2026 : plus de révélation, directement les 3 questions du portrait.
    expect(find.text('Tu imagines plutôt…'), findsOneWidget);
    await tester.tap(find.byKey(const Key('portrait-sexe-femme')));
    await tester.pumpAndSettle();
    expect(find.text('Quel âge imagines-tu ?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('portrait-age-35_44')));
    await tester.pumpAndSettle();
    expect(find.text('Un détail que tu aimerais retrouver ?'), findsOneWidget);
    expect(find.text('Cheveux roux'), findsOneWidget);
    expect(find.text('Une barbe de quelques jours'), findsNothing);
  }

  /// Le détail choisi lance le portrait (plus d'écran de confirmation).
  Future<void> choisirDetail(WidgetTester tester) =>
      tester.tap(find.byKey(const Key('portrait-detail-cheveux_roux')));

  Future<void> attendre(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
  }

  testWidgets(
    'portrait prêt : il apparaît sur l’affiche, gardé sur le téléphone',
    (tester) async {
      await taille(tester);
      final api = _FauxPortrait([
        const PortraitEtat(PortraitStatut.enCours, id: 'p1'),
        const PortraitEtat(PortraitStatut.enCours, id: 'p1'),
        PortraitEtat(PortraitStatut.pret, id: 'p1', image: _png),
      ]);
      await jusquAuPortrait(tester, api);
      // Rien n'est demandé avant le choix du détail.
      expect(api.demandes, isEmpty);
      await choisirDetail(tester);
      await tester.pump();
      expect(find.text('Je rassemble chaque détail…'), findsOneWidget);
      await attendre(tester);

      expect(api.demandes.single, {
        'installation_id': 'inst-1',
        'sexe': 'femme',
        'age': '35_44',
        'detail': 'cheveux_roux',
        'amour': {
          'attirance': 'sourire',
          'q2': 'sourire_lumineux',
          'q3': 'complicite',
          'q4': 'rire',
        },
      });
      expect(find.byKey(const Key('affiche-photo')), findsOneWidget);
      for (final t in [
        "L'Inconnue",
        '35-44',
        'Sourire lumineux',
        'Complicité naturelle',
        'Fou rire dès la première rencontre',
        'Cheveux roux',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.byKey(const Key('affiche-enregistrer')), findsOneWidget);
      expect(find.byKey(const Key('affiche-partager')), findsOneWidget);
      expect(find.byKey(const Key('portrait-signaler')), findsOneWidget);

      final garde = (await PortraitStore.lire())!;
      expect(garde.id, 'p1');
      expect(garde.image, _png);
      expect(garde.enAttente, isFalse);

      // Le partage n'est jamais exigé : « Continuer » mène au choix du jeu.
      await tester.tap(find.byKey(const Key('affiche-continuer')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('amour-choix-chiffre')), findsOneWidget);
      // Jusqu'au guide : le portrait décrit part avec les réponses du jeu.
      await tester.tap(find.byKey(const Key('jeux-passer')));
      await tester.pumpAndSettle();
      expect(find.text('SUITE'), findsOneWidget);
      final a = AccueilJeuxStore.aEnvoyer()!;
      expect(a['portrait'], {
        'sexe': 'femme',
        'age': '35_44',
        'detail': 'cheveux_roux',
      });
      expect(a['parcours'], 'amour');
    },
  );

  testWidgets(
    'serveur indisponible : affiche avec silhouette, le parcours continue',
    (tester) async {
      await taille(tester);
      final api = _FauxPortrait([
        const PortraitEtat(PortraitStatut.indisponible),
      ]);
      await jusquAuPortrait(tester, api);
      await choisirDetail(tester);
      await attendre(tester);
      expect(find.byKey(const Key('affiche-repli')), findsOneWidget);
      expect(find.byKey(const Key('affiche-photo')), findsNothing);
      expect(find.byKey(const Key('portrait-signaler')), findsNothing);
      expect(find.byKey(const Key('portrait-en-retard')), findsNothing);
      expect(find.byKey(const Key('affiche-continuer')), findsOneWidget);
    },
  );

  testWidgets(
    'trop long : on continue sans attendre, gardé pour la discussion',
    (tester) async {
      await taille(tester);
      final api = _FauxPortrait([
        const PortraitEtat(PortraitStatut.enCours, id: 'p2'),
      ]);
      await jusquAuPortrait(tester, api);
      await choisirDetail(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 260)),
      );
      await attendre(tester);
      expect(find.byKey(const Key('affiche-repli')), findsOneWidget);
      expect(find.byKey(const Key('portrait-en-retard')), findsOneWidget);
      final garde = (await PortraitStore.lire())!;
      expect(garde.id, 'p2');
      expect(garde.enAttente, isTrue);
    },
  );

  testWidgets('signaler retire le portrait et prévient le serveur', (
    tester,
  ) async {
    await taille(tester);
    final api = _FauxPortrait([
      PortraitEtat(PortraitStatut.pret, id: 'p3', image: _png),
    ]);
    await jusquAuPortrait(tester, api);
    await choisirDetail(tester);
    await attendre(tester);
    await tester.tap(find.byKey(const Key('portrait-signaler')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signaler-personne_reelle')));
    await tester.pumpAndSettle();
    expect(api.signalements, ['p3/personne_reelle']);
    expect(find.byKey(const Key('affiche-photo')), findsNothing);
    expect(find.byKey(const Key('affiche-repli')), findsOneWidget);
    expect((await PortraitStore.lire())!.image, isNull);
  });

  testWidgets('supprimer efface ici et sur le serveur', (tester) async {
    await taille(tester);
    final api = _FauxPortrait([
      PortraitEtat(PortraitStatut.pret, id: 'p4', image: _png),
    ]);
    await jusquAuPortrait(tester, api);
    await choisirDetail(tester);
    await attendre(tester);
    await tester.tap(find.byKey(const Key('portrait-supprimer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('portrait-supprimer-oui')));
    await tester.pumpAndSettle();
    expect(api.suppressions, ['p4']);
    expect(find.byKey(const Key('affiche-photo')), findsNothing);
    expect((await PortraitStore.lire())!.image, isNull);
  });

  testWidgets('« Passer » sur le portrait : aucun portrait demandé', (
    tester,
  ) async {
    await taille(tester);
    final api = _FauxPortrait([
      const PortraitEtat(PortraitStatut.indisponible),
    ]);
    await jusquAuPortrait(tester, api);
    await tester.tap(find.byKey(const Key('jeux-passer')));
    await tester.pumpAndSettle();
    expect(api.demandes, isEmpty);
    expect(find.byKey(const Key('amour-choix-carte')), findsOneWidget);
  });

  group('repartage dans la discussion', () {
    final fiche = FicheAvis.depuis(
      const DemandePortrait(
        sexe: 'femme',
        age: '35_44',
        detail: 'cheveux_roux',
      ),
    );

    test('une seule fois, jamais en détresse', () async {
      expect(await RepartageAvis.aProposer(detresse: false), isNull);
      await PortraitStore.garder(
        PortraitGarde(id: 'p', image: _png, fiche: fiche),
      );
      expect(await RepartageAvis.aProposer(detresse: true), isNull);
      expect(await RepartageAvis.aProposer(detresse: false), isNotNull);
      await RepartageAvis.marquerProposee();
      expect(await RepartageAvis.aProposer(detresse: false), isNull);
    });

    test('portrait arrivé après le jeu : repris et gardé', () async {
      final api = _FauxPortrait([
        PortraitEtat(PortraitStatut.pret, id: 'p', image: _png),
      ]);
      final garde = await RepartageAvis.completer(
        PortraitGarde(id: 'p', fiche: fiche, enAttente: true),
        api: api,
        installationId: 'inst',
      );
      expect(garde.image, _png);
      expect(garde.enAttente, isFalse);
      expect((await PortraitStore.lire())!.image, _png);
    });

    testWidgets('la feuille montre l’affiche et « Partager »', (tester) async {
      await taille(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => ouvrirAvisAPartager(
                ctx,
                PortraitGarde(id: 'p', image: _png, fiche: fiche),
              ),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('affiche-photo')), findsOneWidget);
      expect(find.text('Partager mon avis de recherche'), findsOneWidget);
      await tester.tap(find.byKey(const Key('avis-plus-tard')));
      await tester.pumpAndSettle();
      expect(find.text('Partager mon avis de recherche'), findsNothing);
    });
  });
}
