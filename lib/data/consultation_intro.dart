import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/advisors_carousel.dart';
import 'paris_time.dart';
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

  String _introLinesKey(String userId, String consultationId) =>
      '$_prefix.lines.$userId.$consultationId';

  /// Texte exact de l'accueil d'un fil : rouvert plus tard, il reste
  /// identique (la salutation dépend de l'heure, la variante du compte).
  Future<void> rememberIntroLines({
    required String userId,
    required String consultationId,
    required List<String> lines,
  }) async {
    try {
      await (await _prefs).setStringList(
        _introLinesKey(userId, consultationId),
        lines,
      );
    } catch (_) {
      /* best effort */
    }
  }

  Future<List<String>?> introLinesFor({
    required String userId,
    required String consultationId,
  }) async {
    try {
      final v = (await _prefs).getStringList(
        _introLinesKey(userId, consultationId),
      );
      return (v == null || v.isEmpty) ? null : v;
    } catch (_) {
      return null;
    }
  }

  /// Ton propre à chaque guide, juste après « moi c'est … ».
  static String guideTone(AdvisorInfo advisor) {
    switch (advisor.guideKey) {
      case 'selena':
        return 'Prends ton temps, ici rien ne presse.';
      case 'luna':
        return 'On va avancer ensemble, à ton rythme.';
      case 'maia':
        return 'On va aller droit à ce qui compte vraiment pour toi.';
      case 'thea':
        return 'Regardons ensemble ce qui bouge pour toi.';
      case 'cassandre':
        return 'J’ai hâte de t’écouter.';
      case 'myriam':
        return 'Avec moi, on parle franchement et on va à l’essentiel.';
      case 'orion':
        return 'Je vais t’aider à prendre un peu de hauteur sur ta situation.';
      case 'ezra':
        return 'On va relier les signes qui se présentent à toi.';
      case 'kael':
        return 'On va transformer ce qui te traverse en prochain pas.';
      case 'raphael':
        return 'Tu peux me parler en toute confiance.';
      default:
        return 'On avance ensemble, à ton rythme.';
    }
  }

  /// 1re bulle : salutation selon l'heure de Paris, prénom, guide.
  ///   « Bonjour Léa, moi c'est Séléna. Prends ton temps, ici rien ne
  ///   presse. » — le soir « Bonsoir », la nuit « Tu ne dors pas, Léa ? ».
  static String greetingLine(
    AdvisorInfo advisor, {
    String? firstName,
    required DateTime now,
  }) {
    final name = firstName?.trim() ?? '';
    final hour = parisTime(now).hour;
    final tone = guideTone(advisor);
    if (hour >= 23 || hour < 5) {
      final who = name.isEmpty ? '' : ', $name';
      return 'Tu ne dors pas$who ? Moi c’est ${advisor.name}. $tone';
    }
    final hello = hour >= 18 ? 'Bonsoir' : 'Bonjour';
    final who = name.isEmpty ? '' : ' $name';
    return '$hello$who, moi c’est ${advisor.name}. $tone';
  }

  /// Guides féminins (accord de « Content » dans la reprise WhatsApp).
  static const Set<String> _femaleGuides = {
    'selena',
    'luna',
    'maia',
    'thea',
    'cassandre',
    'myriam',
  };

  /// 1re bulle quand le compte vient de WhatsApp : le guide reprend le fil.
  ///   « Bonjour Léa, c'est Séléna. Contente de te retrouver ici après
  ///   WhatsApp. »
  static String whatsappGreetingLine(
    AdvisorInfo advisor, {
    String? firstName,
    required DateTime now,
  }) {
    final name = firstName?.trim() ?? '';
    final hour = parisTime(now).hour;
    final happy = _femaleGuides.contains(advisor.guideKey)
        ? 'Contente'
        : 'Content';
    final tail = '$happy de te retrouver ici après WhatsApp.';
    if (hour >= 23 || hour < 5) {
      final who = name.isEmpty ? '' : ', $name';
      return 'Tu ne dors pas$who ? C’est ${advisor.name}. $tail';
    }
    final hello = hour >= 18 ? 'Bonsoir' : 'Bonjour';
    final who = name.isEmpty ? '' : ' $name';
    return '$hello$who, c’est ${advisor.name}. $tail';
  }

  /// 3e bulle WhatsApp : « Tu m'as parlé de l'amour : raconte-moi où tu en
  /// es. »
  /// 3e bulle quand le serveur résume le message WhatsApp :
  ///   « Sur WhatsApp, tu m'as écrit : « Mon chef me met la pression ».
  ///   Raconte-moi où tu en es. » Pas de point ajouté si le résumé finit
  ///   déjà par « . ! ? … », guillemet fermant compris (« … pression. »).
  static String whatsappSummaryLine(String summary) {
    final t = summary.trim();
    final ends = RegExp(r'[.!?…]\s*[»"”]?$').hasMatch(t);
    return '${ends ? t : '$t.'} Raconte-moi où tu en es.';
  }

  /// « Tu m'as parlé d'un doute : raconte-moi où tu en es. » ([phrase] porte
  /// déjà sa préposition, fournie par le serveur).
  static String whatsappThemePhraseLine(String phrase) =>
      'Tu m’as parlé ${phrase.trim()} : raconte-moi où tu en es.';

  static String whatsappThemeLine(String themeLabel) =>
      'Tu m’as parlé de ${themeLabel.trim()} : raconte-moi où tu en es.';

  /// 3e bulle : invitation concrète (mêmes thèmes que les amorces
  /// Amour / Travail / Argent / Famille sous le champ).
  static const invitationLine =
      'Dis-moi ce qui te prend le plus de place en ce moment : l’amour, le '
      'travail, l’argent, la famille, ou autre chose ?';

  /// Sans date de naissance : pas d'intuition, on demande ce qui amène.
  static const tellMeLine =
      'Raconte-moi ce qui t’amène : l’amour, le travail, l’argent, la '
      'famille, ou autre chose ?';

  /// Accueil du guide (refait le 19/10, une seule bulle le 22/10/2026) :
  /// salutation (heure de Paris) + prénom + guide, intuition liée au signe
  /// sur le moment présent, puis invitation concrète.
  /// Sans date de naissance : salutation + « Raconte-moi ce qui t'amène ».
  /// [seed] = identifiant du compte (variante stable), [gender] « f » / « m ».
  static List<String> introLines(
    AdvisorInfo advisor,
    DateTime? birthDate, {
    String? firstName,
    String? gender,
    String? seed,
    DateTime? now,
    bool fromWhatsapp = false,
    String? whatsappThemeLabel,
    String? whatsappSummary,
    String? whatsappThemePhrase,
  }) {
    final at = now ?? DateTime.now();
    final greeting = fromWhatsapp
        ? whatsappGreetingLine(advisor, firstName: firstName, now: at)
        : greetingLine(advisor, firstName: firstName, now: at);
    final theme = whatsappThemeLabel?.trim() ?? '';
    final summary = whatsappSummary?.trim() ?? '';
    final phrase = whatsappThemePhrase?.trim() ?? '';
    final ask = !fromWhatsapp
        ? null
        : summary.isNotEmpty
        ? whatsappSummaryLine(summary)
        : phrase.isNotEmpty
        ? whatsappThemePhraseLine(phrase)
        : theme.isNotEmpty
        ? whatsappThemeLine(theme)
        : null;
    // Une seule bulle (22/10/2026) : trois messages d'affilée à l'ouverture
    // faisaient « robot ». Les amorces sous la bulle donnent les réponses.
    if (birthDate == null) return ['$greeting ${ask ?? tellMeLine}'];
    var sketch = personalitySketch(birthDate, seed: seed, gender: gender);
    const doubt = ' Je me trompe ?';
    if (sketch.endsWith(doubt)) {
      sketch = sketch.substring(0, sketch.length - doubt.length);
    }
    return ['$greeting $sketch ${ask ?? invitationLine}'];
  }
}
