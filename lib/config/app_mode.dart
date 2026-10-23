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
    _wellbeingModeOverride ?? (defaultTargetPlatform == TargetPlatform.iOS);

/// Tests uniquement : force le mode (`null` = revenir à la plateforme).
@visibleForTesting
void debugSetWellbeingMode(bool? value) => _wellbeingModeOverride = value;

/// Magasin de l'appareil, pour les textes d'achat (« depuis Google Play »
/// sur Android, « depuis l'App Store » sur iPhone), quel que soit le mode.
bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;

/// « Google Play » ou « l’App Store » (avec article, après « via/depuis »).
String get storeName => _isIos ? 'l’App Store' : 'Google Play';

/// Chemin vers la gestion des abonnements.
String get storeSubscriptionsPath =>
    _isIos ? 'Réglages → Abonnements' : 'Google Play → Abonnements';

/// Consigne affichée si la page de gestion ne s'ouvre pas.
String get storeManageHint => _isIos
    ? 'Ouvre Réglages, touche ton nom puis Abonnements pour gérer ou '
          'résilier ton abonnement Auryel.'
    : 'Ouvre l’app Google Play puis Abonnements pour gérer ou résilier '
          'ton abonnement Auryel.';
