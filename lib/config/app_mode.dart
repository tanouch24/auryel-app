import 'package:flutter/foundation.dart';

/// Mode « Bien-être » (version iPhone, 19/10/2026).
///
/// Apple a refusé l'app iOS au titre de la règle 4.3(b) (astrologie,
/// horoscope, lecture de la main, voyance : catégorie saturée). Sur iPhone,
/// Auryel est donc présenté comme un guide personnel de bien-être : activité
/// physique douce, respiration, méditation, sommeil, lecture. Aucune surface
/// de divination (Explorer, ciel du jour, tarot, compatibilité…) n'y apparaît.
///
/// Android reste exactement comme avant : le mode n'est actif que sur iOS.
/// Toute l'app lit [wellbeingMode] ; les tests le forcent avec
/// [debugSetWellbeingMode] (même schéma que `ads_config.dart`).
bool? _wellbeingModeOverride;

/// `true` sur iPhone/iPad (sauf forçage de test), `false` ailleurs.
bool get wellbeingMode =>
    _wellbeingModeOverride ??
    (modeReflexion && defaultTargetPlatform == TargetPlatform.iOS);

/// Tests uniquement : force le mode (`null` = revenir à la plateforme).
@visibleForTesting
void debugSetWellbeingMode(bool? value) => _wellbeingModeOverride = value;

bool? _iosAppOverride;

bool? _modeReflexionOverride;

/// Mode « réflexion » de l'app iPhone (1.1.17 à 1.1.19 : coach, sans
/// voyance, divertissements laissés à Android). ARRÊTÉ le 21/11/2026 sur
/// ordre de Nathanyel : l'iPhone est IDENTIQUE à Android (mêmes écrans,
/// mêmes expériences, mêmes textes). Seul reste propre à l'iPhone ce
/// qu'Apple impose : StoreKit, « App Store », accord IA, photos, entrée sans
/// compte, suppression du compte, pas de suivi Meta. `true` rétablit
/// l'ancien mode (tests).
bool get modeReflexion => _modeReflexionOverride ?? false;

/// Tests uniquement : force le mode réflexion (`null` = arrêté).
@visibleForTesting
void debugSetModeReflexion(bool? value) => _modeReflexionOverride = value;

/// Appli iPhone/iPad installée (pas le site web ouvert sur un iPhone).
bool get iosApp =>
    _iosAppOverride ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

/// Tests uniquement : force « appli iPhone » (`null` = plateforme).
@visibleForTesting
void debugSetIosApp(bool? value) => _iosAppOverride = value;

/// Écran d'accord IA AVANT tout envoi (App Store 5.1.2(i)) : appli iPhone
/// seulement. Android et web suivent la décision du 11/11/2026 (information
/// dans les CGU, sans écran).
bool get aiConsentRequired => iosApp;

/// Entrée sans inscription (règle Apple 5.1.1(v), 20/11/2026) : sur iPhone,
/// et depuis le 22/11/2026 sur la version web (décision de Nathanyel), la 1re
/// réponse se lit sans compte ; la suite demande un compte (serveur :
/// `account_required`). Android : aligné le 21/12/2026 (audit des 54 applis,
/// priorité 1 : répondre vite), la 1re réponse se lit aussi sans compte.
bool get entreeSansCompte => _webOverride ?? true;

bool? _webOverride;

/// Tests uniquement : `false` = ancien parcours « compte avant la 1re réponse ».
@visibleForTesting
void debugSetWebSansCompte(bool? value) => _webOverride = value;

/// Code de la page web des tirages saisi à la main : iPhone seulement
/// (Android le reçoit par Google Play).
bool get codeTirageWebManuel => iosApp;

/// iPhone (plan du 19/11/2026, avis ChatGPT validé par Nathanyel, règle
/// Apple 4.3(b)) : divertissements laissés à Android et au site. Sur
/// iPhone ils n'apparaissent nulle part (ni onglet, ni Accueil, ni lien).
const Set<String> kTiragesAndroidSeulement = {
  'palm',
  'coffee',
  'crystal_ball',
  'soulmate',
  'oui_non',
  'compat_signes',
  'horoscope',
};

/// En-têtes envoyés au serveur selon l'appli : l'iPhone demande le mode
/// « réflexion » (coach, aucune prédiction). Android et le web : rien.
Map<String, String> get kEnTetesPlateforme =>
    modeReflexion ? const {'X-App-Mode': 'reflexion'} : const {};

/// Texte propre à l'app iPhone (règle Apple 4.3(b), 19/11/2026) : aucun
/// mot de voyance ni de prédiction. Android garde son texte.
String pourIphone(String android, String iphone) =>
    modeReflexion ? iphone : android;

/// `false` pour un divertissement absent de l'app iPhone.
bool tirageVisible(String id) =>
    !modeReflexion || !kTiragesAndroidSeulement.contains(id);

/// Sur l'app iPhone, les guides s'appellent « coachs » (décision de
/// Nathanyel du 18/11/2026, comme la version acceptée par Apple) :
/// « ton guide » -> « ton coach ». Libellés de l'app uniquement ; Android et
/// la version web gardent « guide ».
String coachText(String s) {
  if (!modeReflexion) return s;
  return s
      .replaceAllMapped(RegExp(r'\bGUIDE(S?)\b'), (m) => 'COACH${m[1]}')
      .replaceAllMapped(
        RegExp(r'\b([Gg])uide(s?)\b'),
        (m) => '${m[1] == 'G' ? 'C' : 'c'}oach${m[2]}',
      );
}

/// Magasin de l'appareil, pour les textes d'achat (« depuis Google Play »
/// sur Android, « depuis l'App Store » sur iPhone), quel que soit le mode.
bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;

/// Identifiant App Store d'Auryel (fiche publique, 18/11/2026).
const String kAppStoreId = '6822256060';

/// Fiche App Store (sans suivi : les liens de campagne Apple demandent un
/// jeton fournisseur).
const String kAppStoreUrl = 'https://apps.apple.com/app/id$kAppStoreId';

/// Lien vers le magasin de l'appareil : App Store sur iPhone/iPad (appli ou
/// Safari), sinon Google Play avec le suivi [playReferrer] (non encodé).
String storeLink({String? playReferrer}) {
  if (_isIos) return kAppStoreUrl;
  const play =
      'https://play.google.com/store/apps/details?id=com.auryel.auryel';
  if (playReferrer == null || playReferrer.isEmpty) return play;
  return '$play&referrer=${Uri.encodeComponent(playReferrer)}';
}

/// « Google Play » ou « l’App Store » (avec article, après « via/depuis »).
String get storeName => _isIos ? 'l’App Store' : 'Google Play';

/// Où résilier « en deux appuis ».
String get storeCancelPlace => _isIos ? 'les Réglages' : 'Google Play';

/// Chemin vers la gestion des abonnements.
String get storeSubscriptionsPath =>
    _isIos ? 'Réglages → Abonnements' : 'Google Play → Abonnements';

/// Consigne affichée si la page de gestion ne s'ouvre pas.
String get storeManageHint => _isIos
    ? 'Ouvre Réglages, touche ton nom puis Abonnements pour gérer ou '
          'résilier ton abonnement Auryel.'
    : 'Ouvre l’app Google Play puis Abonnements pour gérer ou résilier '
          'ton abonnement Auryel.';
