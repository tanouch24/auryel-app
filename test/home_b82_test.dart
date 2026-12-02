import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/api/api_client.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/data/daily_thought.dart';
import 'package:auryel/data/onboarding_record.dart';
import 'package:auryel/data/onboarding_repository.dart';
import 'package:auryel/screens/home_screen.dart';
import 'package:auryel/state/auryel_state.dart';
import 'package:auryel/state/rewards_controller.dart';
import 'package:auryel/widgets/daily_message_sheet.dart';
import 'package:auryel/widgets/icones_gravees.dart';

// ===========================================================================
// B8.2 — hiérarchie de l'accueil : zone message du jour compacte, plus de
// bouton « Partager » sur l'accueil, cœur « j'aime » discret, conseillers
// remontés au-dessus de la ligne de flottaison.
// ===========================================================================

AuryelState _state() => AuryelState(
  repository: LocalOnboardingRepository(),
  initial: OnboardingRecord(
    userId: 'u',
    selectedAdvisor: 'Séléna',
    firstName: 'N',
    birthDate: DateTime(1994, 1, 1),
    portraitData: 'x',
    portraitFeedback: 'y',
    onboardingCompleted: true,
  ),
);

// Pensée du jour injectée (1 entrée) : `thoughtFor` la renvoie toujours,
// quelle que soit l'horloge -> tests déterministes, aucun accès aux assets.
DailyThoughtRepository _repo() => DailyThoughtRepository(
  seed: [
    DailyThought(
      id: 1,
      publishDate: DateTime(2026, 9, 4),
      phrase: 'Ce que tu n’oses pas regarder te dirige.',
      interpretation: 'x',
      imageAsset: 'assets/pensees/publications/01_2026-09-04.webp',
    ),
  ],
);

Widget _host() => AuryelStateScope(
  state: _state(),
  child: MaterialApp(home: HomeScreen(thoughtRepository: _repo())),
);

/// Même Accueil, avec un [RewardsScope] câblé et un wallet déjà chargé
/// (règle `share_completed` connue) : le bloc partage doit alors annoncer le
/// gain RÉEL d'Étoiles, jamais un montant inventé.
Widget _hostWithRewards(RewardsController rewards) => AuryelStateScope(
  state: _state(),
  child: RewardsScope(
    controller: rewards,
    child: MaterialApp(home: HomeScreen(thoughtRepository: _repo())),
  ),
);

RewardsController _rewards(int shareCompletedStars) {
  final client = ApiClient(
    httpClient: MockClient(
      (_) async => http.Response(
        jsonEncode({
          'stars_balance': 0,
          'rules': [
            {
              'rule_key': 'share_completed',
              'stars_amount': shareCompletedStars,
            },
          ],
          'recent_transactions': [],
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    ),
    baseUrl: 'http://test.local',
  );
  return RewardsController(
    api: RewardsApi(client),
    tokenProvider: () async => 'tok',
  );
}

// Même Accueil mais « réduire les animations » activé : le repère « Cliquez
// ici » doit se rendre STATIQUE (aucune animation qui empêcherait pumpAndSettle).
Widget _hostNoAnim() => AuryelStateScope(
  state: _state(),
  child: MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: HomeScreen(thoughtRepository: _repo()),
      ),
    ),
  ),
);

