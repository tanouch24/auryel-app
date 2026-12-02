/// Heure de Paris, quel que soit le fuseau du téléphone (02/12/2026).
///
/// Le serveur compte les tirages du jour à l'heure de Paris : la carte du
/// jour, le Oui/Non et le passage à minuit suivent donc Paris, pas l'heure
/// du téléphone. Sans paquet de fuseaux : la France applique la règle
/// européenne (UTC+1 l'hiver, UTC+2 du dernier dimanche de mars 1 h UTC au
/// dernier dimanche d'octobre 1 h UTC).
library;

DateTime _dernierDimanche(int annee, int mois) {
  // Dernier jour du mois, puis recul jusqu'au dimanche.
  var d = DateTime.utc(annee, mois + 1, 0);
  while (d.weekday != DateTime.sunday) {
    d = d.subtract(const Duration(days: 1));
  }
  return d;
}

/// Décalage de Paris par rapport à UTC à l'instant [instant].
Duration decalageParis(DateTime instant) {
  final u = instant.toUtc();
  final debutEte = _dernierDimanche(u.year, 3).add(const Duration(hours: 1));
  final finEte = _dernierDimanche(u.year, 10).add(const Duration(hours: 1));
  final ete = !u.isBefore(debutEte) && u.isBefore(finEte);
  return Duration(hours: ete ? 2 : 1);
}

/// L'heure affichée à Paris à l'instant [instant] (par défaut maintenant).
/// Le résultat est un DateTime UTC dont les champs (année, mois, jour,
/// heure) sont ceux de l'horloge de Paris.
DateTime heureParis([DateTime? instant]) {
  final u = (instant ?? DateTime.now()).toUtc();
  return u.add(decalageParis(u));
}

/// La date du jour à Paris, au format AAAA-MM-JJ.
String jourParis([DateTime? instant]) {
  final d = heureParis(instant);
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

/// Durée restante avant le prochain minuit de Paris.
Duration avantMinuitParis([DateTime? instant]) {
  final p = heureParis(instant);
  final minuit = DateTime.utc(p.year, p.month, p.day + 1);
  return minuit.difference(p);
}
