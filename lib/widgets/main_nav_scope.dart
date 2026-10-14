import 'package:flutter/widgets.dart';

/// Index des destinations principales de [MainNavShell]. Navigation produit :
/// Accueil · Explorer · Consultation · Tarifs · Profil (Tarifs remplace
/// l'onglet Réveil le 14/10/2026 ; le Réveil s'ouvre depuis le Profil).
const int kTabHome = 0;
const int kTabExplorer = 1;
const int kTabConsultation = 2;
const int kTabTarifs = 3;
const int kTabProfil = 4;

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
