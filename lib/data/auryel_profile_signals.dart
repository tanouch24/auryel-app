/// Signaux courts collectés avant l'attribution du guide.
/// Ce modèle décrit des préférences déclarées, pas un diagnostic.
class AuryelProfileSignals {
  const AuryelProfileSignals({
    this.primaryNeed,
    this.tonePreference,
    this.personInMind,
  });

  final String? primaryNeed;
  final String? tonePreference;

  /// Prénom facultatif (« une personne occupe tes pensées ? ») : transmis au
  /// serveur à la création du compte pour personnaliser la 1re réponse du
  /// guide. Ne participe pas à [isComplete].
  final String? personInMind;

  bool get isComplete =>
      primaryNeed != null &&
      primaryNeed!.isNotEmpty &&
      tonePreference != null &&
      tonePreference!.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'primaryNeed': primaryNeed,
    'tonePreference': tonePreference,
    if (personInMind != null) 'personInMind': personInMind,
  };

  factory AuryelProfileSignals.fromJson(Map<String, dynamic> json) =>
      AuryelProfileSignals(
        primaryNeed: json['primaryNeed'] as String?,
        tonePreference: json['tonePreference'] as String?,
        personInMind: json['personInMind'] as String?,
      );

  AuryelProfileSignals copyWith({
    String? primaryNeed,
    String? tonePreference,
    String? personInMind,
  }) => AuryelProfileSignals(
    primaryNeed: primaryNeed ?? this.primaryNeed,
    tonePreference: tonePreference ?? this.tonePreference,
    personInMind: personInMind ?? this.personInMind,
  );

  String get cautiousSummary {
    if (primaryNeed == 'comprendre' && tonePreference == 'douceur') {
      return 'Tu sembles chercher de la clarté dans un cadre doux.';
    }
    if (primaryNeed == 'decider' && tonePreference == 'franchise') {
      return 'Tu sembles vouloir avancer avec des repères francs.';
    }
    if (primaryNeed == 'etre_ecoute' && tonePreference == 'douceur') {
      return 'Tu sembles avoir besoin d’un espace doux pour être entendu.';
    }
    return 'Tu sembles chercher un accompagnement à ton rythme.';
  }
}
