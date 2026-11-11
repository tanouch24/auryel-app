/// Phase de la lune calculée localement (approximation synodique, ±1 jour),
/// même formule que le serveur (11/10/2026).
const double _synodicDays = 29.530588853;
final DateTime _newMoonRef = DateTime.utc(2000, 1, 6, 18, 14);

/// 0 = nouvelle lune, 0,5 = pleine lune.
double moonFraction(DateTime now) {
  final days = now.toUtc().difference(_newMoonRef).inSeconds / 86400;
  return (days % _synodicDays) / _synodicDays;
}

/// Nom de la phase (11/11/2026 : plus d'émoticône, la lune est dessinée par
/// `LuneDessinee`).
String moonPhaseLabel(double f) {
  if (f < 0.03 || f >= 0.97) return 'Nouvelle lune';
  if (f < 0.22) return 'Premier croissant';
  if (f < 0.28) return 'Premier quartier';
  if (f < 0.47) return 'Lune gibbeuse croissante';
  if (f < 0.53) return 'Pleine lune';
  if (f < 0.72) return 'Lune gibbeuse décroissante';
  if (f < 0.78) return 'Dernier quartier';
  return 'Dernier croissant';
}
