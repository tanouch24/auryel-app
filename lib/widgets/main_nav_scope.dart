import 'package:flutter/widgets.dart';

/// Index des destinations principales de [MainNavShell]. Navigation produit
/// (18/11/2026, Nathanyel) : Accueil · Tirages · Mon jour (au centre) ·
/// Consultation · Tarifs. Le Profil n'est plus un onglet : il s'ouvre par
/// « Mon compte » (en-tête de l'Accueil et de Mon jour).
const int kTabHome = 0;
const int kTabExplorer = 1;
const int kTabMonJour = 2;
const int kTabConsultation = 3;
const int kTabTarifs = 4;

/// Alias de compatibilité : les anciens contenus restent dans le code et leurs
/// routes, mais ne redeviennent pas des destinations principales.
const int kTabBienEtre = kTabExplorer;
const int kTabTirage = kTabExplorer;
const int kTabBoutique = kTabExplorer;
const int kTabMeditation = kTabExplorer;

/// Permet à un écran (ex. l'Accueil, depuis « Tes missions du jour ») de
/// demander un changement d'onglet SANS reconstruire la barre de navigation, et
/// de connaître l'onglet actuellement visible (utile à l'onglet CONSULTATION
/// pour couper l'audio quand il n'est plus à l'écran — `IndexedStack` garde
/// tous les onglets montés).
class MainNavScope extends InheritedWidget {
  const MainNavScope({
    super.key,
    required this.goToTab,
    required this.currentIndex,
    required super.child,
  });

  final void Function(int index) goToTab;
  final int currentIndex;

  static MainNavScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MainNavScope>();

  @override
  bool updateShouldNotify(MainNavScope oldWidget) =>
      oldWidget.currentIndex != currentIndex;
}
