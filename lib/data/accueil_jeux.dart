// Réponses des jeux d'accueil (16/11/2026, demande de Nathanyel) : gardées
// sur le téléphone puis jointes UNE fois au 1er message envoyé au guide, pour
// qu'il reprenne la personne, le nombre, la carte et le thème. Le serveur
// vérifie chaque champ (liste fermée, prénom court) et n'injecte que son
// propre texte.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'mentalisme_amour.dart';

class AccueilJeux {
  const AccueilJeux({
    this.sexe,
    this.tranche,
    this.prenom,
    this.prenomTrouve = false,
    this.nombre,
    this.carte,
    this.theme,
    this.parcours,
    this.amour,
    this.portrait,
    this.lecture,
  });

  /// Réponses du parcours « Je cherche l'amour » (17/11/2026).
  factory AccueilJeux.amour({
    ChoixAmour? choix,
    Map<String, String>? portrait,
    int? nombre,
    String? carte,
    String? theme,
    String? lecture,
  }) => AccueilJeux(
    parcours: 'amour',
    amour: choix?.cles,
    portrait: portrait,
    nombre: nombre,
    carte: carte,
    theme: theme,
    lecture: lecture,
  );

  static Future<void> garderAmour({
    ChoixAmour? choix,
    Map<String, String>? portrait,
    int? nombre,
    String? carte,
    String? theme,
  }) => AccueilJeuxStore.garder(
    AccueilJeux.amour(
      choix: choix,
      portrait: portrait,
      nombre: nombre,
      carte: carte,
      theme: theme,
    ),
  );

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

  /// Raison donnée à l'arrivée : manque, couple, amour ou avenir.
  final String? parcours;

  /// Mentalisme amoureux : {attirance, q2, q3, q4} (clés de listes fermées).
  final Map<String, String>? amour;

  /// Portrait décrit : {sexe, age, detail} (clés de listes fermées).
  final Map<String, String>? portrait;

  /// Lecture commencée avant le compte (identifiant serveur) : le guide
  /// reprend son début mot pour mot dans la 1re réponse.
  final String? lecture;

  bool get vide =>
      sexe == null &&
      prenom == null &&
      nombre == null &&
      carte == null &&
      theme == null &&
      parcours == null;

  Map<String, Object> toJson() => {
    'sexe': ?sexe,
    'tranche': ?tranche,
    'prenom': ?prenom,
    if (prenom != null) 'prenom_trouve': prenomTrouve,
    'nombre': ?nombre,
    'carte': ?carte,
    'theme': ?theme,
    'parcours': ?parcours,
    'amour': ?amour,
    'portrait': ?portrait,
    'lecture': ?lecture,
  };
}

/// Lecture SANS attente au moment d'envoyer un message (aucun retard sur
/// l'envoi) : les réponses vivent en mémoire, chargées au démarrage par
/// [charger] et écrites par [garder] ; le disque garde la copie.
class AccueilJeuxStore {
  static const String cle = 'onboarding_accueil_v1';
  static const String cleEnvoye = 'onboarding_accueil_envoye_v1';
  static const Duration validite = Duration(days: 7);

  static Map<String, Object?>? _enAttente;
  static DateTime? _le;

  static Future<void> garder(AccueilJeux a) async {
    if (a.vide) return;
    _enAttente = Map<String, Object?>.from(a.toJson());
    _le = DateTime.now();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        cle,
        jsonEncode({...a.toJson(), 'le': _le!.toIso8601String()}),
      );
      await p.remove(cleEnvoye);
    } catch (_) {}
  }

  /// Au démarrage de l'appli (jeux faits avant une fermeture).
  static Future<void> charger() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool(cleEnvoye) ?? false) return;
      final brut = p.getString(cle);
      if (brut == null) return;
      final j = Map<String, Object?>.from(jsonDecode(brut) as Map);
      final le = DateTime.tryParse('${j.remove('le')}');
      if (le == null) return;
      _enAttente ??= j;
      _le ??= le;
    } catch (_) {}
  }

  /// Les réponses à joindre au prochain message, ou null (déjà envoyées,
  /// trop anciennes ou absentes).
  static Map<String, Object?>? aEnvoyer() {
    final j = _enAttente;
    final le = _le;
    if (j == null || le == null) return null;
    if (DateTime.now().difference(le) > validite) return null;
    return j;
  }

  /// La personne a vu le début de la lecture : le 1er message portera son
  /// identifiant (le guide reprend ce début et continue).
  static Future<void> ajouterLecture(String id) async {
    final j = _enAttente;
    if (j == null) return;
    j['lecture'] = id;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        cle,
        jsonEncode({...j, 'le': (_le ?? DateTime.now()).toIso8601String()}),
      );
    } catch (_) {}
  }

  static Future<void> marquerEnvoye() async {
    _enAttente = null;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(cleEnvoye, true);
    } catch (_) {}
  }

  /// Tests uniquement.
  static void oublierPourTest() {
    _enAttente = null;
    _le = null;
  }
}
