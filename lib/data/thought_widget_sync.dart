import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:home_widget/home_widget.dart';

import 'daily_streak.dart';
import 'daily_thought.dart';
import '../config/app_mode.dart';

/// Widget « Pensée du jour » (Android `ThoughtWidgetProvider`, iOS
/// WidgetKit `ThoughtWidget` via l'App Group [iosAppGroupId]) (11/10/2026) : phrase du jour, ciel du
/// jour (signe + horoscope), prénom du guide, phase de la lune et série de jours (celle du serveur, poussée par
/// `StreakSync` ; repli local sinon). Silencieux si le widget n'est pas posé
/// ou si la plateforme ne le gère pas (tests).
class ThoughtWidgetSync {
  static const String androidName = 'ThoughtWidgetProvider';
  static const String qualifiedAndroidName =
      'com.auryel.auryel.ThoughtWidgetProvider';

  /// Extension iOS (WidgetKit) : `kind` du widget et App Group partagé.
  static const String iOSName = 'ThoughtWidget';
  static const String iosAppGroupId = 'group.com.auryel.auryel';

  static String? _guide;
  static Future<void>? _appGroupReady;

  /// iOS seulement : déclare l'App Group partagé avec l'extension (sans
  /// effet sur Android, le web et les tests). Appelé au démarrage puis avant
  /// chaque écriture.
  static Future<void> ensureAppGroup() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return Future<void>.value();
    }
    return _appGroupReady ??= HomeWidget.setAppGroupId(iosAppGroupId)
        .then((_) {}, onError: (Object _) {});
  }

  static Future<void> _reload() =>
      HomeWidget.updateWidget(androidName: androidName, iOSName: iOSName);
  static int? _streak;

  /// Ligne « guide · N jours de suite » affichée sous la phrase.
  static String guideLine(String guide, int streak) =>
      streak >= 2 ? '$guide · $streak jours de suite' : guide;

  static Future<void> update(DailyThought thought, {String? guideName}) async {
    if (thought.phrase.isEmpty) return;
    try {
      await ensureAppGroup();
      final streak = _streak ?? await DailyStreak.current();
      final guide = (guideName == null || guideName.isEmpty)
          ? 'Auryel'
          : guideName;
      _guide = guide;
      await HomeWidget.saveWidgetData<String>('thought_text', thought.phrase);
      await HomeWidget.saveWidgetData<String>(
        'thought_guide',
        guideLine(guide, streak),
      );
      // 11/11/2026 : plus d'émoticône de lune sur le widget.
      await HomeWidget.saveWidgetData<String>('thought_moon', '');
      await _reload();
    } catch (_) {
      // Pas de widget / plateforme non gérée : aucune conséquence.
    }
  }

  /// Titre de la rubrique horoscope du widget.
  static String skyLabel(String? sign) {
    final s = sign?.trim() ?? '';
    return s.isEmpty
        ? 'TON CIEL DU JOUR'
        : 'TON CIEL DU JOUR · ${s.toUpperCase()}';
  }

  /// Horoscope du jour (chargé par la carte « Ton ciel du jour » de l'accueil).
  /// `sky_day` (AAAA-MM-JJ) date l'horoscope : le widget natif masque la
  /// rubrique ciel si ce n'est plus le jour même.
  static Future<void> updateSky({
    String? sign,
    String? horoscope,
    DateTime? now,
  }) async {
    final text = horoscope?.trim() ?? '';
    // iPhone : pas d'horoscope, même dans le widget (19/11/2026).
    if (text.isEmpty || !tirageVisible('horoscope')) return;
    try {
      await ensureAppGroup();
      await HomeWidget.saveWidgetData<String>('sky_label', skyLabel(sign));
      await HomeWidget.saveWidgetData<String>('sky_text', text);
      await HomeWidget.saveWidgetData<String>(
        'sky_day',
        DailyStreak.dayKey(now ?? DateTime.now()),
      );
      await _reload();
    } catch (_) {
      // Pas de widget / plateforme non gérée : aucune conséquence.
    }
  }

  /// Clés écrites pour le widget (effacées à la déconnexion).
  static const List<String> keys = <String>[
    'thought_text',
    'thought_guide',
    'thought_moon',
    'sky_label',
    'sky_text',
    'sky_day',
  ];

  /// Déconnexion / suppression du compte : plus rien du compte sur l'écran
  /// d'accueil (phrase, guide, ciel). Le widget retombe sur son texte par
  /// défaut.
  static Future<void> clear() async {
    _guide = null;
    _streak = null;
    try {
      await ensureAppGroup();
      for (final k in keys) {
        await HomeWidget.saveWidgetData<String>(k, null);
      }
      await _reload();
    } catch (_) {
      // Pas de widget / plateforme non gérée : aucune conséquence.
    }
  }

  /// Nouvelle valeur de série (serveur ou repli) : met à jour la ligne du
  /// guide si le widget a déjà reçu une pensée.
  static Future<void> refreshStreak(int streak) async {
    if (_streak == streak) return;
    _streak = streak;
    final guide = _guide;
    if (guide == null) return;
    try {
      await ensureAppGroup();
      await HomeWidget.saveWidgetData<String>(
        'thought_guide',
        guideLine(guide, streak),
      );
      await _reload();
    } catch (_) {}
  }
}
