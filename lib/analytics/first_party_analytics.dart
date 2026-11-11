import 'dart:async';
import 'dart:io' show Platform;

import '../api/api_client.dart';
import '../data/explorer_du_jour_memo.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

/// Minimal first-party analytics client.
///
/// Analytics is deliberately best-effort: it has a short timeout, no retry
/// loop, no user-visible error and can never block a product action.
class FirstPartyAnalytics {
  FirstPartyAnalytics({
    required this.api,
    required this.tokenProvider,
    this.installationIdProvider,
  });

  final ApiClient api;
  final Future<String?> Function() tokenProvider;

  /// Identifiant d'installation (haché côté serveur) : relie les étapes
  /// d'avant inscription au compte créé ensuite (03/11/2026).
  final Future<String?> Function()? installationIdProvider;

  /// Seuls événements envoyés sans compte (même liste côté serveur).
  static const Set<String> anonymousEvents = <String>{
    'app_opened',
    'onboarding_step',
    'app_backgrounded',
    'install_attributed',
  };
  bool _sessionStarted = false;

  String get platform {
    if (kIsWeb) return 'web';
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    return 'web';
  }

  Future<void> log(
    String eventName, {
    Map<String, dynamic> properties = const <String, dynamic>{},
    String? idempotencyKey,
  }) async {
    try {
      final token = await tokenProvider().timeout(const Duration(seconds: 2));
      String? installationId;
      try {
        installationId = await installationIdProvider?.call().timeout(
          const Duration(seconds: 2),
        );
      } catch (_) {
        installationId = null;
      }
      final signedIn = token != null && token.isNotEmpty;
      if (!signedIn &&
          (installationId == null || !anonymousEvents.contains(eventName))) {
        return;
      }
      final body = <String, dynamic>{
        'event_name': eventName,
        'platform': platform,
        if (properties.isNotEmpty) 'properties': properties,
        // ignore: use_null_aware_elements
        if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
        // ignore: use_null_aware_elements
        if (installationId != null) 'installation_id': installationId,
      };
      await (signedIn
              ? api.postJson('/api/app/analytics/events', body, bearer: token)
              : api.postJson('/api/app/analytics/anon-events', body))
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Analytics must never affect authentication, navigation, billing or UX.
    }
    // 11/11/2026 : une expérience terminée qui est celle du jour compte
    // aussi comme « lecture du jour faite » (tableau de bord, parcours).
    if (eventName == 'explorer_experience_completed' &&
        properties['source_type'] != null &&
        properties['source_type'] == ExplorerDuJourMemo.typeDuJour) {
      await log(
        'explorer_daily_reading_done',
        properties: {'experience_type': properties['source_type']},
        idempotencyKey: idempotencyKey == null
            ? null
            : 'daily_done:$idempotencyKey',
      );
    }
  }

  Future<void> logSessionStarted() async {
    if (_sessionStarted) return;
    _sessionStarted = true;
    await log('app_opened');
    await log('session_started');
  }
}

class FirstPartyAnalyticsScope extends InheritedWidget {
  const FirstPartyAnalyticsScope({
    super.key,
    required this.analytics,
    required super.child,
  });

  final FirstPartyAnalytics analytics;

  static FirstPartyAnalytics? maybeReadOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<FirstPartyAnalyticsScope>()
      ?.analytics;

  @override
  bool updateShouldNotify(FirstPartyAnalyticsScope oldWidget) =>
      oldWidget.analytics != analytics;
}
