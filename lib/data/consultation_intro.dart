import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/advisors_carousel.dart';
import 'personality_sketch.dart';

/// L'introduction de la toute première consultation est une présentation UI,
/// jamais un message envoyé au backend. Cette clé empêche sa recréation après
/// une fermeture/reprise, tout en séparant strictement les comptes.
class ConsultationIntroStore {
  ConsultationIntroStore({SharedPreferences? prefs}) : _injected = prefs;

  static const _prefix = 'auryel.consultation.intro.v1';
  final SharedPreferences? _injected;

  Future<SharedPreferences> get _prefs async =>
      _injected ?? await SharedPreferences.getInstance();

  String _key(String userId, String consultationId) =>
      '$_prefix.$userId.$consultationId';

  Future<bool> isInstalled({
    required String userId,
    required String consultationId,
  }) async {
    try {
      return (await _prefs).getBool(_key(userId, consultationId)) ?? false;
    } catch (_) {
      // En cas de stockage indisponible, ne pas rejouer une introduction en
      // boucle ni bloquer le chat.
      return true;
    }
  }

  Future<void> markInstalled({
    required String userId,
    required String consultationId,
  }) async {
    try {
      await (await _prefs).setBool(_key(userId, consultationId), true);
    } catch (_) {
      /* best effort */
    }
  }

  String _sketchKey(String userId) => '$_prefix.sketch.$userId';
  String _sketchThreadKey(String userId, String consultationId) =>
      '$_prefix.sketch_thread.$userId.$consultationId';

  /// L'esquisse de personnalité a-t-elle déjà été montrée à ce compte ?
  Future<bool> isSketchShown({required String userId}) async {
    try {
      return (await _prefs).getBool(_sketchKey(userId)) ?? false;
    } catch (_) {
      return true;
    }
  }

  Future<void> markSketchShown({required String userId}) async {
    try {
      await (await _prefs).setBool(_sketchKey(userId), true);
    } catch (_) {
      /* best effort */
    }
  }

  /// Le fil où l'esquisse a été faite la réaffiche à l'identique ensuite.
  Future<void> rememberSketchThread({
    required String userId,
    required String consultationId,
    required DateTime birthDate,
  }) async {
    try {
      await (await _prefs).setString(
        _sketchThreadKey(userId, consultationId),
        birthDate.toIso8601String(),
      );
    } catch (_) {
      /* best effort */
    }
  }

  Future<DateTime?> sketchBirthDateFor({
    required String userId,
    required String consultationId,
  }) async {
    try {
      final raw = (await _prefs).getString(
        _sketchThreadKey(userId, consultationId),
      );
      return raw == null ? null : DateTime.tryParse(raw);
    } catch (_) {
      return null;
    }
  }

  static String openingLine(AdvisorInfo advisor) {
    switch (advisor.guideKey) {
      case 'selena':
        return 'Je suis Séléna. Je t’écoute avec douceur, et je garderai le fil de ce que tu viens déposer ici.';
      case 'luna':
        return 'Je suis Luna. Nous pouvons avancer pas à pas, à ton rythme, dans Auryel.';
      case 'maia':
        return 'Je suis Maïa. Je serai là pour t’aider à retrouver ce qui compte vraiment pour toi.';
      case 'thea':
        return 'Je suis Théa. Nous allons regarder ensemble ce qui cherche aujourd’hui à bouger.';
      case 'cassandre':
        return 'Je suis Cassandre. Je t’accompagnerai avec attention, en laissant de la place à ce qui vient.';
      case 'myriam':
        return 'Je suis Myriam. Tu peux parler franchement : nous irons vers l’essentiel.';
      case 'orion':
        return 'Je suis Orion. Je serai là pour ouvrir les angles et garder une vue d’ensemble.';
      case 'ezra':
        return 'Je suis Ezra. Nous prendrons le temps de relier les signes qui se présentent à toi.';
      case 'kael':
        return 'Je suis Kaël. Je t’aiderai à transformer ce qui te traverse en prochain pas.';
      case 'raphael':
        return 'Je suis Raphaël. Je serai là pour t’accompagner avec confiance et simplicité.';
      default:
        return 'Je serai là pour t’accompagner et garder le fil de ton histoire dans Auryel.';
    }
  }

  static const explorerLine =
      'Tu pourras aussi explorer le Tarot, les rêves et d’autres expériences, puis revenir m’en parler.';
  static const questionLine = 'Qu’est-ce qui t’amène aujourd’hui ?';

  /// Après l'esquisse de personnalité (09/10/2026).
  static const sketchQuestionLine =
      'Est-ce que ça te correspond ? Tu veux ajouter quelque chose ?';

  /// Accueil du guide : présentation, esquisse de personnalité à partir de la
  /// date de naissance, puis « est-ce que ça te correspond ? ». Sans date
  /// connue : présentation, Explorer, puis « qu'est-ce qui t'amène ? ».
  static List<String> introLines(AdvisorInfo advisor, DateTime? birthDate) {
    if (birthDate == null) {
      return [openingLine(advisor), explorerLine, questionLine];
    }
    return [
      openingLine(advisor),
      personalitySketch(birthDate),
      sketchQuestionLine,
    ];
  }
}
