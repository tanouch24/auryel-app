/// Signaux courts collectés avant l'attribution du guide.
/// Ce modèle décrit des préférences déclarées, pas un diagnostic.
class AuryelProfileSignals {
  const AuryelProfileSignals({this.primaryNeed, this.tonePreference});

  final String? primaryNeed;
  final String? tonePreference;

  bool get isComplete =>
      primaryNeed != null &&
      primaryNeed!.isNotEmpty &&
      tonePreference != null &&
      tonePreference!.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'primaryNeed': primaryNeed,
    'tonePreference': tonePreference,
  };

  factory AuryelProfileSignals.fromJson(Map<String, dynamic> json) =>
      AuryelProfileSignals(
        primaryNeed: json['primaryNeed'] as String?,
        tonePreference: json['tonePreference'] as String?,
      );

  AuryelProfileSignals copyWith({
    String? primaryNeed,
    String? tonePreference,
  }) => AuryelProfileSignals(
    primaryNeed: primaryNeed ?? this.primaryNeed,
    tonePreference: tonePreference ?? this.tonePreference,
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
