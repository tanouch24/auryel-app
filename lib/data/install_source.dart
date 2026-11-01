import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../analytics/first_party_analytics.dart';

/// Lit le « referrer » brut du Play Store (Android uniquement).
typedef InstallSourceReader = Future<String?> Function();

Future<String?> _playReferrer() async =>
    (await PlayInstallReferrer.installReferrer).installReferrer;

final RegExp _safeValue = RegExp(r'^[A-Za-z0-9._ -]{1,60}$');

/// `utm_source` / `utm_medium` / `utm_campaign` d'une chaîne de requête
/// (referrer Play ou adresse du web). Valeurs douteuses ignorées ; carte vide
/// si aucune source lisible.
Map<String, String> parseInstallSource(String? query) {
  var raw = query?.trim() ?? '';
  if (raw.startsWith('?')) raw = raw.substring(1);
  if (raw.isEmpty) return const <String, String>{};
  // Referrer resté encodé (« utm_source%3Dgoogle-play ») : décodé une fois.
  if (!raw.contains('=') && raw.contains('%')) {
    try {
      raw = Uri.decodeComponent(raw);
    } catch (_) {
      return const <String, String>{};
    }
  }
  final Map<String, String> params;
  try {
    params = Uri.splitQueryString(raw);
  } catch (_) {
    return const <String, String>{};
  }
  final out = <String, String>{};
  for (final key in const ['source', 'medium', 'campaign']) {
    final value = params['utm_$key']?.trim();
    if (value != null && _safeValue.hasMatch(value)) out[key] = value;
  }
  if (!out.containsKey('source')) {
    if (params.containsKey('wa')) return const {'source': 'whatsapp'};
    return const <String, String>{};
  }
  return out;
}

/// D'où vient l'utilisateur (Play Store, pub, site, partage) : lu au premier
/// lancement, envoyé UNE fois après connexion (`install_attributed`). iOS :
/// Apple ne transmet rien, seule la plateforme est envoyée.
class InstallSource {
  InstallSource._();

  static const String valueKey = 'install_source_v1';
  static const String sentKey = 'install_source_sent_v1';

  /// Note la source si elle ne l'est pas encore. [webQuery] : adresse du web.
  static Future<void> capture({
    String? webQuery,
    InstallSourceReader? reader,
    bool? isAndroid,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(valueKey) != null) return;
      String? query;
      if (kIsWeb || webQuery != null) {
        query = webQuery;
      } else if (isAndroid ?? Platform.isAndroid) {
        query = await (reader ?? _playReferrer)().timeout(timeout);
      }
      final parsed = parseInstallSource(query);
      // Web sans utm : on attend une visite suivante qui en aurait un.
      if (parsed.isEmpty && (kIsWeb || webQuery != null)) return;
      await prefs.setString(
        valueKey,
        Uri(queryParameters: parsed.isEmpty ? {'source': 'direct'} : parsed)
            .query,
      );
    } catch (_) {
      // Jamais bloquant.
    }
  }

  /// Envoie la source une seule fois par installation (compte connecté).
  static Future<void> sendOnce(FirstPartyAnalytics analytics) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(sentKey) ?? false) return;
      final stored = prefs.getString(valueKey);
      final props = stored == null
          ? const <String, String>{'source': 'direct'}
          : Uri.splitQueryString(stored);
      await prefs.setBool(sentKey, true);
      await analytics.log(
        'install_attributed',
        properties: props,
        idempotencyKey: 'install_attributed',
      );
    } catch (_) {
      // Jamais bloquant.
    }
  }
}
