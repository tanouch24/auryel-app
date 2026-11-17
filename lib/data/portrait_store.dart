// Portrait gardé sur le téléphone (17/11/2026) : l'affiche se repartage sans
// nouvelle génération, et la discussion peut la reproposer après la 1re
// réponse du guide. « Supprimer mon portrait » efface tout ici et côté
// serveur.

import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'portrait_amour.dart';

class PortraitGarde {
  const PortraitGarde({
    required this.fiche,
    this.id,
    this.image,
    this.enAttente = false,
  });

  final String? id;
  final Uint8List? image;

  /// Tableau de signalement, accord et numéro de dossier de l'affiche.
  final FicheAvis fiche;

  /// Génération lancée mais pas finie dans les 45 s : à reprendre plus tard.
  final bool enAttente;

  Map<String, Object> toJson() => {
    'id': ?id,
    if (image != null) 'image_b64': base64Encode(image!),
    'fiche': fiche.toJson(),
    'en_attente': enAttente,
  };

  static PortraitGarde? depuisJson(Map<String, dynamic> j) {
    final fiche = FicheAvis.depuisJson(j['fiche']);
    if (fiche == null) return null;
    Uint8List? image;
    final b64 = j['image_b64'];
    if (b64 is String) {
      try {
        image = base64Decode(b64);
      } catch (_) {}
    }
    final id = j['id'];
    return PortraitGarde(
      id: id is String ? id : null,
      image: image,
      fiche: fiche,
      enAttente: j['en_attente'] == true,
    );
  }
}

class PortraitStore {
  static const String cle = 'avis_de_recherche_v1';

  static Future<void> garder(PortraitGarde p) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(cle, jsonEncode(p.toJson()));
    } catch (_) {}
  }

  static Future<PortraitGarde?> lire() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final brut = prefs.getString(cle);
      if (brut == null) return null;
      return PortraitGarde.depuisJson(
        Map<String, dynamic>.from(jsonDecode(brut) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> effacer() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(cle);
    } catch (_) {}
  }
}
