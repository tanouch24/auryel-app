import 'dart:async';

import 'first_party_analytics.dart';

/// Parcours (03/11/2026) : à quelle étape les gens décrochent. Seulement des
/// noms d'étapes et d'écrans, jamais de contenu. Avant inscription, les
/// événements partent sans compte, rattachés à l'installation (hachée côté
/// serveur). Toujours silencieux : ne bloque ni n'affiche rien.
class Journey {
  Journey._();

  static FirstPartyAnalytics? _analytics;

  /// Écran en cours, envoyé quand l'app passe en arrière-plan.
  static String screen = 'demarrage';

  static final Set<String> _stepsSent = <String>{};

  static void attach(FirstPartyAnalytics analytics) => _analytics = analytics;

  /// Étape d'inscription atteinte, une fois par installation. [index] : ordre
  /// d'affichage dans l'entonnoir.
  static void step(String name, int index) {
    screen = name;
    final analytics = _analytics;
    if (analytics == null || !_stepsSent.add(name)) return;
    unawaited(
      analytics.log(
        'onboarding_step',
        properties: <String, dynamic>{'step': name, 'index': index},
        idempotencyKey: 'step:$name',
      ),
    );
  }

  /// Écran affiché (onglet, chat…), sans envoi.
  static void at(String name) => screen = name;

  static void backgrounded() {
    unawaited(
      _analytics?.log(
            'app_backgrounded',
            properties: <String, dynamic>{'screen': screen},
          ) ??
          Future<void>.value(),
    );
  }

  /// Événement unique par installation (1er message, temps offert épuisé…).
  static void once(String eventName) {
    unawaited(
      _analytics?.log(eventName, idempotencyKey: eventName) ??
          Future<void>.value(),
    );
  }

  static void log(String eventName, [Map<String, dynamic>? properties]) {
    unawaited(
      _analytics?.log(
            eventName,
            properties: properties ?? const <String, dynamic>{},
          ) ??
          Future<void>.value(),
    );
  }

  /// Fin du temps offert : l'offre s'affiche dans le chat, sauf en détresse
  /// (aucune offre). Étapes de l'entonnoir d'Auryel Control (06/11/2026).
  static void freeTimeEnded({required bool distress}) {
    once('free_time_ended');
    once('free_consultation_used');
    if (!distress) log('paywall_viewed', {'source': 'fin_temps_offert'});
  }

  /// Tests uniquement.
  static void resetForTest() {
    _analytics = null;
    screen = 'demarrage';
    _stepsSent.clear();
  }
}
