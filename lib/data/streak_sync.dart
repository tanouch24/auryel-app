import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/rewards_api.dart';
import 'daily_streak.dart';
import 'thought_widget_sync.dart';

/// Actions réelles qui valident la journée (liste figée côté serveur).
enum StreakAction {
  thought('thought'),
  tirage('tirage'),
  explorer('explorer'),
  sky('sky'),
  chat('chat');

  const StreakAction(this.wire);
  final String wire;
}

/// Ce que l'app affiche : série du serveur, ou repli local hors ligne.
@immutable
class StreakView {
  const StreakView({
    required this.current,
    required this.best,
    required this.activeToday,
    required this.fromServer,
  });

  final int current;
  final int best;
  final bool activeToday;
  final bool fromServer;

  static const empty = StreakView(
    current: 0,
    best: 0,
    activeToday: false,
    fromServer: false,
  );

  @override
  bool operator ==(Object other) =>
      other is StreakView &&
      other.current == current &&
      other.best == best &&
      other.activeToday == activeToday &&
      other.fromServer == fromServer;

  @override
  int get hashCode => Object.hash(current, best, activeToday, fromServer);
}

/// Série de jours UNIQUE (11/10/2026) : le serveur fait foi
/// (`GET /api/app/streak`, `POST /api/app/streak/action`). Le téléphone garde
/// la dernière valeur serveur et sa propre série en repli quand le réseau
/// manque. À la première synchro, la série locale de l'ancienne version est
/// envoyée une fois : le serveur garde la plus grande des deux.
class StreakSync {
  StreakSync._();

  static final StreakSync instance = StreakSync._();

  static const _kMerged = 'streak_srv_merged';
  static const _kCurrent = 'streak_srv_current';
  static const _kBest = 'streak_srv_best';
  static const _kLast = 'streak_srv_last';

  final ValueNotifier<StreakView> view = ValueNotifier(StreakView.empty);

  RewardsApi? _api;
  Future<String?> Function()? _token;
  DateTime Function() _clock = DateTime.now;
  String? _recordedDay;
  Future<StreakView>? _refreshing;

  /// `true` dès que le serveur a renvoyé son `today` : il compte alors les
  /// jours en Europe/Paris, et le téléphone suit SON jour (pas le jour local).
  bool _serverDays = false;

  /// Jour (AAAA-MM-JJ) à Europe/Paris pour un instant donné. Règle UE :
  /// heure d'été (+2) du dernier dimanche de mars au dernier dimanche
  /// d'octobre, à 01:00 UTC ; heure d'hiver (+1) sinon.
  static String parisDayKey(DateTime instant) {
    final utc = instant.toUtc();
    DateTime lastSunday(int month) {
      final last = DateTime.utc(utc.year, month + 1, 0, 1);
      return last.subtract(Duration(days: last.weekday % 7));
    }

    final summer = !utc.isBefore(lastSunday(3)) && utc.isBefore(lastSunday(10));
    final paris = utc.add(Duration(hours: summer ? 2 : 1));
    return DailyStreak.dayKey(DateTime(paris.year, paris.month, paris.day));
  }

  /// Jour qui compte : celui du serveur (Paris) s'il l'a donné, sinon le
  /// jour du téléphone (repli).
  String _currentDay(DateTime now) =>
      _serverDays ? parisDayKey(now) : DailyStreak.dayKey(now);

  void _learnServerDay(StreakStatus s) {
    if (s.today != null && s.today!.isNotEmpty) _serverDays = true;
  }

  void configure({
    required RewardsApi? api,
    required Future<String?> Function() token,
    DateTime Function()? clock,
  }) {
    _api = api;
    _token = token;
    if (clock != null) _clock = clock;
  }

  @visibleForTesting
  void resetForTest() {
    _api = null;
    _token = null;
    _clock = DateTime.now;
    _recordedDay = null;
    _refreshing = null;
    _serverDays = false;
    view.value = StreakView.empty;
  }

