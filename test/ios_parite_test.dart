// iPhone au niveau d'Android (18/11/2026) : ce qui change pour Apple.
//
// - magasin : « l'App Store » et le lien App Store sur iPhone, Google Play
//   inchangé sur Android ;
// - accord IA (règle Apple 5.1.2(i)) : écran sur iPhone seulement, qui nomme
//   les prestataires, fal.ai compris ;
// - code de la page web des tirages : collé à la main sur iPhone ;
// - prix du premier mois lu chez Apple.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_storekit/store_kit_wrappers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/analytics/meta_events.dart';
import 'package:auryel/config/app_mode.dart';
import 'package:auryel/config/legal_texts.dart';
import 'package:auryel/data/ai_consent_store.dart';
import 'package:auryel/data/ios_intro_price.dart';
import 'package:auryel/data/subscription_manager.dart';
import 'package:auryel/data/tirage_web.dart';
import 'package:auryel/screens/ai_consent_screen.dart';
import 'package:auryel/screens/onboarding/jeux/jeux_onboarding_screen.dart';
import 'package:auryel/screens/splash_screen.dart';
import 'package:auryel/widgets/avis_de_recherche.dart';
import 'package:auryel/widgets/explorer_share.dart';
import 'package:auryel/widgets/advisors_carousel.dart';
import 'package:auryel/data/cartes_reflexion.dart';
import 'package:auryel/data/explorer_experience.dart';
import 'package:auryel/data/guide_profiles.dart';
import 'package:auryel/data/discovery_quiz.dart';
import 'package:auryel/data/tarot_deck.dart';
import 'package:auryel/screens/onboarding/entree_screens.dart';

const _play = 'https://play.google.com/store/apps/details?id=com.auryel.auryel';

