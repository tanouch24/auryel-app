import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/rewards_api.dart';
import '../data/birth_date_parser.dart';
import '../data/moon_phase.dart';
import 'lune_dessinee.dart';
import '../data/streak_sync.dart';
import '../data/thought_widget_sync.dart';
import '../state/auth_controller.dart';
import '../state/auryel_state.dart';
import '../theme/auryel_theme.dart';
import 'home_daily_tiles.dart' show HomeDailyTile;
import 'premium_decor.dart';
import 'signe_badge.dart';
import 'icones_gravees.dart';
import '../config/app_mode.dart';
import 'tuiles_animees.dart';

/// Charge le ciel du jour ; `null` = pas de session (lune locale seule).
typedef SkyLoader = Future<SkyToday?> Function();

/// « Ton ciel du jour » en haut de l'accueil (11/10/2026) : signe, phrase du
/// jour, lune et série de jours. Un appui ouvre le détail (et valide la
/// journée). Ne casse jamais l'accueil : chargement discret, et en cas
/// d'erreur la lune calculée sur le téléphone reste affichée.
class HomeSkyCard extends StatefulWidget {
  const HomeSkyCard({super.key, this.loader, this.compact = false});

  /// Injecté par les tests ; sinon `GET /api/app/sky/today`.
  final SkyLoader? loader;

  /// Vignette compacte de la rangée de l'accueil (22/10/2026) : mêmes
  /// données et même détail ; la série de jours est affichée sous la carte
  /// du guide.
  final bool compact;

  @override
  State<HomeSkyCard> createState() => _HomeSkyCardState();
}

