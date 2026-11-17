// Mesure des jeux d'accueil (17/11/2026). Avant le compte, `onboarding_step`
// part sur la route anonyme, qui EXIGE un `index` (1 à 99) : la version 36
// l'envoyait sans, et le serveur refusait tout. Chaque étape a donc ici son
// ordre dans l'entonnoir. Jamais de contenu (ni prénom, ni nombre, ni carte).

import 'dart:async';

import 'package:flutter/widgets.dart';

import 'first_party_analytics.dart';

/// Ordre des étapes dans l'entonnoir d'Auryel Control.
const Map<String, int> kEtapesJeux = {
  // Arrivée (« Qu'est-ce qui t'amène aujourd'hui ? »)
  'arrivee_manque': 10,
  'arrivee_couple': 10,
  'arrivee_amour': 10,
  'arrivee_avenir': 10,
  // Je cherche l'amour
  'amour_debut': 11,
  'amour_mentalisme_fin': 12,
  'amour_mentalisme_passe': 12,
  'portrait_demande': 13,
  'portrait_pret': 14,
  'portrait_echec': 14,
  'portrait_passe': 14,
  'affiche_enregistree': 15,
  'affiche_partagee': 15,
  'portrait_signale': 15,
  'affiche_partagee_discussion': 26,
  'choix_chiffre': 16,
  'choix_carte': 16,
  // Prénom
  'prenom_debut': 11,
  'prenom_reussi': 12,
  'prenom_rate': 12,
  'prenom_passe': 12,
  // Nombre
  'nombre_debut': 16,
  'nombre_fin': 17,
  'nombre_passe': 17,
  // Carte
  'carte_debut': 18,
  'carte_revelee': 19,
  'carte_passe': 19,
  // Fin : écran du guide
  'amour_fin': 20,
  'fin': 20,
  'theme_theme_amour': 20,
  'theme_theme_avenir': 20,
  'theme_theme_personne': 20,
};

/// Envoie l'étape `jeu_<etape>` une fois par installation.
void mesurerJeu(BuildContext context, String etape) {
  final index = kEtapesJeux[etape];
  if (index == null) return;
  final nom = 'jeu_$etape';
  unawaited(
    FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
          'onboarding_step',
          properties: {'step': nom, 'index': index},
          idempotencyKey: 'step:$nom',
        ) ??
        Future<void>.value(),
  );
}
