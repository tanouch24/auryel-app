/// Heure de Paris sans base de fuseaux : UTC+1, et UTC+2 du dernier dimanche
/// de mars (01:00 UTC) au dernier dimanche d'octobre (01:00 UTC), règle
/// européenne. Le résultat est un `DateTime` « mural » (champs = heure de
/// Paris), à n'utiliser que pour l'affichage / la salutation.
DateTime parisTime(DateTime instant) {
  final utc = instant.toUtc();
  final dstStart = _lastSundayUtc(utc.year, 3);
  final dstEnd = _lastSundayUtc(utc.year, 10);
  final summer = !utc.isBefore(dstStart) && utc.isBefore(dstEnd);
  final local = utc.add(Duration(hours: summer ? 2 : 1));
  return DateTime(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
    local.second,
  );
}

/// Dernier dimanche du mois, 01:00 UTC.
DateTime _lastSundayUtc(int year, int month) {
  final lastDay = DateTime.utc(year, month + 1, 0);
  final back = lastDay.weekday % 7; // dimanche = 7 -> 0
  return DateTime.utc(year, month, lastDay.day - back, 1);
}