class _HomeSkyCardState extends State<HomeSkyCard> with WidgetsBindingObserver {
  SkyToday? _sky;
  bool _loading = true;
  bool _failed = false;
  bool _started = false;
  bool _wasSignedIn = false;
  DateTime? _loadedDay;
  AuthController? _auth;

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.loader == null) {
      _auth = AuthScope.maybeOf(context);
      _wasSignedIn = _auth?.isSignedIn ?? false;
      _auth?.addListener(_onAuthChanged);
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.removeListener(_onAuthChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        (_failed || _loadedDay != _today)) {
      unawaited(_load());
    }
  }

  /// Session ouverte après le 1er affichage (démarrage) : on charge le ciel.
  void _onAuthChanged() {
    final signedIn = _auth?.isSignedIn ?? false;
    if (signedIn && !_wasSignedIn && mounted) unawaited(_load());
    _wasSignedIn = signedIn;
  }

  SkyLoader _defaultLoader() {
    final auth = _auth ?? AuthScope.maybeOf(context);
    return () async {
      final api = auth?.rewardsApi;
      if (auth == null || api == null || !auth.isSignedIn) return null;
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) return null;
      return api.getSkyToday(token);
    };
  }

  Future<void> _load() async {
    final loader = widget.loader ?? _defaultLoader();
    if (mounted) {
      setState(() {
        _loading = _sky == null;
        _failed = false;
      });
    }
    try {
      final sky = await loader();
      if (!mounted) return;
      setState(() {
        _sky = sky;
        _loading = false;
        _loadedDay = _today;
      });
      if (sky != null) {
        unawaited(
          ThoughtWidgetSync.updateSky(sign: sky.sign, horoscope: sky.horoscope),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = _sky == null;
      });
    }
  }

  String get _moon =>
      _sky?.moonLabel ?? moonPhaseLabel(moonFraction(DateTime.now()));

  double get _moonFraction =>
      _sky?.moonFractionAffichee ?? moonFraction(DateTime.now());

  String get _overline {
    final sign = _sky?.sign;
    return (sign == null || sign.isEmpty)
        ? 'TON CIEL DU JOUR'
        : 'TON CIEL DU JOUR · ${sign.toUpperCase()}';
  }

  String get _phrase {
    final h = _sky?.horoscope?.trim();
    if (h != null && h.isNotEmpty) return h;
    if (_failed) return 'Ton ciel se dévoile dans un instant.';
    return '$_moon. Prends un instant pour toi aujourd’hui.';
  }

  Future<void> _openDetail() async {
    if (_failed) unawaited(_load());
    unawaited(StreakSync.instance.record(StreakAction.sky));
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _SkyDetailSheet(
        overline: _overline,
        sign: _sky?.sign,
        horoscope: _sky?.horoscope,
        moon: _moon,
        moonFraction: _moonFraction,
        onAddBirthDate: (_auth?.isSignedIn ?? false)
            ? () {
                Navigator.of(sheetContext).pop();
                unawaited(_addBirthDate());
              }
            : null,
      ),
    );
  }

  /// 11/11/2026 : l'entrée ne demande plus la date de naissance ; le ciel du
  /// jour la demande ici, en un appui, puis se recharge avec l'horoscope.
  Future<void> _addBirthDate() async {
    final auth = _auth;
    if (auth == null) return;
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 25),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      helpText: 'DATE DE NAISSANCE',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AuryelColors.gold,
            onPrimary: AuryelColors.backgroundDeep,
            surface: AuryelColors.surface,
            onSurface: AuryelColors.textCream,
          ),
          dialogTheme: const DialogThemeData(
            backgroundColor: AuryelColors.surface,
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (!meetsMinimumAge(picked)) {
      messenger?.showSnackBar(
        const SnackBar(content: Text(kMinimumAgeMessage)),
      );
      return;
    }
    final state = context
        .getInheritedWidgetOfExactType<AuryelStateScope>()
        ?.notifier;
    final iso =
        '${picked.year.toString().padLeft(4, '0')}-'
        '${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';
    final outcome = await auth.syncProfileFields(dateNaissance: iso);
    if (!mounted) return;
    if (outcome != ProfileSyncOutcome.ok) {
      messenger?.showSnackBar(
        const SnackBar(
          content: Text('Impossible d’enregistrer pour le moment. Réessaie.'),
        ),
      );
      return;
    }
    await state?.applyIdentityEdit(birthDate: picked);
    await _load();
    if (!mounted) return;
    if ((_sky?.sign ?? '').isNotEmpty) await _openDetail();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) {
      return HomeDailyTile(
        key: const Key('home-sky-card'),
        icone: IconeAuryel.ciel,
        fond: const VideoBoucle(asset: 'assets/videos/accueil/ciel.mp4'),
        title: 'Ciel du jour',
        snippet: _phrase,
        loading: _loading,
        semanticsLabel: 'Ton ciel du jour',
        onTap: _loading ? null : _openDetail,
      );
    }
    final radius = BorderRadius.circular(20);
    return Semantics(
      button: true,
      label: 'Ton ciel du jour',
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          key: const Key('home-sky-card'),
          borderRadius: radius,
          onTap: _loading ? null : _openDetail,
          child: Ink(
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: AuryelColors.hairlineGold),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AuryelColors.haloViolet.withValues(alpha: 0.28),
                  AuryelColors.glassSurface,
                ],
              ),
            ),
            child: Row(
              children: [
                _MoonBadge(fraction: _moonFraction),
                const SizedBox(width: 12),
                Expanded(child: _texts()),
                const SizedBox(width: 8),
                const _StreakChip(),
                const SizedBox(width: 2),
                const PhosphorIcon(
                  PhosphorIconsLight.caretRight,
                  size: 16,
                  color: AuryelColors.goldLight,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _texts() {
    final overline = Text(
      _overline,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AuryelText.overline(color: AuryelColors.goldLight)
          .copyWith(fontSize: 9.5, letterSpacing: 2.2),
    );
    if (_loading) {
      return Column(
        key: const Key('home-sky-loading'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          overline,
          const SizedBox(height: 9),
          const _Line(widthFactor: 0.92),
          const SizedBox(height: 6),
          const _Line(widthFactor: 0.6),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        overline,
        const SizedBox(height: 5),
        Text(
          _phrase,
          key: const Key('home-sky-phrase'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AuryelText.quote(
            fontSize: 16,
            color: AuryelColors.textCream,
          ).copyWith(height: 1.25),
        ),
      ],
    );
  }
}

class _MoonBadge extends StatelessWidget {
  const _MoonBadge({required this.fraction});

  final double fraction;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: AuryelColors.backgroundDeep.withValues(alpha: 0.5),
      border: Border.all(color: AuryelColors.hairlineGold),
      boxShadow: [
        BoxShadow(
          color: AuryelColors.gold.withValues(alpha: 0.18),
          blurRadius: 14,
        ),
      ],
    ),
    alignment: Alignment.center,
    child: LuneDessinee(fraction: fraction),
  );
}

class _Line extends StatelessWidget {
  const _Line({required this.widthFactor});

  final double widthFactor;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    widthFactor: widthFactor,
    alignment: Alignment.centerLeft,
    child: Container(
      height: 10,
      decoration: BoxDecoration(
        color: AuryelColors.glassBorder,
        borderRadius: BorderRadius.circular(6),
      ),
    ),
  );
}

/// Flamme + nombre de jours (série serveur, repli local).
class _StreakChip extends StatelessWidget {
  const _StreakChip();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<StreakView>(
    valueListenable: StreakSync.instance.view,
    builder: (context, streak, _) {
      final lit = streak.activeToday && streak.current > 0;
      return Semantics(
        label: '${streak.current} jours de suite',
        child: Container(
          key: const Key('home-sky-streak'),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: AuryelColors.backgroundDeep.withValues(alpha: 0.45),
            border: Border.all(
              color: lit ? AuryelColors.gold : AuryelColors.glassBorder,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconeGravee(
                IconeAuryel.flamme,
                taille: 15,
                couleur: lit ? AuryelColors.goldLight : AuryelColors.textMuted,
                active: lit,
              ),
              const SizedBox(width: 4),
              Text(
                '${streak.current}',
                style: AuryelText.body(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: lit ? AuryelColors.goldLight : AuryelColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _SkyDetailSheet extends StatelessWidget {
  const _SkyDetailSheet({
    required this.overline,
    required this.sign,
    required this.horoscope,
    required this.moon,
    required this.moonFraction,
    this.onAddBirthDate,
  });

  final String overline;
  final String? sign;
  final String? horoscope;
  final String moon;
  final double moonFraction;

  /// Sans signe connu : bouton « Ajouter ma date de naissance ».
  final VoidCallback? onAddBirthDate;

  @override
  Widget build(BuildContext context) {
    final text = horoscope?.trim();
    return Container(
      key: const Key('home-sky-detail'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: AuryelColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AuryelColors.hairlineGold)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AuryelColors.glassBorder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                overline,
                style: AuryelText.overline(color: AuryelColors.goldLight)
                    .copyWith(fontSize: 10, letterSpacing: 2.4),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (sign != null && sign!.isNotEmpty) ...[
                    SigneBadge(sign: sign, size: 52),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Text(
                      (sign == null || sign!.isEmpty) ? 'Aujourd’hui' : sign!,
                      style: AuryelText.displaySerif(
                        fontSize: 34,
                        height: 1.05,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                (text != null && text.isNotEmpty)
                    ? text
                    : (sign != null && sign!.isNotEmpty)
                    ? 'Ton horoscope n’est pas encore prêt. Reviens dans un '
                          'instant.'
                    : 'Ton horoscope dépend de ton signe. Donne ta date de '
                          'naissance : il s’affiche tout de suite, et chaque '
                          'matin ensuite.',
                style: AuryelText.body(
                  fontSize: 15.5,
                  height: 1.6,
                  color: AuryelColors.textSecondary,
                ),
              ),
              if ((text == null || text.isEmpty) &&
                  (sign == null || sign!.isEmpty) &&
                  onAddBirthDate != null) ...[
                const SizedBox(height: 14),
                OutlinedButton(
                  key: const Key('home-sky-add-birthdate'),
                  onPressed: onAddBirthDate,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    side: const BorderSide(color: AuryelColors.gold),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    'Ajouter ma date de naissance',
                    style: AuryelText.body(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AuryelColors.goldLight,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              const StarOrnament(),
              const SizedBox(height: 16),
              Row(
                children: [
                  LuneDessinee(fraction: moonFraction),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      moon,
                      style: AuryelText.body(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AuryelColors.textCream,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              ValueListenableBuilder<StreakView>(
                valueListenable: StreakSync.instance.view,
                builder: (context, s, _) => Container(
                  key: const Key('home-sky-detail-streak'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AuryelColors.glassSurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AuryelColors.hairlineGold),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const IconeGravee(
                            IconeAuryel.flamme,
                            taille: 20,
                            couleur: AuryelColors.goldLight,
                            active: true,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            s.current <= 1
                                ? '${s.current} jour avec Auryel'
                                : '${s.current} jours de suite',
                            style: AuryelText.displaySerif(fontSize: 22),
                          ),
                        ],
                      ),
                      if (s.best > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Record : ${s.best} jour${s.best > 1 ? 's' : ''}',
                          style: AuryelText.body(
                            fontSize: 13,
                            color: AuryelColors.goldLight,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        coachText(
                          'Chaque jour compte dès que tu lis ta pensée, ouvres '
                          'ton ciel, fais un tirage ou écris à ton guide.',
                        ),
                        style: AuryelText.body(
                          fontSize: 13,
                          height: 1.45,
                          color: AuryelColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
