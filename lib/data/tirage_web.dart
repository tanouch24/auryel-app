// Arrivée depuis la page web des tirages (18/11/2026, Nathanyel).
//
// Lien en bio -> tirage sur la page web -> Google Play
// (`referrer=web%3D<code>`) -> au 1er lancement, l'appli lit le code, saute
// l'inscription habituelle (un seul écran : e-mail pré-rempli + mot de
// passe + accord) puis affiche le résultat en clair.
//
//   GET  /api/public/tirages-web/<code>/profil   -> {experience, prenom,
//        email, naissance}  (404 : déjà rattaché, expiré ou inconnu)
//   POST /api/app/tirages-web/<code>/rattacher   -> le résultat complet
//        (409 avis_deja_utilise : l'avis gratuit du compte est déjà pris)

import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';

final RegExp _codeWeb = RegExp(r'^w[a-z0-9]{20}$');

/// Code `web` du referrer Google Play (« web=<code> »), ou `null`.
String? webCodeFromReferrer(String? referrer) {
  var raw = referrer?.trim() ?? '';
  if (raw.isEmpty) return null;
  if (!raw.contains('=') && raw.contains('%')) {
    try {
      raw = Uri.decodeComponent(raw);
    } catch (_) {
      return null;
    }
  }
  try {
    final code = Uri.splitQueryString(raw)['web']?.trim().toLowerCase();
    return (code != null && _codeWeb.hasMatch(code)) ? code : null;
  } catch (_) {
    return null;
  }
}

/// Code copié sur la page web (iPhone, 18/11/2026) : retrouvé dans le texte
/// collé (code seul, lien ou phrase), ou `null`.
String? codeWebDepuisTexte(String? texte) {
  final m = RegExp(r'(?<![a-z0-9])w[a-z0-9]{20}(?![a-z0-9])')
      .firstMatch((texte ?? '').toLowerCase());
  return m?.group(0);
}

/// Code en attente (gardé jusqu'au rattachement au compte).
class TirageWebArrivee {
  TirageWebArrivee._();

  static const String cle = 'tirage_web_code';
  static String? code;
  static bool _lu = false;
  static Completer<void> _fini = Completer<void>();

  /// Lecture du referrer terminée (ou impossible).
  static bool get lu => _lu;

  static Future<void> charger() async {
    try {
      final p = await SharedPreferences.getInstance();
      code ??= p.getString(cle);
    } catch (_) {}
  }

  static Future<void> garder(String c) async {
    code = c;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(cle, c);
    } catch (_) {}
  }

  static Future<void> oublier() async {
    code = null;
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(cle);
    } catch (_) {}
  }

  static void terminer() {
    _lu = true;
    if (!_fini.isCompleted) _fini.complete();
  }

  /// Attend la lecture du referrer, jamais plus de [max].
  static Future<void> attendre({
    Duration max = const Duration(milliseconds: 2500),
  }) {
    if (_lu) return Future<void>.value();
    return _fini.future.timeout(max, onTimeout: () => _lu = true);
  }

  /// Tests uniquement.
  static void reinitialiser() {
    code = null;
    _lu = false;
    _fini = Completer<void>();
  }
}

class ProfilTirageWeb {
  const ProfilTirageWeb({
    required this.experience,
    required this.prenom,
    required this.email,
    this.naissance,
  });

  final String experience;
  final String prenom;
  final String email;
  final DateTime? naissance;
}

/// Le tirage web ne peut pas être repris (avis gratuit déjà pris).
class AvisDejaUtilise implements Exception {
  const AvisDejaUtilise();
}

class TirageWebApi {
  TirageWebApi({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  Future<ProfilTirageWeb?> profil(String code) async {
    try {
      final j = await _client.getJson(
        '/api/public/tirages-web/${Uri.encodeComponent(code)}/profil',
      );
      final prenom = (j['prenom'] ?? '').toString();
      final email = (j['email'] ?? '').toString();
      if (prenom.isEmpty || email.isEmpty) return null;
      return ProfilTirageWeb(
        experience: (j['experience'] ?? '').toString(),
        prenom: prenom,
        email: email,
        naissance: DateTime.tryParse((j['naissance'] ?? '').toString()),
      );
    } catch (_) {
      return null;
    }
  }

  /// Résultat complet, rattaché au compte connecté. Lève
  /// [AvisDejaUtilise] (409) ; `null` sur toute autre erreur.
  Future<Map<String, dynamic>?> rattacher({
    required String bearer,
    required String code,
  }) async {
    try {
      return await _client.postJson(
        '/api/app/tirages-web/${Uri.encodeComponent(code)}/rattacher',
        const {},
        bearer: bearer,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 409) throw const AvisDejaUtilise();
      return null;
    } catch (_) {
      return null;
    }
  }
}
