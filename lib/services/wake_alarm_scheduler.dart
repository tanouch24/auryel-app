import 'dart:convert';

import '../data/content_repository.dart';
import '../data/wake_alarm_prefs.dart';
import '../data/wake_sound_catalog.dart';
import '../data/wake_video.dart';
import 'wake_alarm_channel.dart';

/// Programmation du Réveil Auryel, partagée par l'écran Réveil et l'étape
/// « Réveil en douceur » de l'onboarding (22/10/2026) : vidéo du jour
/// choisie, 31 jours de vidéos calculés pour le natif, réglage enregistré
/// puis alarme posée (ou annulée).
class WakeAlarmPlan {
  const WakeAlarmPlan({
    required this.snapshot,
    required this.video,
    required this.target,
    required this.scheduleJson,
  });

  /// Réglage complet (vidéo et date cible comprises) à enregistrer.
  final WakeAlarmSettings snapshot;
  final WakeVideo video;
  final DateTime target;
  final String scheduleJson;
}

class WakeAlarmScheduler {
  const WakeAlarmScheduler._();

  /// Prépare le réglage [next] : prochaine sonnerie, vidéo de ce jour-là et
  /// programme des 31 prochaines sonneries. N'écrit rien.
  static Future<WakeAlarmPlan> plan(
    WakeAlarmSettings next, {
    ContentRepository? repository,
    DateTime? now,
  }) async {
    final target = WakeScheduleDate.nextTarget(
      now ?? DateTime.now(),
      next.hour,
      next.minute,
      next.days,
    );
    final catalog = repository == null
        ? WakeVideoCatalog.active
        : await repository.wakeVideos();
    final resolved = catalog.isEmpty ? WakeVideoCatalog.active : catalog;
    final video = WakeVideoDailySelection.pick(resolved, target);
    final schedule = <Map<String, dynamic>>[];
    var cursor = target;
    for (var i = 0; i < 31; i++) {
      final scheduledVideo = WakeVideoDailySelection.pick(resolved, cursor);
      schedule.add({
        'id': scheduledVideo.id,
        'url': scheduledVideo.remoteUrl,
        'title': scheduledVideo.title,
        'date': ContentRepository.dayString(cursor),
      });
      cursor = WakeScheduleDate.nextTarget(
        cursor.add(const Duration(minutes: 1)),
        next.hour,
        next.minute,
        next.days,
      );
    }
    return WakeAlarmPlan(
      snapshot: next.copyWith(
        wakeVideoId: video.id,
        wakeVideoUrl: video.remoteUrl,
        wakeVideoTitle: video.title,
        wakeTargetDate: ContentRepository.dayString(target),
      ),
      video: video,
      target: target,
      scheduleJson: jsonEncode(schedule),
    );
  }

  /// Enregistre le réglage et pose (ou annule) l'alarme native. `true` si
  /// l'alarme est réellement programmée.
  static Future<bool> commit(
    WakeAlarmPlan plan, {
    required WakeAlarmChannel channel,
    required WakeAlarmPrefsStore store,
  }) async {
    final snapshot = plan.snapshot;
    await store.save(snapshot);
    await channel.setAlarmSound(wakeSoundById(snapshot.soundId).nativeResource);
    if (!snapshot.enabled) {
      await channel.cancelAlarm();
      return false;
    }
    return channel.saveAlarm(
      enabled: true,
      hour: snapshot.hour,
      minute: snapshot.minute,
      days: snapshot.days.toList(),
      wakeVideoId: snapshot.wakeVideoId,
      wakeVideoUrl: snapshot.wakeVideoUrl,
      wakeVideoTitle: snapshot.wakeVideoTitle,
      wakeTargetDate: snapshot.wakeTargetDate,
      wakeScheduleJson: plan.scheduleJson,
    );
  }
}
