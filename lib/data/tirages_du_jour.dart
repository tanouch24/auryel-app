import 'package:shared_preferences/shared_preferences.dart';

/// Tirages gratuits déjà faits aujourd'hui sur ce téléphone (18/11/2026) :
/// une fois fait, un tirage quitte l'onglet Tirages et revient le lendemain.
/// Le serveur reste maître de ce qui se paie ; ceci ne règle que l'affichage.
class TiragesDuJour {
  TiragesDuJour._();

  static const carteDuJour = 'carte_du_jour';
  static const compatSignes = 'compat_signes';
  static const chiffreMystere = 'chiffre_mystere';

  static String _jour(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String _cle(String tirage) => 'tirage_fait_$tirage';

  /// Vrai si [tirage] a déjà été fait aujourd'hui.
  static Future<bool> fait(String tirage, {DateTime? now}) async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_cle(tirage)) == _jour(now ?? DateTime.now());
  }

  /// Note que [tirage] a été fait aujourd'hui.
  static Future<void> marquer(String tirage, {DateTime? now}) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_cle(tirage), _jour(now ?? DateTime.now()));
  }
}
