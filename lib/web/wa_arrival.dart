import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import 'wa_code.dart';

/// Invitation lue depuis le lien d'accueil WhatsApp (`?wa=<code>`).
class WaInvite {
  const WaInvite({this.firstName, required this.guideKey, this.guideName});

  final String? firstName;
  final String guideKey;
  final String? guideName;

  static WaInvite? fromJson(Map<String, dynamic> json) {
    final key = json['guide_key']?.toString().trim().toLowerCase() ?? '';
    if (key.isEmpty) return null;
    String? s(String k) {
      final v = json[k]?.toString().trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    return WaInvite(
      firstName: s('first_name'),
      guideKey: key,
      guideName: s('guide_name'),
    );
  }
}

/// Le compte vient-il de WhatsApp ? (`GET /api/app/wa/context`)
class WaContext {
  const WaContext({
    required this.fromWhatsapp,
    this.guideKey,
    this.theme,
    this.themeLabel,
    this.firstName,
    this.whatsappSummary,
    this.themePhrase,
  });

  static const none = WaContext(fromWhatsapp: false);

  final bool fromWhatsapp;
  final String? guideKey;
  final String? theme;
  final String? themeLabel;
  final String? firstName;

  /// « Sur WhatsApp, tu m'as écrit : « … » » (vide -> `null`).
  final String? whatsappSummary;

  /// Thème déjà avec sa préposition : « de l'amour », « d'un doute ».
  final String? themePhrase;

  factory WaContext.fromJson(Map<String, dynamic> json) {
    String? s(String k) {
      final v = json[k]?.toString().trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    return WaContext(
      fromWhatsapp: json['from_whatsapp'] == true,
      guideKey: s('guide_key')?.toLowerCase(),
      theme: s('theme'),
      themeLabel: s('theme_label'),
      firstName: s('first_name'),
      whatsappSummary: s('whatsapp_summary'),
      themePhrase: s('theme_phrase'),
    );
  }
}

/// Routes de l'accueil WhatsApp.
///   GET /api/app/wa/<code>   (public)  -> {first_name, guide_key, guide_name}
///   GET /api/app/wa/context  (Bearer)  -> {from_whatsapp, guide_key, theme,
///                                          theme_label, first_name,
///                                          whatsapp_summary, theme_phrase}
class WaApi {
  WaApi(this._client);

  final ApiClient _client;

  /// Délai court : ces appels ne doivent jamais retarder l'accueil.
  static const Duration timeout = Duration(seconds: 4);

  /// `null` si le code est inconnu (404) ou invalide. Lève sur panne réseau.
  Future<WaInvite?> lookup(String code) async {
    if (parseWaCode(Uri(queryParameters: {'wa': code})) == null) return null;
    try {
      final json = await _client.getJson(
        '/api/app/wa/${Uri.encodeComponent(code)}',
        timeout: timeout,
      );
      return WaInvite.fromJson(json);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<WaContext> context(String bearer) async {
    final json = await _client.getJson(
      '/api/app/wa/context',
      bearer: bearer,
      timeout: timeout,
    );
    return WaContext.fromJson(json);
  }
}

/// État partagé de l'arrivée WhatsApp (configuré par `main`).
class WaArrival {
  WaArrival._();

  /// `null` dans les tests et tant que `main` ne l'a pas configuré.
  static WaApi? api;

  /// Web : arrivée par le bouton « Ouvrir dans Safari » (`?from=wa-safari`).
  static bool fromSafariButton = false;

  /// Inscription faite par le parcours WhatsApp raccourci pendant cette
  /// session : pas de page « Reçois tes messages » automatique (le guide le
  /// propose dans la discussion).
  static bool onboardedThisSession = false;

  /// Invitation résolue (guide imposé + prénom), `null` sinon.
  static final ValueNotifier<WaInvite?> invite = ValueNotifier<WaInvite?>(null);

  /// Résout le code d'arrivée ; 404 / erreur -> parcours normal.
  static Future<void> resolve(String code) async {
    final a = api;
    if (a == null) return;
    try {
      invite.value = await a.lookup(code);
    } catch (_) {
      invite.value = null;
    }
  }

  /// Contexte WhatsApp du compte connecté ; erreur -> [WaContext.none].
  static Future<WaContext> contextFor(String? bearer) async {
    final a = api;
    if (a == null || bearer == null || bearer.isEmpty) return WaContext.none;
    try {
      return await a.context(bearer).timeout(WaApi.timeout);
    } catch (_) {
      return WaContext.none;
    }
  }
}
