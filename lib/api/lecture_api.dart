// Lecture commencée avant le compte (17/11/2026, idée de Nathanyel validée
// avec ChatGPT et DeepSeek). Dès que la carte est tirée, le serveur prépare
// la 1re lecture du guide ; l'écran du guide en affiche le début, puis la
// personne crée son espace pour recevoir la suite (1re des 3 réponses
// offertes). Aucun texte libre : guide et question viennent de listes fermées.
//
//   POST /api/lecture-offerte  {installation_id, guide, question, accueil}
//        -> 202 {id, statut: en_cours} | 200 {id, statut: pret, debut}
//        -> 429 {error: quota} | 503 {error: indisponible}
//   GET  /api/lecture-offerte/<id>?installation_id=…
//        -> {statut: en_cours | pret | echec, debut?}
//
// Aucune méthode ne lève : toute erreur devient « indisponible », et l'écran
// du guide reprend alors ses questions habituelles.

import 'dart:async';

import 'api_client.dart';

enum LectureStatut { enCours, pret, echec, indisponible }

class LectureEtat {
  const LectureEtat(this.statut, {this.id, this.debut});

  final LectureStatut statut;
  final String? id;

  /// Les 2 à 3 premières phrases de la lecture du guide.
  final String? debut;

  bool get fini => statut != LectureStatut.enCours;

  static LectureEtat depuisJson(Map<String, dynamic> j) {
    final statut = switch (j['statut']) {
      'en_cours' => LectureStatut.enCours,
      'pret' => LectureStatut.pret,
      'echec' => LectureStatut.echec,
      _ => LectureStatut.indisponible,
    };
    final debut = j['debut'];
    final id = j['id'];
    if (statut == LectureStatut.pret &&
        (debut is! String || debut.trim().isEmpty)) {
      return const LectureEtat(LectureStatut.echec);
    }
    return LectureEtat(
      statut,
      id: id is String ? id : null,
      debut: debut is String ? debut.trim() : null,
    );
  }
}

class LectureApi {
  LectureApi({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  Future<LectureEtat> demander({
    required String installationId,
    required String guide,
    required Map<String, Object?> accueil,
    String question = 'prochaine_rencontre',
  }) async {
    try {
      final j = await _client.postJson('/api/lecture-offerte', {
        'installation_id': installationId,
        'guide': guide,
        'question': question,
        'accueil': accueil,
      });
      return LectureEtat.depuisJson(j);
    } catch (_) {
      return const LectureEtat(LectureStatut.indisponible);
    }
  }

  Future<LectureEtat> etat({
    required String id,
    required String installationId,
  }) async {
    try {
      final j = await _client.getJson(
        '/api/lecture-offerte/${Uri.encodeComponent(id)}'
        '?installation_id=${Uri.encodeQueryComponent(installationId)}',
      );
      final e = LectureEtat.depuisJson(j);
      return LectureEtat(e.statut, id: id, debut: e.debut);
    } catch (_) {
      return LectureEtat(LectureStatut.enCours, id: id);
    }
  }
}

/// Suivi d'une lecture demandée par le parcours, lu par l'écran du guide.
/// `valeur` passe de enCours à pret (avec le début) ou à un échec.
class LectureSuivi {
  LectureSuivi({required this.coupure});

  /// « Mais ce que le 7 et La Papesse révèlent ensemble sur ta vie amoureuse
  /// va plus loin… » (calculée sur le téléphone, sans appel).
  final String coupure;

  LectureEtat _etat = const LectureEtat(LectureStatut.enCours);
  final List<void Function()> _ecoutes = [];

  LectureEtat get etat => _etat;

  void mettre(LectureEtat e) {
    _etat = e;
    for (final f in List.of(_ecoutes)) {
      f();
    }
  }

  void ecouter(void Function() f) => _ecoutes.add(f);
  void oublier(void Function() f) => _ecoutes.remove(f);

  /// Lance la demande puis interroge le serveur jusqu'à la réponse.
  static LectureSuivi lancer({
    required LectureApi api,
    required Future<String?> Function() installationId,
    required String guide,
    required Map<String, Object?> accueil,
    required String coupure,
    Duration intervalle = const Duration(milliseconds: 1500),
    Duration attenteMax = const Duration(seconds: 40),
  }) {
    final suivi = LectureSuivi(coupure: coupure);
    Future<void> boucle() async {
      final inst = await installationId();
      if (inst == null || inst.isEmpty) {
        suivi.mettre(const LectureEtat(LectureStatut.indisponible));
        return;
      }
      var e = await api.demander(
        installationId: inst,
        guide: guide,
        accueil: accueil,
      );
      final debut = DateTime.now();
      while (e.statut == LectureStatut.enCours && e.id != null) {
        if (DateTime.now().difference(debut) > attenteMax) {
          e = const LectureEtat(LectureStatut.indisponible);
          break;
        }
        await Future<void>.delayed(intervalle);
        e = await api.etat(id: e.id!, installationId: inst);
      }
      if (e.statut == LectureStatut.enCours) {
        e = const LectureEtat(LectureStatut.indisponible);
      }
      suivi.mettre(e);
    }

    unawaited(boucle());
    return suivi;
  }
}

/// Phrase de coupure : « Mais ce que le 7 et La Papesse révèlent ensemble
/// sur ta vie amoureuse va plus loin… ».
String coupureLecture({int? nombre, String? carte}) {
  if (nombre != null && carte != null) {
    return 'Mais ce que le $nombre et $carte révèlent ensemble sur ta vie amoureuse va plus loin…';
  }
  if (carte != null) {
    return 'Mais ce que $carte révèle sur ta vie amoureuse va plus loin…';
  }
  if (nombre != null) {
    return 'Mais ce que le $nombre révèle sur ta vie amoureuse va plus loin…';
  }
  return 'Mais ce que je vois pour ta vie amoureuse va plus loin…';
}
