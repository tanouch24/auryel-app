import 'package:firebase_core/firebase_core.dart';

/// Configuration Firebase de la VERSION WEB, injectée au build :
///
///   flutter build web \
///     --dart-define=FIREBASE_WEB_API_KEY=… \
///     --dart-define=FIREBASE_WEB_APP_ID=… \
///     --dart-define=FIREBASE_WEB_MESSAGING_SENDER_ID=… \
///     --dart-define=FIREBASE_WEB_PROJECT_ID=… \
///     --dart-define=FIREBASE_WEB_VAPID_KEY=…
///
/// (et les mêmes valeurs dans `web/firebase-config.js` pour le service
/// worker). Absente -> notifications web indisponibles, aucun crash.
/// Android / iOS n'utilisent jamais ce fichier (config native).
class FirebaseWebConfig {
  const FirebaseWebConfig._();

  static const String apiKey = String.fromEnvironment('FIREBASE_WEB_API_KEY');
  static const String appId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
  static const String messagingSenderId = String.fromEnvironment(
    'FIREBASE_WEB_MESSAGING_SENDER_ID',
  );
  static const String projectId = String.fromEnvironment(
    'FIREBASE_WEB_PROJECT_ID',
  );

  /// Clé publique « Web Push » (Cloud Messaging > Certificats Web Push).
  static const String vapidKey = String.fromEnvironment(
    'FIREBASE_WEB_VAPID_KEY',
  );

  static bool get isConfigured =>
      apiKey.isNotEmpty &&
      appId.isNotEmpty &&
      messagingSenderId.isNotEmpty &&
      projectId.isNotEmpty &&
      vapidKey.isNotEmpty;

  static FirebaseOptions get options => const FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    messagingSenderId: messagingSenderId,
    projectId: projectId,
    authDomain: '$projectId.firebaseapp.com',
  );
}