  /// Relit la série serveur (repli : dernière valeur connue ou série locale).
  Future<StreakView> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<StreakView> _refresh() async {
    final now = _clock();
    final token = await _bearer();
    if (token != null) {
      try {
        final s = await _api!.getStreak(token);
        _learnServerDay(s);
        final merged = await _isMerged();
        final local = merged ? 0 : await DailyStreak.current(now: now);
        // Avant la reprise, on n'affiche jamais moins que la série locale.
        final shown = math.max(s.current, local);
        await _cache(s);
        return _publish(
          StreakView(
            current: shown,
            best: math.max(s.best, shown),
            activeToday: s.activeToday,
            fromServer: true,
          ),
        );
      } catch (_) {}
    }
    return _publish(await _fallback(now));
  }

  /// Enregistre une action réelle du jour. Un seul envoi par jour suffit
  /// (le serveur est idempotent) ; jamais bloquant pour l'écran appelant.
  Future<StreakView> record(StreakAction action) async {
    final now = _clock();
    final today = _currentDay(now);
    final localBefore = await DailyStreak.current(now: now);
    final local = await DailyStreak.recordToday(now: now);
    if (_recordedDay == today && view.value.fromServer) return view.value;
    final token = await _bearer();
    if (token != null) {
      try {
        final merged = await _isMerged();
        final s = await _api!.recordStreakAction(
          token,
          action.wire,
          // Série de l'ancienne version (comptée sur les ouvertures), avant
          // l'action de ce jour : le serveur la reprend une seule fois.
          localStreak: merged ? null : (localBefore > 0 ? local : null),
          localLastDay: merged || localBefore <= 0 ? null : today,
        );
        _learnServerDay(s);
        await _setMerged();
        await _cache(s);
        // Clé « un envoi par jour » : le jour du serveur s'il l'a donné.
        _recordedDay = (s.today?.isNotEmpty ?? false) ? s.today : today;
        return _publish(
          StreakView(
            current: s.current,
            best: s.best,
            activeToday: s.activeToday,
            fromServer: true,
          ),
        );
      } catch (_) {}
    }
    final fb = await _fallback(now);
    return _publish(
      StreakView(
        current: math.max(fb.current, local),
        best: math.max(fb.best, local),
        activeToday: true,
        fromServer: false,
      ),
    );
  }

  /// Oublie la série serveur en cache (déconnexion / changement de compte).
  Future<void> clearAccountCache() async {
    _recordedDay = null;
    view.value = StreakView.empty;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kCurrent);
      await prefs.remove(_kBest);
      await prefs.remove(_kLast);
    } catch (_) {}
  }

  Future<String?> _bearer() async {
    if (_api == null || _token == null) return null;
    try {
      final t = await _token!();
      return (t == null || t.isEmpty) ? null : t;
    } catch (_) {
      return null;
    }
  }

  Future<StreakView> _fallback(DateTime now) async {
    final local = await DailyStreak.current(now: now);
    final localLast = await DailyStreak.lastDay();
    var cached = 0;
    var best = 0;
    var cachedToday = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString(_kLast);
      best = prefs.getInt(_kBest) ?? 0;
      // Cache serveur : comparé au jour du serveur (repli : jour local).
      final today = _currentDay(now);
      final parts = today.split('-').map(int.parse).toList();
      final yesterday = DailyStreak.dayKey(
        DateTime(parts[0], parts[1], parts[2] - 1),
      );
      if (last == today || last == yesterday) {
        cached = prefs.getInt(_kCurrent) ?? 0;
        cachedToday = last == today;
      }
    } catch (_) {}
    final current = math.max(cached, local);
    return StreakView(
      current: current,
      // Le record déjà connu dans cette session ne recule jamais.
      best: math.max(math.max(best, view.value.best), current),
      activeToday: cachedToday || localLast == DailyStreak.dayKey(now),
      fromServer: false,
    );
  }

  StreakView _publish(StreakView v) {
    view.value = v;
    unawaited(ThoughtWidgetSync.refreshStreak(v.current));
    return v;
  }

  Future<bool> _isMerged() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_kMerged) ?? false;
    } catch (_) {
      return true; // sans stockage, jamais de reprise hasardeuse
    }
  }

  Future<void> _setMerged() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kMerged, true);
    } catch (_) {}
  }

  Future<void> _cache(StreakStatus s) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kCurrent, s.current);
      await prefs.setInt(_kBest, s.best);
      final last = s.lastActiveDate;
      if (last != null) {
        await prefs.setString(_kLast, last);
      } else {
        await prefs.remove(_kLast);
      }
    } catch (_) {}
  }
}
