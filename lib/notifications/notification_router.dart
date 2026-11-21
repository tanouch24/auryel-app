import '../widgets/main_nav_scope.dart';
import 'notification_payload.dart';

/// Destination produit d'une notification : un onglet de [MainNavShell].
/// JAMAIS un nouvel onglet, JAMAIS la Boutique.
class NotificationRoute {
  const NotificationRoute({
    required this.tabIndex,
    this.requiresAuth = false,
    this.advisorId,
  });

  /// Index d'onglet cible (`kTab*` de `main_nav_scope.dart`).
  final int tabIndex;

  /// `true` si la destination n'a de sens que connecté (ex. Consultation).
  /// Utilisateur non connecté -> la destination est différée puis rejouée
  /// après authentification (cf. `MainNavShell`), jamais forcée.
  final bool requiresAuth;

  /// Canonical guide key carried by Personal Guidance notifications.
  final String? advisorId;

  @override
  bool operator ==(Object other) =>
      other is NotificationRoute &&
      other.tabIndex == tabIndex &&
      other.requiresAuth == requiresAuth &&
      other.advisorId == advisorId;

  @override
  int get hashCode => Object.hash(tabIndex, requiresAuth, advisorId);

  @override
  String toString() =>
      'NotificationRoute(tab: $tabIndex, requiresAuth: $requiresAuth, '
      'advisorId: $advisorId)';
}

/// Traduit un [NotificationType] en onglet. Table figée V1 :
///
///   daily_thought       -> Mon jour       (2, horoscope + mot du jour ; 18/11/2026)
///   moon_phase          -> Accueil        (0)
///   daily_meditation    -> Bien-être      (1, le lecteur reste une route interne)
///   weekly_sleep        -> Bien-être      (1)
///   personal_guidance   -> Consultation   (2, requiresAuth)
///   wellbeing_daily     -> Bien-être      (1)
///   ebook_monthly       -> Bien-être      (1)
///   premium_offer       -> page Premium   (gérée par MainNavShell)
///   share_thought       -> Accueil        (0) + feuille de partage de la
///                                         pensée du jour (MainNavShell)
///   inconnu             -> null           (aucune navigation)
class NotificationRouter {
  const NotificationRouter();

  NotificationRoute? routeFor(NotificationType type) {
    switch (type) {
      // Notification du matin (18/11/2026, Nathanyel) : horoscope et mot du
      // jour, on les retrouve dans l'onglet « Mon jour ».
      case NotificationType.dailyThought:
        return const NotificationRoute(tabIndex: kTabMonJour);
      // Lune : l'accueil s'ouvre sur la carte « Ton ciel du jour ».
      case NotificationType.moonPhase:
        return const NotificationRoute(tabIndex: kTabHome);
      // Partage de la pensée : l'accueil, puis la feuille de partage ouverte
      // par MainNavShell (sauf en détresse).
      case NotificationType.shareThought:
        return const NotificationRoute(tabIndex: kTabHome);
      case NotificationType.dailyMeditation:
      case NotificationType.weeklySleep:
      case NotificationType.wellbeingDaily:
      case NotificationType.wellbeingSession:
        return const NotificationRoute(tabIndex: kTabBienEtre);
      case NotificationType.personalGuidance:
        return const NotificationRoute(
          tabIndex: kTabConsultation,
          requiresAuth: true,
        );
      case NotificationType.ebookMonthly:
        return const NotificationRoute(tabIndex: kTabBienEtre);
      // Expérience du jour : l'Explorer, où elle porte « Aujourd'hui ».
      case NotificationType.dailyExplorer:
      case NotificationType.avisGratuit:
        return const NotificationRoute(tabIndex: kTabExplorer);
      // Offre Premium : ouverte en page dédiée par MainNavShell, pas un onglet.
      // Offre Premium : ouverte en page dédiée par MainNavShell, pas un onglet.
      // Résultat du tirage web : ouvert par MainNavShell.
      case NotificationType.premiumOffer:
      case NotificationType.giftQuestion:
      case NotificationType.giftWheel:
      case NotificationType.resultatWeb:
      case NotificationType.unknown:
        return null;
    }
  }

  NotificationRoute? routeForPayload(NotificationPayload payload) {
    final route = routeFor(payload.type);
    if (route == null || payload.type != NotificationType.personalGuidance) {
      return route;
    }
    final advisor = payload.advisor?.trim().toLowerCase();
    return NotificationRoute(
      tabIndex: route.tabIndex,
      requiresAuth: route.requiresAuth,
      advisorId: advisor == null || advisor.isEmpty ? null : advisor,
    );
  }
}
