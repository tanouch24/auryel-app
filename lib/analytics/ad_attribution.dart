import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Provenance publicitaire de la version web (30/10/2026) : paramètres du
/// lien de pub (`utm_*`, `fbclid`) gardés depuis l'arrivée jusqu'à
/// l'inscription, 28 jours au plus (fenêtre d'attribution Meta).
///
/// - Le nom de la campagne part dans NOS statistiques avec l'inscription
///   (`onboarding_completed`), pour compter les inscrits venus de la pub.
/// - `fbclid` n'est remis à Meta (cookie `_fbc`) qu'APRÈS l'accord à la
///   mesure publicitaire ; il ne part jamais dans nos statistiques.
/// Aucune donnée personnelle : seulement des noms de campagne.
class AdAttribution {
  const AdAttribution({
    this.source,
    this.medium,
    this.campaign,
    this.term,
    this.ad,
    this.fbclid,
    required this.capturedAt,
  });

  static const String storageKey = 'auryel_ad_attribution_v1';
  static const Duration lifetime = Duration(days: 28);
  static const int _maxLength = 120;

  final String? source;
  final String? medium;
  final String? campaign;
  final String? term;

  /// `utm_content` (renommé : nos statistiques refusent les clés `content`).
  final String? ad;
  final String? fbclid;
  final DateTime capturedAt;

  /// Paramètres de pub présents dans [uri], ou `null` s'il n'y en a aucun.
  static AdAttribution? fromUri(Uri uri, DateTime now) {
    final q = uri.queryParameters;
    String? v(String k) {
      final s = q[k]?.trim();
      if (s == null || s.isEmpty) return null;
      return s.length > _maxLength ? s.substring(0, _maxLength) : s;
    }

    final a = AdAttribution(
      source: v('utm_source'),
      medium: v('utm_medium'),
      campaign: v('utm_campaign'),
      term: v('utm_term'),
      ad: v('utm_content'),
      fbclid: _validFbclid(q['fbclid']?.trim()),
      capturedAt: now,
    );
    final empty = [
      a.source,
      a.medium,
      a.campaign,
      a.term,
      a.ad,
      a.fbclid,
    ].every((e) => e == null);
    return empty ? null : a;
  }

  /// Identifiant du clic Meta : lettres, chiffres, `_` et `-` seulement
  /// (sinon ignoré : il finit dans un cookie).
  static String? _validFbclid(String? raw) {
    if (raw == null) return null;
    return RegExp(r'^[A-Za-z0-9_-]{1,500}$').hasMatch(raw) ? raw : null;
  }

  /// Propriétés pour nos statistiques (jamais `fbclid`).
  Map<String, dynamic> get analyticsProperties => <String, dynamic>{
    'utm_source': ?source,
    'utm_medium': ?medium,
    'utm_campaign': ?campaign,
    'utm_term': ?term,
    'ad': ?ad,
    if (fbclid != null) 'meta_click': true,
  };

  Map<String, dynamic> toJson() => <String, dynamic>{
    'utm_source': ?source,
    'utm_medium': ?medium,
    'utm_campaign': ?campaign,
    'utm_term': ?term,
    'ad': ?ad,
    'fbclid': ?fbclid,
    'at': capturedAt.millisecondsSinceEpoch,
  };

  static AdAttribution? fromJson(Map<String, dynamic> j) {
    final at = j['at'];
    if (at is! int) return null;
    String? s(String k) => j[k] is String ? j[k] as String : null;
    return AdAttribution(
      source: s('utm_source'),
      medium: s('utm_medium'),
      campaign: s('utm_campaign'),
      term: s('utm_term'),
      ad: s('ad'),
      fbclid: _validFbclid(s('fbclid')),
      capturedAt: DateTime.fromMillisecondsSinceEpoch(at),
    );
  }

  /// À l'arrivée : un nouveau lien de pub remplace l'ancien (dernier clic).
  static Future<void> capture(Uri? uri, {DateTime? now}) async {
    if (uri == null) return;
    final found = fromUri(uri, now ?? DateTime.now());
    if (found == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(found.toJson()));
    } catch (_) {
      /* stockage indisponible : pas d'attribution */
    }
  }

  /// Provenance encore valable (moins de 28 jours), sinon `null`.
  static Future<AdAttribution?> load({DateTime? now}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null) return null;
      final a = fromJson(jsonDecode(raw) as Map<String, dynamic>);
      if (a == null) return null;
      if ((now ?? DateTime.now()).difference(a.capturedAt) > lifetime) {
        await prefs.remove(storageKey);
        return null;
      }
      return a;
    } catch (_) {
      return null;
    }
  }
}
