import 'package:web/web.dart' as web;

/// Remplace l'adresse affichée sans recharger la page ni ajouter d'entrée
/// d'historique (un « retour » ne rejoue pas `?paiement=ok`).
void replaceBrowserUrl(Uri uri) {
  try {
    web.window.history.replaceState(null, '', uri.toString());
  } catch (_) {
    // Navigateur exotique : l'adresse reste, sans conséquence (le retour
    // n'est traité qu'une fois grâce au mémo effacé).
  }
}
