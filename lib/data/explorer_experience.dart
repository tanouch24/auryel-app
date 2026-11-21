/// Catalogue commun des expériences Explorer.
///
/// Une entrée décrit uniquement la disponibilité produit et le routage. Les
/// expériences non implémentées restent explicitement `comingSoon` et ne
/// fabriquent aucun écran ou résultat fictif.
library;

import '../config/app_mode.dart';

enum ExplorerExperienceAvailability { available, comingSoon, hidden }

class ExplorerExperience {
  const ExplorerExperience({
    required this.sourceType,
    required String title,
    required String subtitle,
    required this.availability,
    String? titleIphone,
    String? subtitleIphone,
  }) : _title = title,
       _subtitle = subtitle,
       _titleIphone = titleIphone,
       _subtitleIphone = subtitleIphone;

  final String sourceType;
  final String _title;
  final String _subtitle;
  final String? _titleIphone;
  final String? _subtitleIphone;
  final ExplorerExperienceAvailability availability;

  /// Sur iPhone (19/11/2026, règle Apple 4.3(b)) : noms de réflexion.
  String get title => modeReflexion ? (_titleIphone ?? _title) : _title;
  String get subtitle =>
      modeReflexion ? (_subtitleIphone ?? _subtitle) : _subtitle;

  bool get isAvailable =>
      availability == ExplorerExperienceAvailability.available;
}

const List<ExplorerExperience> kExplorerExperiences = [
  ExplorerExperience(
    sourceType: 'tarot',
    title: 'Tarot',
    subtitle: 'Tirage de 3 cartes',
    titleIphone: 'Réflexion',
    subtitleIphone: '3 cartes, 3 questions',
    availability: ExplorerExperienceAvailability.available,
  ),
  ExplorerExperience(
    sourceType: 'crystal_ball',
    title: 'Boule de cristal',
    subtitle: 'Une vision à éclairer',
    availability: ExplorerExperienceAvailability.available,
  ),
  ExplorerExperience(
    sourceType: 'coffee',
    title: 'Marc de café',
    subtitle: 'Les formes au fond de la tasse',
    availability: ExplorerExperienceAvailability.available,
  ),
  ExplorerExperience(
    sourceType: 'palm',
    title: 'Lecture de la main',
    subtitle: 'Les lignes de ta paume',
    availability: ExplorerExperienceAvailability.available,
  ),
  ExplorerExperience(
    sourceType: 'dreams',
    title: 'Rêves',
    subtitle: 'Les images de ta nuit',
    availability: ExplorerExperienceAvailability.available,
  ),
  ExplorerExperience(
    sourceType: 'compatibility',
    title: 'Compatibilité',
    subtitle: 'Lire une dynamique relationnelle',
    titleIphone: 'Relation',
    subtitleIphone: 'Besoins et attentes',
    availability: ExplorerExperienceAvailability.available,
  ),
  ExplorerExperience(
    sourceType: 'soulmate',
    title: 'Âme sœur',
    subtitle: 'Bientôt disponible',
    availability: ExplorerExperienceAvailability.comingSoon,
  ),
];
