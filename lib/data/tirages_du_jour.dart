import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'heure_paris.dart';

/// Tirages gratuits déjà faits aujourd'hui sur ce téléphone (18/11/2026) :
/// une fois fait, un tirage quitte l'onglet Tirages et revient le lendemain.
/// Le serveur reste maître de ce qui se paie ; ceci ne règle que l'affichage.
class TiragesDuJour {
  TiragesDuJour._();

  static const carteDuJour = 'carte_du_jour';
  static const compatSignes = 'compat_signes';
  static const chiffreMystere = 'chiffre_mystere';

  static String _jour(DateTime d) => jourParis(d);

  static String _cle(String tirage) => 'tirage_fait_$tirage';

  /// Change à chaque tirage du jour noté (carte du jour, Oui/Non…), d'où
  /// qu'il soit lancé : « Ton compte » écoute et se relit (B14, 02/12/2026).
  static final ValueNotifier<int> changements = ValueNotifier<int>(0);

  /// Prévient les écrans qu'un tirage du jour vient d'être fait.
  static void signaler() => changements.value++;

  /// Vrai si [tirage] a déjà été fait aujourd'hui.
  static Future<bool> fait(String tirage, {DateTime? now}) async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_cle(tirage)) == _jour(now ?? DateTime.now());
  }

  /// Note que [tirage] a été fait aujourd'hui.
  static Future<void> marquer(String tirage, {DateTime? now}) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_cle(tirage), _jour(now ?? DateTime.now()));
    signaler();
  }
}
