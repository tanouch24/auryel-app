// Réponses des jeux d'accueil (16/11/2026, demande de Nathanyel) : gardées
// sur le téléphone puis jointes UNE fois au 1er message envoyé au guide, pour
// qu'il reprenne la personne, le nombre, la carte et le thème. Le serveur
// vérifie chaque champ (liste fermée, prénom court) et n'injecte que son
// propre texte.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class AccueilJeux {
  const AccueilJeux({
    this.sexe,
    this.tranche,
    this.prenom,
    this.prenomTrouve = false,
    this.nombre,
    this.carte,
    this.theme,
  });

  /// 'homme' ou 'femme'.
  final String? sexe;

  /// Index de la tranche d'âge (0 à 6, 7 = « Je ne sais pas »).
  final int? tranche;
  final String? prenom;
  final bool prenomTrouve;
  final int? nombre;

  /// Clé de l'arcane (`la_mort`…).
  final String? carte;

  /// `theme_amour`, `theme_avenir` ou `theme_personne`.
  final String? theme;

  bool get vide =>
      sexe == null &&
      prenom == null &&
      nombre == null &&
      carte == null &&
      theme == null;

  Map<String, Object> toJson() => {
    'sexe': ?sexe,
    'tranche': ?tranche,
    'prenom': ?prenom,
    if (prenom != null) 'prenom_trouve': prenomTrouve,
    'nombre': ?nombre,
    'carte': ?carte,
    'theme': ?theme,
  };
}

class AccueilJeuxStore {
  static const String cle = 'onboarding_accueil_v1';
  static const String cleEnvoye = 'onboarding_accueil_envoye_v1';
  static const Duration validite = Duration(days: 7);

  static Future<void> garder(AccueilJeux a) async {
    if (a.vide) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        cle,
        jsonEncode({...a.toJson(), 'le': DateTime.now().toIso8601String()}),
      );
      await p.remove(cleEnvoye);
    } catch (_) {}
  }

  /// Les réponses à joindre au prochain message, ou null (déjà envoyées,
  /// trop anciennes ou absentes).
  static Future<Map<String, Object?>?> aEnvoyer() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool(cleEnvoye) ?? false) return null;
      final brut = p.getString(cle);
      if (brut == null) return null;
      final j = Map<String, Object?>.from(jsonDecode(brut) as Map);
      final le = DateTime.tryParse('${j.remove('le')}');
      if (le == null || DateTime.now().difference(le) > validite) return null;
      return j;
    } catch (_) {
      return null;
    }
  }

  static Future<void> marquerEnvoye() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(cleEnvoye, true);
    } catch (_) {}
  }
}
