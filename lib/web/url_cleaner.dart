// Nettoyage de l'adresse du navigateur après un retour de paiement.
// Mobile : rien (import conditionnel, aucune dépendance web).
export 'url_cleaner_stub.dart'
    if (dart.library.js_interop) 'url_cleaner_web.dart';