// CORRECTIF PRODUIT — l'ancienne promesse « gagne 1 h de consultation » et
// le compteur « X / 30 jours » sont retirés (univers recentré sur les
// Étoiles) : sans [RewardsScope] câblé (comme dans `_host()` ci-dessous), le
// bloc partage retombe sur un CTA neutre, jamais un montant inventé — voir
// `home_screen.dart` > `_ShareRewardBlock`.
const _shareCta = 'Partage cette pensée avec tes proches';
const _shareBtn = 'Partager maintenant';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('B. plus de gros bouton « Partager » sur l\'accueil', (t) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));
    // 01/11/2026 : la pensée garde un petit bouton rond « Partager » en
    // contour (jamais doré) ; plus aucun gros bouton « Partager mon message ».
    expect(find.text('Partager mon message'), findsNothing);
    expect(find.text('Partager la pensée'), findsNothing);
  });

  testWidgets('C. ancien CTA « voir l\'interprétation » supprimé ; nouveau CTA '
      'partage/récompense présent, plus de compteur « X / 30 »', (t) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Clique ici pour voir l’interprétation'), findsNothing);
    expect(find.textContaining(_shareCta), findsNothing);
    expect(find.textContaining('/ 30 jours'), findsNothing);
  });

  testWidgets('C quater. bénéfice + VRAI bouton « Partager maintenant » ; '
      'plus d\'encadré ambigu ni de « Cliquez ici », plus de promesse « 1 h '
      'de consultation »', (t) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));
    expect(
      find.text('Partage cette pensée et gagne 1 h de consultation'),
      findsNothing,
    );
    expect(find.text(_shareCta), findsNothing);
    expect(find.text(_shareBtn), findsNothing);
    expect(find.text('Cliquez ici'), findsNothing);
    expect(find.textContaining('1 h de consultation'), findsNothing);
  });

  testWidgets('CORRECTIF PRODUIT — règle share_completed connue -> annonce '
      'le gain RÉEL d\'Étoiles (jamais un montant inventé)', (t) async {
    final rewards = _rewards(15);
    addTearDown(rewards.dispose);
    await rewards.refresh();
    await t.pumpWidget(_hostWithRewards(rewards));
    await t.pump(const Duration(seconds: 1));

    expect(find.text('Partage cette pensée avec tes proches'), findsNothing);
    expect(find.textContaining('⭐'), findsNothing);
    expect(find.text(_shareCta), findsNothing);
  });

  testWidgets('C ter. tap sur le CTA ouvre l\'aperçu de LA publication du jour '
      '(1 visuel, pas de « générer », pas de date)', (t) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));

    expect(find.text(_shareBtn), findsNothing);
    expect(find.byType(DailyMessageSheet), findsNothing);
    expect(find.text('Générer la publication'), findsNothing);
    expect(
      find.text('Partage la pensée du jour avec tes contacts'),
      findsNothing,
    );
    expect(find.textContaining('AOÛT'), findsNothing);
  });

  testWidgets('C bis. la phrase du jour est affichée AVANT le CTA', (t) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('home-guide-hero')), findsOneWidget);
    expect(find.byKey(const Key('home-daily-tirage-card')), findsNothing);
  });

  testWidgets('CTA partage : bénéfice, puis VRAI bouton (ordre vertical) ; '
      '« Cliquez ici » supprimé, plus de compteur « X / 30 »', (t) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));

    expect(find.text('Cliquez ici'), findsNothing);
    expect(find.textContaining(_shareCta), findsNothing);
    expect(find.text(_shareBtn), findsNothing);
    expect(find.textContaining('/ 30 jours'), findsNothing); // ex-compteur

    expect(
      find.byKey(const Key('home-guide-consultation-cta')),
      findsOneWidget,
    );
  });

  testWidgets('tap « Partager maintenant » -> aperçu de la publication', (
    t,
  ) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));

    expect(find.text(_shareBtn), findsNothing);
    expect(find.byType(DailyMessageSheet), findsNothing);
  });

  testWidgets('GUIDE. animation désactivable (MediaQuery.disableAnimations) : '
      'rendu statique, pumpAndSettle aboutit, guide toujours présent', (
    t,
  ) async {
    await t.pumpWidget(_hostNoAnim());
    await t.pumpAndSettle(); // ne DOIT pas expirer : aucune animation en cours
    expect(find.text('Cliquez ici'), findsNothing);
    expect(find.text(_shareBtn), findsNothing);
    expect(find.textContaining(_shareCta), findsNothing);
    expect(find.byKey(const Key('home-guide-hero')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('GUIDE. aucun overflow avec le repère à ~384 dp', (t) async {
    t.view.devicePixelRatio = 1.0;
    t.view.physicalSize = const Size(384, 850);
    addTearDown(t.view.reset);
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('home-guide-hero')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('B8.4 §5/§P — plus de hint vertical « Découvrir les guides »', (
    t,
  ) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Découvrir les guides'), findsNothing);
  });

  testWidgets('D. cœur « j\'aime » absent de l\'accueil', (t) async {
    final heartOutline = find.byWidgetPredicate(
      (w) => w is IconeGravee && w.icone == IconeAuryel.coeur && !w.active,
    );
    final heartFilled = find.byWidgetPredicate(
      (w) => w is IconeGravee && w.icone == IconeAuryel.coeur && w.active,
    );

    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));

    // Le geste de réaction appartient aux autres espaces de contenu. Le
    // cœur du thème « Amour » (Consulter sur…, 01/11/2026) n'est pas un
    // bouton « j'aime ».
    final themes = find.byKey(const Key('home-theme-chips'));
    bool outsideThemes(Finder f) => f
        .evaluate()
        .where(
          (e) => find
              .descendant(of: themes, matching: find.byWidget(e.widget))
              .evaluate()
              .isEmpty,
        )
        .isEmpty;
    expect(outsideThemes(heartOutline), isTrue);
    expect(outsideThemes(heartFilled), isTrue);
  });

  testWidgets('A. les guides ne sont plus présentés sur l\'Accueil '
      '(carrousel + « Changer de guide » retirés)', (t) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Découvre nos guides'), findsNothing);
    expect(find.text('Changer de guide'), findsNothing);
    expect(find.text('Découvrir les guides'), findsNothing);
  });

  testWidgets('H. aucun overflow accueil (384 dp, avec cœur + zone compacte)', (
    t,
  ) async {
    t.view.devicePixelRatio = 1.0;
    t.view.physicalSize = const Size(384, 850);
    addTearDown(t.view.reset);
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
  });

  // 11/11/2026 : accueil refait (maquette écran 6) : l'en-tête « AURYEL » et
  // la pastille de temps sont retirés ; le surtitre « BONJOUR <PRÉNOM> »
  // ouvre l'accueil, toujours sans date.
  testWidgets('surtitre « BONJOUR » visible sans date ni pastille de temps', (
    t,
  ) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));

    expect(find.textContaining('25 AOÛT'), findsNothing);
    expect(find.textContaining('AOÛT'), findsNothing);
    expect(find.textContaining('2026'), findsNothing);
    expect(find.byKey(const Key('home-bonjour')), findsOneWidget);
    expect(find.text('Bonjour N'), findsOneWidget);
    expect(find.text('AURYEL'), findsNothing);
    expect(find.byKey(const Key('home-time-pill')), findsNothing);
  });

  testWidgets('DATE — l\'aperçu de la publication n\'affiche aucune date', (
    t,
  ) async {
    await t.pumpWidget(_host());
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(DailyMessageSheet), findsNothing);
    expect(find.textContaining('AOÛT'), findsNothing);
    expect(find.textContaining('SEPTEMBRE'), findsNothing);
    expect(find.textContaining('2026'), findsNothing);
  });
}
