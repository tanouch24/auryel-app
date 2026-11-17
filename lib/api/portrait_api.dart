// Portrait de l'avis de recherche (17/11/2026). Demandé AVANT la création du
// compte : le serveur compte par installation (1 portrait réussi), par adresse
// et par jour, avec un plafond global et un interrupteur. Il ne reçoit que des
// clés de listes fermées et construit lui-même la description de l'image.
//
//   POST   /api/portrait                  {installation_id, sexe, age, detail, amour?}
//          -> 202 {id, statut: en_cours} | 200 {id, statut: pret, image_b64}
//          -> 429 {error: quota} | 503 {error: indisponible}
//   GET    /api/portrait/<id>?installation_id=…
//          -> {statut: en_cours | pret | echec, image_b64?}
//   POST   /api/portrait/<id>/signaler   {installation_id, raison}
//   DELETE /api/portrait/<id>?installation_id=…
//
// Aucune méthode ne lève : toute erreur devient un état « indisponible »,
// pour que le parcours continue toujours.

import 'dart:convert';
import 'dart:typed_data';

import '../data/portrait_amour.dart';
import 'api_client.dart';

enum PortraitStatut { enCours, pret, echec, quota, indisponible }

class PortraitEtat {
  const PortraitEtat(this.statut, {this.id, this.image});

  final PortraitStatut statut;
  final String? id;
  final Uint8List? image;

  bool get fini => statut != PortraitStatut.enCours;

  static PortraitEtat depuisJson(Map<String, dynamic> j) {
    final statut = switch (j['statut']) {
      'en_cours' => PortraitStatut.enCours,
      'pret' => PortraitStatut.pret,
      'echec' => PortraitStatut.echec,
      _ => PortraitStatut.indisponible,
    };
    Uint8List? image;
    final b64 = j['image_b64'];
    if (b64 is String && b64.isNotEmpty) {
      try {
        image = base64Decode(b64);
      } catch (_) {}
    }
    if (statut == PortraitStatut.pret && image == null) {
      return const PortraitEtat(PortraitStatut.echec);
    }
    final id = j['id'];
    return PortraitEtat(statut, id: id is String ? id : null, image: image);
  }
}

class PortraitApi {
  PortraitApi({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  Future<PortraitEtat> demander({
    required String installationId,
    required DemandePortrait demande,
  }) async {
    try {
      final j = await _client.postJson('/api/portrait', {
        'installation_id': installationId,
        ...demande.toJson(),
      });
      return PortraitEtat.depuisJson(j);
    } on ApiException catch (e) {
      return PortraitEtat(
        e.statusCode == 429
            ? PortraitStatut.quota
            : PortraitStatut.indisponible,
      );
    } catch (_) {
      return const PortraitEtat(PortraitStatut.indisponible);
    }
  }

  Future<PortraitEtat> etat({
    required String id,
    required String installationId,
  }) async {
    try {
      final j = await _client.getJson(
        '/api/portrait/${Uri.encodeComponent(id)}'
        '?installation_id=${Uri.encodeQueryComponent(installationId)}',
      );
      final e = PortraitEtat.depuisJson(j);
      return PortraitEtat(e.statut, id: id, image: e.image);
    } catch (_) {
      // Une erreur passagère ne tue pas l'attente : on réessaiera.
      return PortraitEtat(PortraitStatut.enCours, id: id);
    }
  }

  Future<bool> signaler({
    required String id,
    required String installationId,
    required String raison,
  }) async {
    try {
      await _client.postJson(
        '/api/portrait/${Uri.encodeComponent(id)}/signaler',
        {'installation_id': installationId, 'raison': raison},
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> supprimer({
    required String id,
    required String installationId,
  }) async {
    try {
      await _client.deleteJson(
        '/api/portrait/${Uri.encodeComponent(id)}'
        '?installation_id=${Uri.encodeQueryComponent(installationId)}',
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
