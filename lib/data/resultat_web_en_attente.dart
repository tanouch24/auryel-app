// Résultat du tirage web en attente (18/11/2026, Nathanyel) : après la
// création du compte, une notification « Voir mon résultat » arrive ; le
// toucher ouvre ce résultat (avec « Partager »). Gardé sur le téléphone
// jusqu'à son ouverture : si l'appli est fermée avant, il s'ouvre au
// lancement suivant.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class ResultatWebEnAttente {
  ResultatWebEnAttente._();

  static const String cle = 'tirage_web_resultat';

  /// La notification a été envoyée pendant cette ouverture de l'appli : on
  /// attend que la personne la touche (pas d'ouverture automatique).
  static bool annonceCetteSession = false;

  static Future<void> garder(Map<String, dynamic> resultat) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(cle, jsonEncode(resultat));
    } catch (_) {}
  }

  static Future<bool> existe() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getString(cle) != null;
    } catch (_) {
      return false;
    }
  }

  /// Lit et efface le résultat (ouvert une seule fois).
  static Future<Map<String, dynamic>?> prendre() async {
    try {
      final p = await SharedPreferences.getInstance();
      final brut = p.getString(cle);
      await p.remove(cle);
      if (brut == null) return null;
      final r = jsonDecode(brut);
      return r is Map<String, dynamic> ? r : null;
    } catch (_) {
      return null;
    }
  }
}
