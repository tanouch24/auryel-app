// Accès au navigateur pour les notifications web et l'installation.
// Mobile / tests : versions inertes (import conditionnel).
export 'web_platform_stub.dart'
    if (dart.library.js_interop) 'web_platform_web.dart';
