import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'notification_payload.dart';

/// Affiche une notification LOCALE quand un message FCM arrive alors que l'app
/// est au premier plan (Android n'affiche rien de lui-même dans ce cas).
///
/// Crée aussi le canal Android `auryel_default_v2` avec une visibilité PRIVÉE sur
/// l'écran verrouillé : le titre/corps affichés restent ceux, GÉNÉRIQUES,
/// envoyés par le serveur — jamais de contenu de consultation.
///
/// Le tap sur cette notif locale est routé via [onSelect] (même logique que
/// `onMessageOpenedApp`).
class LocalNotificationPresenter {
  LocalNotificationPresenter({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  static const _channel = AndroidNotificationChannel(
    'auryel_default_v2',
    'Auryel',
    description: 'Rappels doux et messages de ton guide.',
    importance: Importance.defaultImportance,
  );

  /// Résultats prêts (tirage web) : importance haute pour que la
  /// notification apparaisse en haut de l'écran.
  static const _canalResultats = AndroidNotificationChannel(
    'auryel_resultats',
    'Résultats de tirage',
    description: 'Quand le résultat de ton tirage est prêt.',
    importance: Importance.high,
  );

  /// Présentateur de l'appli (celui dont les touchers sont routés).
  static LocalNotificationPresenter? actif;

  bool _ready = false;
  void Function(NotificationPayload payload)? onSelect;

  /// Petite icône status bar (silhouette monochrome dédiée, cf.
  /// `res/drawable/ic_stat_auryel.xml`). JAMAIS l'icône launcher couleur.
  static const _smallIcon = 'ic_stat_auryel';

  Future<void> initialize() async {
    if (_ready) return;
    try {
      const initAndroid = AndroidInitializationSettings(_smallIcon);
      const initDarwin = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(
        const InitializationSettings(android: initAndroid, iOS: initDarwin),
        onDidReceiveNotificationResponse: _onResponse,
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_channel);
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_canalResultats);
      _ready = true;
      actif = this;
    } catch (e) {
      // Plugin non disponible (tests / plateforme) -> présentateur inerte.
      if (kDebugMode) debugPrint('LocalNotificationPresenter init KO: $e');
      _ready = false;
    }
  }

  /// Affiche le payload s'il est routable (type connu). Rien de sensible :
  /// on n'affiche QUE `title` / `body` fournis par le serveur.
  Future<void> show(NotificationPayload payload) async {
    if (!_ready || !payload.isActionable) return;
    final title = payload.title ?? 'Auryel';
    final body = payload.body ?? '';
    try {
      await _plugin.show(
        payload.type.hashCode & 0x7fffffff,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            icon: _smallIcon,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            visibility: NotificationVisibility.private,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: jsonEncode({
          'type': payload.type.wire,
          if (payload.advisor != null) 'advisor': payload.advisor,
          if (payload.consultationId != null)
            'consultation_id': payload.consultationId,
          if (payload.contentId != null) 'content_id': payload.contentId,
        }),
      );
    } catch (_) {
      /* affichage best-effort */
    }
  }

  /// « Ton tirage est prêt / Voir mon résultat » (tirage web). `false` si
  /// rien n'a pu être affiché.
  Future<bool> annoncerResultatWeb() async {
    if (!_ready) return false;
    try {
      await _plugin.show(
        NotificationType.resultatWeb.hashCode & 0x7fffffff,
        'Ton tirage est prêt',
        'Voir mon résultat',
        NotificationDetails(
          android: AndroidNotificationDetails(
            _canalResultats.id,
            _canalResultats.name,
            channelDescription: _canalResultats.description,
            icon: _smallIcon,
            importance: Importance.high,
            priority: Priority.high,
            visibility: NotificationVisibility.private,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: jsonEncode({'type': NotificationType.resultatWeb.wire}),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  void _onResponse(NotificationResponse response) {
    final cb = onSelect;
    if (cb == null) return;
    final raw = response.payload;
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        cb(
          NotificationPayload.fromData(
            decoded.map<String, Object?>((k, v) => MapEntry(k.toString(), v)),
          ),
        );
        return;
      }
    } catch (_) {
      // Legacy local notifications stored only the wire type.
    }
    cb(NotificationPayload(type: NotificationType.fromWire(raw)));
  }
}
