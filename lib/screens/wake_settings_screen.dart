import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../data/wake_sound_catalog.dart';
import '../data/wake_video.dart';
import '../data/content_repository.dart';

import 'package:permission_handler/permission_handler.dart';

import '../data/wake_alarm_prefs.dart';
import '../analytics/first_party_analytics.dart';
import '../services/wake_alarm_channel.dart';
import '../state/auryel_state.dart';
import '../theme/auryel_theme.dart';
import '../widgets/advisors_carousel.dart' show advisorByNameOrNull;
import '../widgets/premium_decor.dart';
import '../widgets/wake_video_stage.dart';
import 'wake_ringing_screen.dart';

/// Onglet « Réveil » — Réveil Auryel. Volontairement SIMPLE :
/// l'utilisateur choisit une heure, active/désactive, et éventuellement des
/// jours de semaine. La vidéo complète du réveil est préparée en cache local
/// pour que l'alarme ne dépende pas d'un téléchargement au déclenchement.
class WakeSettingsScreen extends StatefulWidget {
  const WakeSettingsScreen({
    super.key,
    this.channel,
    this.prefsStore,
    this.onConfigured,
    this.onSkip,
    this.returnToOnboarding = false,
  });

  /// Test uniquement : pont natif / stockage injectés.
  final WakeAlarmChannel? channel;
  final WakeAlarmPrefsStore? prefsStore;
  final VoidCallback? onConfigured;
  final VoidCallback? onSkip;
  final bool returnToOnboarding;

  @override
  State<WakeSettingsScreen> createState() => _WakeSettingsScreenState();
}

/// Lundi..dimanche affichés dans cet ordre -> valeurs `Calendar.DAY_OF_WEEK`
/// natives correspondantes (2=lundi..7=samedi, 1=dimanche).
const List<({String label, int day})> _kWeekDays = [
  (label: 'L', day: 2),
  (label: 'M', day: 3),
  (label: 'M', day: 4),
  (label: 'J', day: 5),
  (label: 'V', day: 6),
  (label: 'S', day: 7),
  (label: 'D', day: 1),
];

