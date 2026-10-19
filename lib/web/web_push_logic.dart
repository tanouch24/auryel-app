/// Logique PURE (sans navigateur) des notifications web : type d'appareil,
/// étape à proposer, réapparition de la carte d'accueil, notification reçue
/// dans l'adresse. Testable partout ; la lecture du navigateur est dans
/// `web_platform*.dart`.
library;

/// Ce que le navigateur dit de lui-même.
class WebPushEnv {
  const WebPushEnv({
    required this.userAgent,
    this.maxTouchPoints = 0,
    this.standalone = false,
    this.pushSupported = false,
    this.permission = 'unsupported',
    this.canPromptInstall = false,
  });

  final String userAgent;
  final int maxTouchPoints;

  /// App lancée depuis l'écran d'accueil (`display-mode: standalone` ou
  /// `navigator.standalone` sur iPhone).
  final bool standalone;

  /// `PushManager` + `Notification` + service worker présents.
  final bool pushSupported;

  /// `Notification.permission` : `default`, `granted`, `denied`, ou
  /// `unsupported`.
  final String permission;

  /// Invite d'installation du navigateur disponible (Android / ordinateur).
  final bool canPromptInstall;

  /// Hors navigateur (Android / iOS natifs, tests).
  static const WebPushEnv none = WebPushEnv(userAgent: '');
}

enum WebDeviceKind {
  /// iPhone / iPad dans Safari (ou une fenêtre Safari intégrée à une appli,
  /// comme le navigateur de WhatsApp : même signature, indiscernable).
  iosSafari,

  /// iPhone / iPad dans Chrome (`CriOS`) : ajout possible via Partager.
  iosChrome,

  /// iPhone / iPad dans un autre navigateur (Firefox, Edge, Opera…).
  iosOtherBrowser,

  /// iPhone / iPad dans le navigateur intégré d'une appli qui se signale
  /// (Instagram, Facebook, Messenger, LINE, Snapchat, TikTok…).
  iosInAppBrowser,
  android,
  desktop,
}

/// Signatures des navigateurs intégrés d'applis (dans l'UA).
const List<String> _inAppMarkers = [
  'fban',
  'fbav',
  'fb_iab',
  'instagram',
  'messenger',
  ' line/',
  'snapchat',
  'tiktok',
  'musical_ly',
  'bytedance',
  'twitter',
  'linkedinapp',
  'pinterest',
  'gsa/',
];

WebDeviceKind detectWebDevice(String userAgent, {int maxTouchPoints = 0}) {
  final ua = userAgent.toLowerCase();
  // iPadOS se présente comme un Mac, mais tactile.
  final isIos =
      ua.contains('iphone') ||
      ua.contains('ipad') ||
      ua.contains('ipod') ||
      (ua.contains('macintosh') && maxTouchPoints > 1);
  if (isIos) {
    if (_inAppMarkers.any(ua.contains)) return WebDeviceKind.iosInAppBrowser;
    if (ua.contains('crios')) return WebDeviceKind.iosChrome;
    final otherBrowser =
        ua.contains('fxios') ||
        ua.contains('edgios') ||
        ua.contains('opios') ||
        ua.contains('opt/');
    return otherBrowser
        ? WebDeviceKind.iosOtherBrowser
        : WebDeviceKind.iosSafari;
  }
  if (ua.contains('android')) return WebDeviceKind.android;
  return WebDeviceKind.desktop;
}

bool isIosDevice(WebDeviceKind d) =>
    d == WebDeviceKind.iosSafari ||
    d == WebDeviceKind.iosChrome ||
    d == WebDeviceKind.iosOtherBrowser ||
    d == WebDeviceKind.iosInAppBrowser;

/// Adresse publique de la version web.
const String kWebAppHost = 'app.auryelvoyance.com';

final RegExp _safePath = RegExp(r'^/[A-Za-z0-9/_-]*$');
final RegExp _safeWa = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Marqueur d'arrivée par le bouton « Ouvrir dans Safari » (aucune donnée
/// personnelle) : l'écran de connexion explique quoi faire.
const String kFromParam = 'from';
const String kFromWaSafari = 'wa-safari';

/// Lien à copier / à ouvrir ailleurs : `https://app.auryelvoyance.com/`,
/// le chemin actuel s'il est simple, `?wa=<code>` (code vérifié) et
/// `from=wa-safari`. Aucun autre paramètre n'est recopié.
Uri webShareLink({String path = '/', String? waCode}) {
  final p = _safePath.hasMatch(path) ? path : '/';
  final wa = (waCode != null && _safeWa.hasMatch(waCode)) ? waCode : null;
  return Uri(
    scheme: 'https',
    host: kWebAppHost,
    path: p,
    queryParameters: {'wa': ?wa, kFromParam: kFromWaSafari},
  );
}

