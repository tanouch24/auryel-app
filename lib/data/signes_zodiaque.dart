/// Les 12 signes (mêmes slugs que le serveur, compat_signes.py).
class SigneZodiaque {
  const SigneZodiaque(this.slug, this.nom, this.dates);

  final String slug;
  final String nom;
  final String dates;
}

const List<SigneZodiaque> kSignesZodiaque = [
  SigneZodiaque('belier', 'Bélier', '21 mars – 20 avril'),
  SigneZodiaque('taureau', 'Taureau', '21 avril – 21 mai'),
  SigneZodiaque('gemeaux', 'Gémeaux', '22 mai – 21 juin'),
  SigneZodiaque('cancer', 'Cancer', '22 juin – 22 juillet'),
  SigneZodiaque('lion', 'Lion', '23 juillet – 22 août'),
  SigneZodiaque('vierge', 'Vierge', '23 août – 22 septembre'),
  SigneZodiaque('balance', 'Balance', '23 septembre – 22 octobre'),
  SigneZodiaque('scorpion', 'Scorpion', '23 octobre – 22 novembre'),
  SigneZodiaque('sagittaire', 'Sagittaire', '23 novembre – 21 décembre'),
  SigneZodiaque('capricorne', 'Capricorne', '22 décembre – 20 janvier'),
  SigneZodiaque('verseau', 'Verseau', '21 janvier – 19 février'),
  SigneZodiaque('poissons', 'Poissons', '20 février – 20 mars'),
];

/// « Lion », « Bélier » (nom affiché par le serveur) -> slug, ou `null`.
String? slugDuSigne(String? nom) {
  final n = (nom ?? '').trim().toLowerCase();
  if (n.isEmpty) return null;
  for (final s in kSignesZodiaque) {
    if (s.nom.toLowerCase() == n || s.slug == n) return s.slug;
  }
  return null;
}
