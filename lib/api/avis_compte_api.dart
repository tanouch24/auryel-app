// Avis de recherche depuis l'onglet Tirages (18/11/2026), compte connecté.
//
//   GET    /api/app/avis-de-recherche/statut
//          -> {actif, gratuit, is_premium, fait_aujourdhui, tirage_credits,
//              peut_creer}
//   POST   /api/app/avis-de-recherche  {sexe, age, detail}
//          -> 202 {id, statut: en_cours, paiement: gratuit|credit|premium}
//          -> 402 (tirage à acheter) | 429 (Premium : déjà fait aujourd'hui)
//          -> 503 (indisponible)
//   GET    /api/app/avis-de-recherche/<id>  -> {statut, image_b64?}
//   POST   /api/app/avis-de-recherche/<id>/signaler  {raison}
//   DELETE /api/app/avis-de-recherche/<id>
//
// Le premier avis du compte est gratuit ; ensuite 1 tirage (0,99 €) ou 1 par
// jour avec Premium. Le serveur rend ce qui a été payé si l'image échoue.

import '../data/portrait_amour.dart';
import 'api_client.dart';
import 'portrait_api.dart';

class AvisStatut {
  const AvisStatut({
    this.actif = false,
    this.gratuit = false,
    this.premium = false,
    this.faitAujourdhui = false,
    this.tirageCredits = 0,
    this.peutCreer = false,
  });

  final bool actif;
  final bool gratuit;
  final bool premium;
  final bool faitAujourdhui;
  final int tirageCredits;
  final bool peutCreer;

  factory AvisStatut.depuisJson(Map<String, dynamic> j) => AvisStatut(
    actif: j['actif'] == true,
    gratuit: j['gratuit'] == true,
    premium: j['is_premium'] == true,
    faitAujourdhui: j['fait_aujourdhui'] == true,
    tirageCredits: (j['tirage_credits'] as num?)?.toInt() ?? 0,
    peutCreer: j['peut_creer'] == true,
  );
}

/// Réponse à une demande d'avis.
enum AvisRefus { aucun, achatRequis, dejaFaitAujourdhui, indisponible }

class AvisDemande {
  const AvisDemande({required this.etat, this.refus = AvisRefus.aucun});

  final PortraitEtat etat;
  final AvisRefus refus;
}

class AvisCompteApi {
  AvisCompteApi({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  static const _base = '/api/app/avis-de-recherche';

  Future<AvisStatut?> statut({required String bearer}) async {
    try {
      return AvisStatut.depuisJson(
        await _client.getJson('$_base/statut', bearer: bearer),
      );
    } catch (_) {
      return null;
    }
  }

  Future<AvisDemande> creer({
    required String bearer,
    required DemandePortrait demande,
  }) async {
    try {
      final j = await _client.postJson(_base, demande.toJson(), bearer: bearer);
      return AvisDemande(etat: PortraitEtat.depuisJson(j));
    } on ApiException catch (e) {
      return AvisDemande(
        etat: const PortraitEtat(PortraitStatut.indisponible),
        refus: switch (e.statusCode) {
          402 => AvisRefus.achatRequis,
          429 => AvisRefus.dejaFaitAujourdhui,
          _ => AvisRefus.indisponible,
        },
      );
    } catch (_) {
      return const AvisDemande(
        etat: PortraitEtat(PortraitStatut.indisponible),
        refus: AvisRefus.indisponible,
      );
    }
  }

  Future<PortraitEtat> etat({
    required String bearer,
    required String id,
  }) async {
    try {
      final j = await _client.getJson(
        '$_base/${Uri.encodeComponent(id)}',
        bearer: bearer,
      );
      final e = PortraitEtat.depuisJson(j);
      return PortraitEtat(e.statut, id: id, image: e.image);
    } catch (_) {
      // Une erreur passagère ne tue pas l'attente : on réessaiera.
      return PortraitEtat(PortraitStatut.enCours, id: id);
    }
  }

  Future<bool> signaler({
    required String bearer,
    required String id,
    required String raison,
  }) async {
    try {
      await _client.postJson('$_base/${Uri.encodeComponent(id)}/signaler', {
        'raison': raison,
      }, bearer: bearer);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> supprimer({required String bearer, required String id}) async {
    try {
      await _client.deleteJson(
        '$_base/${Uri.encodeComponent(id)}',
        bearer: bearer,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
