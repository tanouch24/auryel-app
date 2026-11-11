import 'package:flutter/foundation.dart';

/// Interrupteur des roues (roue cadeau de fin du gratuit, roue « question
/// offerte ») et de la réponse floutée (« réponse en suspens »).
///
/// 11/11/2026 — plan 90 jours validé par Nathanyel (maquette du 10/11) :
/// « Roue et floutage retirés. Offre dans l'interface, jamais dans le
/// chat. » Le code reste en place ; `true` rétablit l'ancien comportement.
const bool kRoueEtApercuActifs = false;

bool? _override;

/// Valeur lue par toute l'app, forçable dans les tests.
bool get roueEtApercuActifs => _override ?? kRoueEtApercuActifs;

/// Tests uniquement (`null` = revenir à [kRoueEtApercuActifs]).
@visibleForTesting
void debugSetRoueEtApercu(bool? value) => _override = value;
