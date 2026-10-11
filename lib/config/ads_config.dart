import 'package:flutter/foundation.dart';

/// Interrupteur UNIQUE des publicités (AdMob : récompensées, App Open,
/// bannières, consentement UMP).
///
/// 11/10/2026 — décision de Nathanyel : publicités COUPÉES. Le code AdMob et
/// la dépendance `google_mobile_ads` restent en place pour plus tard.
/// Tant que la valeur est `false` :
/// - AdMob n'est ni initialisé ni chargé, aucun formulaire de consentement
///   publicitaire n'est demandé ([AuryelAds] sort immédiatement) ;
/// - aucun écran ne parle de publicité (ni « Regarder une publicité », ni
///   « Sans publicité » comme avantage Premium).
///
/// Repasser à `true` rétablit exactement le comportement précédent.
const bool kAdsEnabled = false;

bool? _adsEnabledOverride;

/// Valeur lue par toute l'app (jamais [kAdsEnabled] directement), pour que
/// les tests puissent la forcer avec [debugSetAdsEnabled].
bool get adsEnabled => _adsEnabledOverride ?? kAdsEnabled;

/// Tests uniquement : force l'interrupteur (`null` = revenir à [kAdsEnabled]).
@visibleForTesting
void debugSetAdsEnabled(bool? value) => _adsEnabledOverride = value;