/// `?from=wa-safari` dans l'adresse d'arrivée.
bool arrivedFromWaSafari(Uri uri) =>
    uri.queryParameters[kFromParam] == kFromWaSafari;

/// Ouvre Safari depuis une appli (iOS 17+) : `x-safari-https://…`.
String safariOpenUrl({String path = '/', String? waCode}) {
  final link = webShareLink(path: path, waCode: waCode).toString();
  return 'x-safari-$link';
}

/// Version majeure de Safari (`Version/26.0` -> 26), `null` si absente.
/// Sur iOS 26, l'UA garde un ancien « iPhone OS 18_x » : seule la mention
/// `Version/` est fiable.
int? safariMajorVersion(String userAgent) {
  final m = RegExp(r'Version/(\d+)').firstMatch(userAgent);
  return m == null ? null : int.tryParse(m.group(1)!);
}

/// Safari iOS 26+ : plus de bouton Partager en bas ; le menu (··· / ≡) est
/// dans la pilule d'adresse.
bool usesIos26SafariBar(String userAgent) {
  final v = safariMajorVersion(userAgent);
  return v != null && v >= 26;
}

enum WebPushStep {
  /// iPhone pas encore installé : gestes Partager -> « Sur l'écran
  /// d'accueil » (Safari n'autorise le push qu'une fois installé).
  installIos,

  /// Android pas installé : bouton « Installer » (ou consigne). Les
  /// notifications peuvent déjà être activées dans Chrome.
  installAndroid,

  /// Prêt : bouton « Activer mes notifications ».
  enable,

  /// Déjà activées.
  enabled,

  /// Refusées : se règle dans les réglages du navigateur / du téléphone.
  denied,

  /// Navigateur sans push (ou iOS < 16.4).
  unsupported,
}

WebPushStep webPushStep(WebPushEnv env) {
  final device = detectWebDevice(
    env.userAgent,
    maxTouchPoints: env.maxTouchPoints,
  );
  final isIos = isIosDevice(device);
  if (isIos && !env.standalone) return WebPushStep.installIos;
  if (env.permission == 'granted' && env.pushSupported) {
    return WebPushStep.enabled;
  }
  if (device == WebDeviceKind.android && !env.standalone) {
    return WebPushStep.installAndroid;
  }
  if (!env.pushSupported) return WebPushStep.unsupported;
  if (env.permission == 'denied') return WebPushStep.denied;
  return WebPushStep.enable;
}

/// Attente avant d'ouvrir la page à l'arrivée (accueil stabilisé).
const Duration kWebPushIntroDelay = Duration(milliseconds: 1500);

/// Délai avant que la carte d'accueil fermée ne revienne.
const Duration kWebPushCardSnooze = Duration(days: 3);

/// Carte « Reçois tes messages » sur l'accueil web : tant que rien n'est
/// installé / activé, jamais en détresse, au plus une fois tous les 3 jours
/// après fermeture.
bool shouldShowWebPushCard({
  required WebPushStep step,
  required DateTime now,
  DateTime? dismissedAt,
  bool distress = false,
}) {
  if (distress) return false;
  if (step == WebPushStep.enabled ||
      step == WebPushStep.unsupported ||
      step == WebPushStep.denied) {
    return false;
  }
  if (dismissedAt == null) return true;
  return now.difference(dismissedAt) >= kWebPushCardSnooze;
}

/// Notification ayant ouvert l'app : `/?notif=<type>&notif_advisor=…`
/// (écrit par `firebase-messaging-sw.js`). `null` sans notification.
Map<String, Object?>? notificationDataFromUri(Uri uri) {
  final q = uri.queryParameters;
  final type = q['notif']?.trim();
  if (type == null || type.isEmpty) return null;
  return <String, Object?>{
    'type': type,
    for (final k in const ['advisor', 'consultation_id', 'content_id'])
      if ((q['notif_$k'] ?? '').trim().isNotEmpty) k: q['notif_$k']!.trim(),
  };
}

/// Paramètres d'arrivée à retirer de l'adresse une fois lus (les
/// `notif_*` aussi).
const List<String> kWebLaunchParams = ['paiement', 'notif', 'wa', 'from'];

/// Même adresse sans les paramètres [names] ni `notif_*` (le reste et le
/// `#` restent).
Uri stripQueryParams(Uri uri, Iterable<String> names) {
  bool drop(String k) => names.contains(k) || k.startsWith('notif_');
  if (!uri.queryParameters.keys.any(drop)) return uri;
  final params = Map<String, String>.of(uri.queryParameters)
    ..removeWhere((k, _) => drop(k));
  return Uri(
    scheme: uri.scheme,
    userInfo: uri.userInfo,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: uri.path,
    queryParameters: params.isEmpty ? null : params,
    fragment: uri.hasFragment ? uri.fragment : null,
  );
}