class _WakeSettingsScreenState extends State<WakeSettingsScreen>
    with WidgetsBindingObserver {
  late final WakeAlarmChannel _channel =
      widget.channel ?? MethodChannelWakeAlarm();
  late final WakeAlarmPrefsStore _store =
      widget.prefsStore ?? WakeAlarmPrefsStore();
  late final WakeVideoCache _videoCache = WakeVideoCache();

  WakeAlarmSettings _settings = WakeAlarmSettings.defaults;
  bool _loading = true;
  bool _awaitingPermission = false;
  WakeVideo _dailyVideo = WakeVideoCatalog.pilot;
  bool _dailyVideoLoaded = false;
  final _previewStageKey = GlobalKey<WakeVideoStageState>();
  String? _previewPath;
  bool _previewFailed = false;
  bool _previewReady = false;
  bool _previewPlaying = false;

  /// Son de l'aperçu : activé par défaut (décision du 08/10/2026), coupable.
  bool _previewMuted = false;

  Future<void> _toggleMute() async {
    final next = !_previewMuted;
    setState(() => _previewMuted = next);
    await _previewStageKey.currentState?.setMuted(next);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_stopPreview());
    _videoCache.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Retour depuis le réglage système « Alarmes et rappels » -> on
    // retente l'activation si l'utilisateur l'attendait.
    if (state == AppLifecycleState.resumed && _awaitingPermission) {
      _awaitingPermission = false;
      _tryEnable();
    }
    // Vidéo avec le son : jamais en arrière-plan ; reprise au retour si
    // l'onglet Réveil est affiché.
    if (state == AppLifecycleState.resumed) {
      unawaited(_autoplayPreview());
    } else if (state != AppLifecycleState.detached) {
      unawaited(_pausePreview());
    }
  }

  /// `true` si l'écran Réveil est celui affiché (plus d'onglet Réveil depuis
  /// le 14/10/2026 : ouvert depuis Profil ou l'onboarding).
  bool get _wakeVisible => ModalRoute.of(context)?.isCurrent ?? true;

  /// Lance l'aperçu AVEC le son dès qu'on arrive sur la page (décision du
  /// 08/10/2026), uniquement si la vidéo est prête et la page visible.
  Future<void> _autoplayPreview() async {
    if (!mounted || !_previewReady || !_wakeVisible) return;
    final stage = _previewStageKey.currentState;
    if (stage == null || stage.isPlaying) return;
    await stage.play();
    if (mounted) setState(() => _previewPlaying = true);
  }

  Future<void> _pausePreview() async {
    final stage = _previewStageKey.currentState;
    if (stage == null || !stage.isPlaying) return;
    await stage.pause();
    if (mounted) setState(() => _previewPlaying = false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loading && !_dailyVideoLoaded) {
      unawaited(_resolveDailyVideo(_nextWakeDate));
    }
  }

  Future<void> _stopPreview() async {
    final stage = _previewStageKey.currentState;
    if (stage != null) await stage.stop();
    if (mounted && _previewPlaying) {
      setState(() => _previewPlaying = false);
    }
  }

  Future<void> _load() async {
    final s = await _store.load();
    if (!mounted) return;
    setState(() {
      _settings = s;
      _loading = false;
    });
    unawaited(_resolveDailyVideo(_nextWakeDate));
  }

  Future<WakeVideo> _resolveDailyVideo(DateTime date) async {
    final repository = ContentScope.maybeOf(context);
    final video = repository == null
        ? WakeVideoDailySelection.pick(WakeVideoCatalog.active, date)
        : await repository.wakeOfDay(date);
    if (mounted) {
      setState(() {
        _dailyVideo = video;
        _dailyVideoLoaded = true;
      });
      unawaited(_prepareWakeVideo(video));
    }
    return video;
  }

  Future<void> _prepareWakeVideo(WakeVideo video) async {
    final file = await _videoCache.prepare(video);
    if (!mounted) return;
    setState(() {
      _previewPath = file?.path;
      _previewFailed = file == null;
      _previewReady = false;
      _previewPlaying = false;
    });
  }

  Future<void> _persist(WakeAlarmSettings next) async {
    final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);
    final target = WakeScheduleDate.nextTarget(
      DateTime.now(),
      next.hour,
      next.minute,
      next.days,
    );
    final repository = ContentScope.maybeOf(context);
    final catalog = repository == null
        ? WakeVideoCatalog.active
        : await repository.wakeVideos();
    final resolvedCatalog = catalog.isEmpty ? WakeVideoCatalog.active : catalog;
    final video = WakeVideoDailySelection.pick(resolvedCatalog, target);
    final schedule = <Map<String, dynamic>>[];
    var cursor = target;
    for (var i = 0; i < 31; i++) {
      final scheduledVideo = WakeVideoDailySelection.pick(
        resolvedCatalog,
        cursor,
      );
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
    unawaited(_videoCache.prepare(video));
    final snapshot = next.copyWith(
      wakeVideoId: video.id,
      wakeVideoUrl: video.remoteUrl,
      wakeVideoTitle: video.title,
      wakeTargetDate: ContentRepository.dayString(target),
    );
    setState(() => _settings = snapshot);
    _dailyVideoLoaded = false;
    unawaited(_resolveDailyVideo(target));
    await _store.save(snapshot);
    await _channel.setAlarmSound(
      wakeSoundById(snapshot.soundId).nativeResource,
    );
    if (next.enabled) {
      final scheduled = await _channel.saveAlarm(
        enabled: true,
        hour: snapshot.hour,
        minute: snapshot.minute,
        days: snapshot.days.toList(),
        wakeVideoId: snapshot.wakeVideoId,
        wakeVideoUrl: snapshot.wakeVideoUrl,
        wakeVideoTitle: snapshot.wakeVideoTitle,
        wakeTargetDate: snapshot.wakeTargetDate,
        wakeScheduleJson: jsonEncode(schedule),
      );
      if (scheduled) widget.onConfigured?.call();
      if (scheduled) {
        unawaited(
          analytics?.log(
                'wake_scheduled',
                properties: {'days_count': snapshot.days.length},
              ) ??
              Future<void>.value(),
        );
      }
    } else {
      await _channel.cancelAlarm();
    }
  }

  Future<void> _testWake() async {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    final video = _dailyVideoLoaded
        ? _dailyVideo
        : await _resolveDailyVideo(_nextWakeDate);
    await _videoCache.prepare(video);
    if (!mounted) return;
    await _stopPreview();
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => WakeRingingScreen(
          testMode: true,
          video: video,
          cache: _videoCache,
          origin: widget.returnToOnboarding
              ? WakeRingingOrigin.onboardingPreview
              : WakeRingingOrigin.settingsPreview,
        ),
      ),
    );
  }

  Future<void> _tryEnable() async {
    if (Platform.isAndroid) {
      final notification = await Permission.notification.request();
      if (!notification.isGranted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Les notifications sont nécessaires pour faire sonner le réveil.',
              ),
            ),
          );
        }
        return;
      }
    }
    final can = await _channel.canScheduleExactAlarms();
    if (!mounted) return;
    if (!can) {
      _awaitingPermission = true;
      await _showPermissionDialog();
      return;
    }
    final fullScreen = await _channel.canUseFullScreenIntent();
    if (!fullScreen) {
      _awaitingPermission = true;
      await _showFullScreenDialog();
      return;
    }
    await _persist(_settings.copyWith(enabled: true));
  }

  Future<void> _showFullScreenDialog() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AuryelColors.surface,
        title: Text(
          'Affichage sur écran verrouillé',
          style: AuryelText.display(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'Pour afficher le réveil au-dessus de l’écran verrouillé, autorise les notifications plein écran dans les réglages.',
          style: AuryelText.body(
            fontSize: 13.5,
            color: AuryelColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Plus tard'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _channel.requestFullScreenIntentPermission();
            },
            child: Text(
              'Ouvrir les réglages',
              style: AuryelText.body(
                color: AuryelColors.goldLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showPermissionDialog() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AuryelColors.surface,
        title: Text(
          'Autorisation nécessaire',
          style: AuryelText.display(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        content: Text(
          "Pour sonner à l'heure exacte, Auryel a besoin de l'autorisation "
          "système « Alarmes et rappels ». Active-la dans les réglages, "
          'puis reviens ici.',
          style: AuryelText.body(
            fontSize: 13.5,
            color: AuryelColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Plus tard',
              style: AuryelText.body(color: AuryelColors.textMuted),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _channel.requestExactAlarmPermission();
            },
            child: Text(
              'Ouvrir les réglages',
              style: AuryelText.body(
                color: AuryelColors.goldLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _settings.hour, minute: _settings.minute),
    );
    if (picked == null) return;
    await _persist(
      _settings.copyWith(hour: picked.hour, minute: picked.minute),
    );
  }

  void _toggleDay(int day) {
    final days = {..._settings.days};
    if (days.contains(day)) {
      days.remove(day);
    } else {
      days.add(day);
    }
    _persist(_settings.copyWith(days: days));
  }

  String get _timeLabel =>
      '${_settings.hour.toString().padLeft(2, '0')}:'
      '${_settings.minute.toString().padLeft(2, '0')}';

  DateTime get _nextWakeDate => WakeScheduleDate.nextTarget(
    DateTime.now(),
    _settings.hour,
    _settings.minute,
    _settings.days,
  );

  String get _previewDateLabel {
    final target = _nextWakeDate;
    final today = DateTime.now();
    return target.year == today.year &&
            target.month == today.month &&
            target.day == today.day
        ? "Réveil d'aujourd'hui"
        : 'Réveil de demain';
  }

  Future<void> _togglePreview() async {
    final stage = _previewStageKey.currentState;
    if (stage == null || !_previewReady) return;
    await stage.togglePlayback();
    if (mounted) {
      setState(
        () =>
            _previewPlaying = _previewStageKey.currentState?.isPlaying == true,
      );
    }
  }

  /// Prénom du guide de la personne (sans exiger le scope : écran aussi
  /// utilisé hors du parcours principal).
  String? get _guideName {
    final state = context
        .dependOnInheritedWidgetOfExactType<AuryelStateScope>()
        ?.notifier;
    return advisorByNameOrNull(state?.selectedAdvisor)?.name;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AuryelColors.gold),
      );
    }
    final guide = _guideName;
    final hairline = Border.all(color: AuryelColors.hairlineGold);
    return Container(
      decoration: const BoxDecoration(
        gradient: AuryelColors.backgroundGradient,
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 128),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (widget.onSkip == null &&
                          (Navigator.maybeOf(context)?.canPop() ?? false))
                        IconButton(
                          key: const Key('wake-back'),
                          tooltip: 'Retour',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const PhosphorIcon(
                            PhosphorIconsRegular.arrowLeft,
                            size: 21,
                            color: AuryelColors.textSecondary,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          'AURYEL · RÉVEIL',
                          style: AuryelText.overline(
                            color: AuryelColors.goldLight,
                          ).copyWith(letterSpacing: 2.6),
                        ),
                      ),
                      if (widget.onSkip != null)
                        TextButton(
                          onPressed: widget.onSkip,
                          style: TextButton.styleFrom(
                            foregroundColor: AuryelColors.textMuted,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            minimumSize: const Size(44, 44),
                          ),
                          child: const Text('Plus tard'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    guide == null
                        ? 'Réveille-toi avec ton guide'
                        : 'Réveille-toi avec $guide',
                    style: AuryelText.displaySerif(fontSize: 36, height: 1.06),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Chaque matin, une expérience différente pour commencer '
                    'ta journée en douceur.',
                    style: AuryelText.quote(fontSize: 18),
                  ),
                  const SizedBox(height: 20),
                  // Carte héros : heure, interrupteur et jours de répétition.
                  Container(
                    key: const Key('wake-next-alarm'),
                    padding: const EdgeInsets.fromLTRB(20, 18, 16, 16),
                    decoration: BoxDecoration(
                      color: AuryelColors.glassSurface,
                      borderRadius: BorderRadius.circular(26),
                      border: hairline,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'PROCHAIN RÉVEIL',
                                    style:
                                        AuryelText.overline(
                                          color: AuryelColors.goldLight,
                                        ).copyWith(
                                          fontSize: 10,
                                          letterSpacing: 2.2,
                                        ),
                                  ),
                                  InkWell(
                                    key: const Key('wake-time-button'),
                                    onTap: _pickTime,
                                    borderRadius: BorderRadius.circular(12),
                                    child: Text(
                                      _timeLabel,
                                      style: AuryelText.displaySerif(
                                        fontSize: 76,
                                        weight: 500,
                                        height: 1.0,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _settings.enabled
                                        ? (_previewDateLabel ==
                                                  "Réveil d'aujourd'hui"
                                              ? "Aujourd'hui matin"
                                              : 'Demain matin')
                                        : 'Réveil en pause',
                                    style: AuryelText.quote(
                                      fontSize: 16,
                                      color: AuryelColors.goldLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              key: const Key('wake-enabled-switch'),
                              value: _settings.enabled,
                              activeThumbColor: AuryelColors.backgroundDeep,
                              activeTrackColor: AuryelColors.goldLight,
                              inactiveThumbColor: AuryelColors.textMuted,
                              inactiveTrackColor: AuryelColors.backgroundDeep,
                              onChanged: (v) {
                                if (v) {
                                  _tryEnable();
                                } else {
                                  _persist(_settings.copyWith(enabled: false));
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            for (final d in _kWeekDays)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  child: _DayChip(
                                    label: switch (d.day) {
                                      2 => 'Lun',
                                      3 => 'Mar',
                                      4 => 'Mer',
                                      5 => 'Jeu',
                                      6 => 'Ven',
                                      7 => 'Sam',
                                      _ => 'Dim',
                                    },
                                    selected: _settings.days.contains(d.day),
                                    onTap: () => _toggleDay(d.day),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _settings.days.isEmpty
                              ? 'Tous les jours'
                              : 'Les jours où ton réveil sonne',
                          style: AuryelText.bodySecondary(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'CE QUI T’ATTEND',
                    style: AuryelText.overline(color: AuryelColors.textMuted)
                        .copyWith(fontSize: 10, letterSpacing: 2.6),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    key: const Key('wake-daily-preview'),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      border: hairline,
                    ),
                    child: ClipRRect(
                      key: const Key('wake-settings-preview'),
                      borderRadius: BorderRadius.circular(26),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final previewHeight = (constraints.maxWidth * 1.15)
                              .clamp(260.0, 400.0);
                          return SizedBox(
                            height: previewHeight,
                            width: double.infinity,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                _previewPath == null
                                    // Image d'aube en attendant la vidéo du
                                    // lendemain (ou si elle n'a pas pu être
                                    // préparée) : jamais un cadre vide.
                                    ? Image.asset(
                                        'assets/images/wake/reveil_aube_lac_brume_01.jpg',
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) =>
                                            const ColoredBox(
                                              color: AuryelColors.surface,
                                            ),
                                      )
                                    : WakeVideoStage(
                                        key: _previewStageKey,
                                        file: File(_previewPath!),
                                        muted: _previewMuted,
                                        autoplay: false,
                                        onReady: () {
                                          if (mounted) {
                                            setState(
                                              () => _previewReady = true,
                                            );
                                            unawaited(_autoplayPreview());
                                          }
                                        },
                                      ),
                                const IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        stops: [0.45, 1],
                                        colors: [
                                          Colors.transparent,
                                          Color(0xE6120E17),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                if (_previewReady)
                                  Positioned(
                                    top: 12,
                                    right: 12,
                                    child: IconButton(
                                      key: const Key('wake-preview-mute'),
                                      tooltip: _previewMuted
                                          ? 'Remettre le son'
                                          : 'Couper le son',
                                      onPressed: _toggleMute,
                                      style: IconButton.styleFrom(
                                        backgroundColor: AuryelColors
                                            .backgroundDeep
                                            .withValues(alpha: 0.55),
                                        side: const BorderSide(
                                          color: AuryelColors.hairlineGold,
                                        ),
                                        minimumSize: const Size(44, 44),
                                      ),
                                      icon: PhosphorIcon(
                                        _previewMuted
                                            ? PhosphorIconsFill.speakerSlash
                                            : PhosphorIconsFill.speakerHigh,
                                        size: 20,
                                        color: AuryelColors.goldLight,
                                      ),
                                    ),
                                  ),
                                if (_previewReady && !_previewPlaying)
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      ignoring: !_previewReady,
                                      child: Center(
                                        child: Material(
                                          color: Colors.transparent,
                                          child: Semantics(
                                            button: true,
                                            label: _previewPlaying
                                                ? 'Mettre en pause la preview'
                                                : 'Lire la preview avec le son',
                                            child: InkWell(
                                              key: const Key(
                                                'wake-preview-play',
                                              ),
                                              onTap: _togglePreview,
                                              customBorder:
                                                  const CircleBorder(),
                                              child: Ink(
                                                width: 68,
                                                height: 68,
                                                decoration: BoxDecoration(
                                                  color: AuryelColors
                                                      .backgroundDeep
                                                      .withValues(alpha: 0.6),
                                                  shape: BoxShape.circle,
                                                  border: hairline,
                                                ),
                                                child: PhosphorIcon(
                                                  _previewPlaying
                                                      ? PhosphorIconsFill.pause
                                                      : PhosphorIconsFill.play,
                                                  size: 26,
                                                  color: AuryelColors.goldLight,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  left: 18,
                                  right: 18,
                                  bottom: 16,
                                  child: IgnorePointer(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _previewDateLabel,
                                          style: AuryelText.displaySerif(
                                            fontSize: 26,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _previewFailed
                                              ? 'La vidéo de demain se prépare.'
                                              : 'Une nouvelle expérience chaque '
                                                    'matin, avec le son.',
                                          style: AuryelText.quote(
                                            fontSize: 15,
                                            color: AuryelColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Réglages techniques regroupés, repliés par défaut.
                  Theme(
                    data: Theme.of(context)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      key: const Key('wake-advanced'),
                      tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                      childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      iconColor: AuryelColors.goldLight,
                      collapsedIconColor: AuryelColors.textMuted,
                      title: Text(
                        'Réglages avancés',
                        style: AuryelText.body(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AuryelColors.textCream,
                        ),
                      ),
                      children: [
                        Row(
                          children: [
                            const PhosphorIcon(
                              PhosphorIconsLight.clockCounterClockwise,
                              size: 20,
                              color: AuryelColors.goldLight,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Répéter après',
                                style: AuryelText.body(
                                  fontSize: 15,
                                  color: AuryelColors.textCream,
                                ),
                              ),
                            ),
                            Text(
                              '10 min',
                              style: AuryelText.body(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AuryelColors.goldLight,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const Key('wake-fullscreen-test'),
                            onPressed: _testWake,
                            icon: const PhosphorIcon(
                              PhosphorIconsLight.arrowsOut,
                              size: 18,
                              color: AuryelColors.goldLight,
                            ),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.fromLTRB(0, 10, 8, 4),
                              minimumSize: const Size(44, 44),
                            ),
                            label: const Text('Tester l’alarme en plein écran'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: selected
              ? AuryelColors.gold.withValues(alpha: 0.16)
              : Colors.transparent,
          border: Border.all(
            color: selected ? AuryelColors.goldLight : AuryelColors.glassBorder,
          ),
        ),
        child: Text(
          label,
          style: AuryelText.body(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? AuryelColors.goldLight : AuryelColors.textMuted,
          ),
        ),
      ),
    );
  }
}
