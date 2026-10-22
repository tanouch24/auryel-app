import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'web_push_logic.dart';

@JS('auryelCanPromptInstall')
external JSBoolean? _canPromptInstall();

@JS('auryelPromptInstall')
external JSPromise<JSString>? _promptInstall();

@JS('auryelSetStartUrl')
external void _setStartUrl(JSString url);

@JS('auryelShowNotification')
external void _showNotification(JSString title, JSString body, JSString data);

/// Lit l'état du navigateur (jamais d'exception).
WebPushEnv readWebPushEnv() {
  try {
    final window = web.window;
    final nav = window.navigator;
    final standaloneIos =
        (nav as JSObject).getProperty<JSAny?>('standalone'.toJS)?.dartify() ==
        true;
    final standaloneMedia = window
        .matchMedia('(display-mode: standalone)')
        .matches;
    final hasNotification = (window as JSObject).has('Notification');
    final pushSupported =
        hasNotification &&
        window.has('PushManager') &&
        (nav as JSObject).has('serviceWorker');
    final permission = hasNotification
        ? web.Notification.permission
        : 'unsupported';
    bool canInstall = false;
    try {
      canInstall = _canPromptInstall()?.toDart ?? false;
    } catch (_) {}
    return WebPushEnv(
      userAgent: nav.userAgent,
      maxTouchPoints: nav.maxTouchPoints,
      standalone: standaloneIos || standaloneMedia,
      pushSupported: pushSupported,
      permission: permission,
      canPromptInstall: canInstall,
    );
  } catch (_) {
    return const WebPushEnv(userAgent: '');
  }
}

/// Montre l'invite d'installation gardée par `index.html` (après un tap).
/// `accepted`, `dismissed` ou `unavailable`.
Future<String> promptWebInstall() async {
  try {
    final p = _promptInstall();
    if (p == null) return 'unavailable';
    return (await p.toDart).toDart;
  } catch (_) {
    return 'unavailable';
  }
}

/// Clic sur une notification web alors que l'app est ouverte (transmis par
/// le service worker). Rejoue les clics arrivés avant l'abonnement.
void setWebNotificationClickHandler(
  void Function(Map<String, Object?> data) handler,
) {
  void deliver(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is Map) {
        handler(decoded.map((k, v) => MapEntry(k.toString(), v as Object?)));
      }
    } catch (_) {}
  }

  try {
    final w = web.window as JSObject;
    w.setProperty(
      'auryelOnNotificationClick'.toJS,
      ((JSString json) => deliver(json.toDart)).toJS,
    );
    final pending = w.getProperty<JSArray<JSString>?>(
      'auryelPendingNotifications'.toJS,
    );
    if (pending != null) {
      for (final j in pending.toDart) {
        deliver(j.toDart);
      }
      w.setProperty('auryelPendingNotifications'.toJS, <JSString>[].toJS);
    }
  } catch (_) {}
}

/// Adresse de départ de l'appli installée (manifeste réécrit).
void setWebStartUrl(String startUrl) {
  try {
    _setStartUrl(startUrl.toJS);
  } catch (_) {}
}

/// Message reçu app ouverte : notification affichée par le service worker.
void showWebNotification(String title, String body, Map<String, Object?> data) {
  try {
    _showNotification(title.toJS, body.toJS, jsonEncode(data).toJS);
  } catch (_) {}
}

/// Navigue vers [url] dans l'onglet courant (ex. `x-safari-https://…`).
void openWebUrl(String url) {
  try {
    web.window.location.href = url;
  } catch (_) {}
}

/// La page est-elle encore affichée (pas partie vers une autre appli) ?
bool webPageVisible() {
  try {
    return web.document.visibilityState == 'visible';
  } catch (_) {
    return true;
  }
}

/// Chemin actuel de la page (sans requête).
String webCurrentPath() {
  try {
    return web.window.location.pathname;
  } catch (_) {
    return '/';
  }
}

/// Marges de sécurité de l'écran (haut, droite, bas, gauche) en pixels CSS,
/// lues sur la sonde `#auryel-safe` d'`index.html` (`env(safe-area-inset-*)`).
/// Flutter web ne les transmet pas : sans elles, l'app installée sur iPhone
/// passe sous l'heure et sous la barre de geste.
List<double> webSafeAreaInsets() {
  try {
    final probe = web.document.getElementById('auryel-safe');
    if (probe == null) return const [0, 0, 0, 0];
    final style = web.window.getComputedStyle(probe);
    double px(String v) => double.tryParse(v.replaceAll('px', '').trim()) ?? 0;
    return [
      px(style.paddingTop),
      px(style.paddingRight),
      px(style.paddingBottom),
      px(style.paddingLeft),
    ];
  } catch (_) {
    return const [0, 0, 0, 0];
  }
}