/// Ancienne app iPhone (mode « réflexion », 1.1.17 à 1.1.19) : `true` la
/// simule, `false` revient à Android. Arrêtée le 21/11/2026.
void _ancienIphone(bool iphone) {
  debugSetIosApp(iphone);
  debugSetModeReflexion(iphone ? true : null);
}

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    debugSetIosApp(null);
    debugSetModeReflexion(null);
  });

  group('magasin', () {
    test('Android : Google Play, liens suivis inchangés', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(storeName, 'Google Play');
      expect(storeCancelPlace, 'Google Play');
      expect(storeSubscriptionsPath, 'Google Play → Abonnements');
      expect(
        explorerShareStoreLink('tarot'),
        '$_play&referrer=${Uri.encodeComponent('utm_source=share&utm_medium=explorer&utm_campaign=tarot')}',
      );
      expect(lienAffiche(), startsWith('$_play&referrer='));
      expect(storeLink(), _play);
      expect(manageSubscriptionFallbackMessage, contains('Google Play'));
    });

    test('iPhone : App Store partout, jamais Google Play', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(storeName, 'l’App Store');
      expect(storeCancelPlace, 'les Réglages');
      expect(storeSubscriptionsPath, 'Réglages → Abonnements');
      expect(kAppStoreUrl, 'https://apps.apple.com/app/id6822256060');
      expect(explorerShareStoreLink('tarot'), kAppStoreUrl);
      expect(lienAffiche(), kAppStoreUrl);
      expect(storeLink(playReferrer: 'utm_source=x'), kAppStoreUrl);
      expect(manageSubscriptionFallbackMessage, isNot(contains('Google')));
    });
  });

  group('code de la page web (iPhone)', () {
    const code = 'wabcdefghij0123456789';

    test('code seul, lien ou phrase : le code est retrouvé', () {
      expect(codeWebDepuisTexte(code), code);
      expect(codeWebDepuisTexte('  WABCDEFGHIJ0123456789 \n'), code);
      expect(codeWebDepuisTexte('Mon code : $code merci'), code);
      expect(codeWebDepuisTexte('https://auryel.app/t?web=$code'), code);
    });

    test('rien de valable : null', () {
      expect(codeWebDepuisTexte(null), isNull);
      expect(codeWebDepuisTexte(''), isNull);
      expect(codeWebDepuisTexte('wabc'), isNull);
      expect(codeWebDepuisTexte('x${code}x'), isNull);
      expect(codeWebDepuisTexte('${code}9'), isNull);
    });

    test('le lien « J’ai un code » n’est proposé que sur iPhone', () {
      debugSetIosApp(false);
      expect(codeTirageWebManuel, isFalse);
      debugSetIosApp(true);
      expect(codeTirageWebManuel, isTrue);
    });

    testWidgets('iPhone : « J’ai un code » ouvre la saisie', (t) async {
      SharedPreferences.setMockInitialValues({});
      debugSetIosApp(true);
      await t.pumpWidget(const MaterialApp(home: JeuxOuEntreeScreen()));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('code-tirage-web-lien')), findsOneWidget);
      await t.tap(find.byKey(const Key('code-tirage-web-lien')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('code-tirage-web-champ')), findsOneWidget);
      await t.enterText(
        find.byKey(const Key('code-tirage-web-champ')),
        'mauvais',
      );
      await t.tap(find.byKey(const Key('code-tirage-web-valider')));
      await t.pump();
      expect(find.textContaining('Ce code ne fonctionne pas'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });

    testWidgets('Android : pas de lien « J’ai un code »', (t) async {
      SharedPreferences.setMockInitialValues({});
      debugSetIosApp(false);
      await t.pumpWidget(const MaterialApp(home: JeuxOuEntreeScreen()));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('code-tirage-web-lien')), findsNothing);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });
  });

  group('accord IA (Apple 5.1.2(i))', () {
    Widget app() => const MaterialApp(
      home: AiConsentGate(child: Scaffold(body: Text('APP'))),
    );

    testWidgets('iPhone sans accord : écran d’accord qui nomme les '
        'prestataires, puis l’appli', (t) async {
      SharedPreferences.setMockInitialValues({});
      debugSetIosApp(true);
      await t.pumpWidget(app());
      await t.pumpAndSettle();
      expect(find.byKey(const Key('ai-consent-screen')), findsOneWidget);
      expect(find.text('APP'), findsNothing);
      for (final nom in ['OpenAI', 'Groq', 'OpenRouter', 'fal.ai']) {
        expect(find.textContaining(nom), findsWidgets, reason: nom);
      }
      await t.tap(find.byKey(const Key('ai-consent-accept')));
      await t.pumpAndSettle();
      expect(find.text('APP'), findsOneWidget);
      expect(await AiConsentStore.hasConsented(), isTrue);
    });

    testWidgets('iPhone, ancien accord (sans fal.ai) : redemandé', (t) async {
      SharedPreferences.setMockInitialValues({
        'ai_consent.accepted_version': 1,
      });
      debugSetIosApp(true);
      await t.pumpWidget(app());
      await t.pumpAndSettle();
      expect(find.byKey(const Key('ai-consent-screen')), findsOneWidget);
    });

    testWidgets('iPhone, accord à jour : l’appli directement', (t) async {
      SharedPreferences.setMockInitialValues({
        'ai_consent.accepted_version': AiConsentStore.currentVersion,
      });
      debugSetIosApp(true);
      await t.pumpWidget(app());
      await t.pumpAndSettle();
      expect(find.text('APP'), findsOneWidget);
    });

    test('iPhone : le parcours commence par l’accord', () {
      debugSetIosApp(true);
      expect(
        onboardingResumeScreen('first_name', whatsappArrival: false),
        isA<AiConsentGate>(),
      );
      debugSetIosApp(false);
      expect(
        onboardingResumeScreen('first_name', whatsappArrival: false),
        isA<JeuxOuEntreeScreen>(),
      );
    });

    test('la politique de confidentialité cite fal.ai', () {
      expect(kPrivacyPolicyInAppText, contains('fal.ai'));
    });
  });

  group('« coach » sur iPhone, « guide » sur Android', () {
    test('iPhone : guide devient coach, majuscules et pluriel compris', () {
      _ancienIphone(true);
      expect(coachText('En parler à mon guide'), 'En parler à mon coach');
      expect(coachText('Ton guide t’écoute'), 'Ton coach t’écoute');
      expect(coachText('TOUS LES GUIDES'), 'TOUS LES COACHS');
      expect(coachText('Découvre nos guides'), 'Découvre nos coachs');
      expect(coachText('Guide'), 'Coach');
      expect(coachText('Une séance guidée'), 'Une séance guidée');
      expect(coachText(kPrivacyPolicyInAppText), isNot(contains(' guide ')));
    });

    test('Android : texte inchangé', () {
      _ancienIphone(false);
      expect(coachText('En parler à mon guide'), 'En parler à mon guide');
      expect(coachText('TON GUIDE'), 'TON GUIDE');
    });
  });

  group('iPhone sans voyance (règle Apple 4.3(b), 19/11/2026)', () {
    test('divertissements laissés à Android', () {
      _ancienIphone(true);
      for (final id in [
        'palm',
        'coffee',
        'crystal_ball',
        'soulmate',
        'oui_non',
        'compat_signes',
        'horoscope',
      ]) {
        expect(tirageVisible(id), isFalse, reason: id);
      }
      for (final id in ['tarot', 'dreams', 'compatibility']) {
        expect(tirageVisible(id), isTrue, reason: id);
      }
      _ancienIphone(false);
      expect(tirageVisible('palm'), isTrue);
      expect(tirageVisible('horoscope'), isTrue);
    });

    test('textes légaux iPhone : plus de voyance ni de main ou de tasse', () {
      _ancienIphone(true);
      for (final t in [
        kPrivacyPolicyInAppText,
        kTermsInAppText,
        kPremiumTermsInAppText,
      ]) {
        final ios = texteLegal(t).toLowerCase();
        for (final mot in [
          'expérience de voyance',
          'contenus de voyance',
          'marc de café',
          'lecture de la main',
          'boule de cristal',
          'oui / non',
        ]) {
          expect(ios, isNot(contains(mot)), reason: mot);
        }
      }
      _ancienIphone(false);
      expect(texteLegal(kTermsInAppText), contains('voyance'));
    });

    test('coachs et parcours : sans « perçoit », « TAROT », « avenir »', () {
      _ancienIphone(true);
      for (final a in kAdvisors) {
        expect(a.tagline, isNot(contains('perçoi')), reason: a.name);
        expect(a.bio, isNot(contains('perçoi')), reason: a.name);
        expect(a.specialty, isNot('TAROT'), reason: a.name);
      }
      expect(kEntreeThemes.map((t) => t.label), isNot(contains('Mon avenir')));
      _ancienIphone(false);
      expect(
        kAdvisors.firstWhere((a) => a.guideKey == 'myriam').specialty,
        'TAROT',
      );
      expect(kEntreeThemes.map((t) => t.label), contains('Mon avenir'));
    });
  });

  test('en-tête du mode réflexion : iPhone seulement', () {
    _ancienIphone(true);
    expect(kEnTetesPlateforme, {'X-App-Mode': 'reflexion'});
    _ancienIphone(false);
    expect(kEnTetesPlateforme, isEmpty);
  });

  group('cartes de réflexion (iPhone)', () {
    test('chaque arcane a un thème, sans mot de prédiction', () {
      for (final c in kTarotMajorArcana) {
        expect(kThemesReflexion[c.key], isNotNull, reason: c.key);
        final q = questionReflexion(c.key, 2).toLowerCase();
        for (final mot in ['destin', 'avenir', 'prédi', 'arrive', 'bientôt']) {
          expect(q, isNot(contains(mot)), reason: '${c.key} : $mot');
        }
      }
      expect(questionReflexion('l_etoile', 0), contains('?'));
      expect(questionReflexion('inconnue', 1), contains('évoque'));
    });

    test('voix : ni Myriam ni Séléna sur iPhone, toutes sur Android', () {
      _ancienIphone(true);
      for (final a in kAdvisors) {
        final sansVoix = a.guideKey == 'myriam' || a.guideKey == 'selena';
        expect(a.voicePath.isEmpty, sansVoix, reason: a.guideKey);
      }
      _ancienIphone(false);
      for (final a in kAdvisors) {
        expect(a.voicePath, isNotEmpty, reason: a.guideKey);
      }
    });
  });

  group('prix du premier mois (Apple)', () {
    SKProductWrapper produit({
      String prix = '6.99',
      SKProductDiscountWrapper? intro,
    }) => SKProductWrapper(
      productIdentifier: 'auryel_premium_monthly',
      localizedTitle: 'Premium',
      localizedDescription: '',
      priceLocale: SKPriceLocaleWrapper(
        currencySymbol: '€',
        currencyCode: 'EUR',
        countryCode: 'FR',
      ),
      price: prix,
      introductoryPrice: intro,
      discounts: const [],
    );

    SKProductDiscountWrapper offre({
      String prix = '2.99',
      SKProductDiscountPaymentMode mode =
          SKProductDiscountPaymentMode.payAsYouGo,
      SKSubscriptionPeriodUnit unite = SKSubscriptionPeriodUnit.month,
      int periodes = 1,
    }) => SKProductDiscountWrapper(
      price: prix,
      priceLocale: SKPriceLocaleWrapper(
        currencySymbol: '€',
        currencyCode: 'EUR',
        countryCode: 'FR',
      ),
      numberOfPeriods: periodes,
      paymentMode: mode,
      subscriptionPeriod: SKProductSubscriptionPeriodWrapper(
        numberOfUnits: 1,
        unit: unite,
      ),
      identifier: null,
      type: SKProductDiscountType.introductory,
    );

    test('1 mois à 2,99 € : « 2,99 € »', () {
      expect(prixPremierMoisDepuis(produit(intro: offre())), '2,99 €');
    });

    test('pas d’offre, essai gratuit, plusieurs mois ou pas moins cher : '
        'rien', () {
      expect(prixPremierMoisDepuis(produit()), isNull);
      expect(
        prixPremierMoisDepuis(
          produit(
            intro: offre(
              prix: '0',
              mode: SKProductDiscountPaymentMode.freeTrail,
            ),
          ),
        ),
        isNull,
      );
      expect(prixPremierMoisDepuis(produit(intro: offre(periodes: 3))), isNull);
      expect(
        prixPremierMoisDepuis(
          produit(intro: offre(unite: SKSubscriptionPeriodUnit.week)),
        ),
        isNull,
      );
      expect(
        prixPremierMoisDepuis(produit(intro: offre(prix: '6.99'))),
        isNull,
      );
    });

    test('format français', () {
      expect(formaterPrixApple('2.99', '€'), '2,99 €');
      expect(formaterPrixApple('3', 'CHF'), '3,00 CHF');
    });
  });

  group('mots des expériences sur iPhone (captures 1.1.18)', () {
    const interdits = [
      'tarot',
      'tirage',
      'cartes disent',
      'revenir',
      'réservent',
      'je sens',
    ];

    test('tuiles : Réflexion et Relation sur iPhone, inchangées sur '
        'Android', () {
      final tarot = kExplorerExperiences.firstWhere(
        (e) => e.sourceType == 'tarot',
      );
      final compat = kExplorerExperiences.firstWhere(
        (e) => e.sourceType == 'compatibility',
      );
      _ancienIphone(true);
      expect(tarot.title, 'Réflexion');
      expect(compat.title, 'Relation');
      expect(consultThemeLabel('tarot'), 'Réflexion');
      _ancienIphone(false);
      expect(tarot.title, 'Tarot');
      expect(compat.title, 'Compatibilité');
      expect(consultThemeLabel('tarot'), 'Tarot');
    });

    test('fiches des coachs : aucune question ni exemple de voyance', () {
      _ancienIphone(true);
      for (final cle in kGuideProfiles.keys) {
        final p = guideProfileOf(cle)!;
        final textes = [p.style, p.sample, ...p.questions];
        for (final t in textes) {
          for (final mot in interdits) {
            expect(
              t.toLowerCase().contains(mot),
              isFalse,
              reason: '$cle : « $t » contient « $mot »',
            );
          }
        }
      }
      for (final t in kConsultThemes) {
        expect(t.phrase.contains('où en est mon ex'), isFalse);
      }
      _ancienIphone(false);
      expect(
        guideProfileOf('luna')!.questions,
        contains('Mon ex va-t-il revenir ?'),
      );
    });
  });

  test('iPhone : aucune mesure Meta, même configurée et acceptée', () async {
    _ancienIphone(true);
    final e = await MetaEvents.create(
      config: const MetaConfig(appId: '123', clientToken: 'abc'),
      consentGranted: true,
    );
    expect(e, isA<NoopMetaEvents>());
    expect(e.isActive, isFalse);
  });

  group('iPhone identique à Android (21/11/2026)', () {
    setUp(() => debugSetIosApp(true));

    test('mêmes mots, mêmes expériences, aucun en-tête réflexion', () {
      expect(modeReflexion, isFalse);
      expect(coachText('Ton guide'), 'Ton guide');
      expect(pourIphone('Tarot', 'Réflexion'), 'Tarot');
      for (final id in kTiragesAndroidSeulement) {
        expect(tirageVisible(id), isTrue, reason: id);
      }
      expect(kEnTetesPlateforme, isEmpty);
      expect(wellbeingMode, isFalse);
      final tarot = kExplorerExperiences.firstWhere(
        (e) => e.sourceType == 'tarot',
      );
      expect(tarot.title, 'Tarot');
      expect(consultThemeLabel('tarot'), 'Tarot');
    });

    test('ce qu’Apple impose reste propre à l’iPhone', () {
      expect(aiConsentRequired, isTrue);
      expect(entreeSansCompte, isTrue);
      expect(codeTirageWebManuel, isTrue);
    });
  });
}
