import 'web_push_logic.dart';

/// Hors navigateur : rien à lire.
WebPushEnv readWebPushEnv() => WebPushEnv.none;

/// Hors navigateur : aucune invite d'installation.
Future<String> promptWebInstall() async => 'unavailable';

/// Hors navigateur : aucun clic de notification web.
void setWebNotificationClickHandler(
  void Function(Map<String, Object?> data) handler,
) {}

/// Hors navigateur : pas de manifeste.
void setWebStartUrl(String startUrl) {}

/// Hors navigateur : rien à afficher.
void showWebNotification(
  String title,
  String body,
  Map<String, Object?> data,
) {}
