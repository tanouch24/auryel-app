// Configuration Firebase de la version web, lue par le service worker des
// notifications (firebase-messaging-sw.js).
//
// À REMPLIR depuis la console Firebase (Paramètres du projet > Vos
// applications > application Web > « Configuration du SDK »). Ce sont des
// identifiants publics (ils figurent dans toute page web Firebase), pas des
// secrets. Laisser `null` = notifications web indisponibles, sans erreur.
//
// Les mêmes valeurs sont passées à l'app au build :
//   --dart-define=FIREBASE_WEB_API_KEY=…  FIREBASE_WEB_APP_ID=…
//   FIREBASE_WEB_MESSAGING_SENDER_ID=…  FIREBASE_WEB_PROJECT_ID=…
//   FIREBASE_WEB_VAPID_KEY=…
self.AURYEL_FIREBASE_CONFIG = null;
/* Exemple :
self.AURYEL_FIREBASE_CONFIG = {
  apiKey: "…",
  authDomain: "<projet>.firebaseapp.com",
  projectId: "<projet>",
  messagingSenderId: "…",
  appId: "1:…:web:…",
};
*/
