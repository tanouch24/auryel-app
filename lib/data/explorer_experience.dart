/// Catalogue commun des expériences Explorer.
///
/// Une entrée décrit uniquement la disponibilité produit et le routage. Les
/// expériences non implémentées restent explicitement `comingSoon` et ne
/// fabriquent aucun écran ou résultat fictif.
enum ExplorerExperienceAvailability { available, comingSoon, hidden }

class ExplorerExperience {
  const ExplorerExperience({
    required this.sourceType,
    required this.title,
    required this.subtitle,
    required this.availability,
  });

  final String sourceType;
  final String title;
  final String subtitle;
  final ExplorerExperienceAvailability availability;

  bool get isAvailable =>
      availability == ExplorerExperienceAvailability.available;
}

const List<ExplorerExperience> kExplorerExperiences = [
  ExplorerExperience(
    sourceType: 'tarot',
    title: 'Tarot',
    subtitle: 'Tirage de 3 cartes',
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
    availability: ExplorerExperienceAvailability.available,
  ),
  ExplorerExperience(
    sourceType: 'soulmate',
    title: 'Âme sœur',
    subtitle: 'Bientôt disponible',
    availability: ExplorerExperienceAvailability.comingSoon,
  ),
];
