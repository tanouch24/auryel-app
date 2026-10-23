import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../data/content_repository.dart';
import '../data/daily_share_tracker.dart';
import '../data/daily_thought.dart';
import '../data/thought_widget_sync.dart';
import '../screens/yes_no_screen.dart';
import '../state/auryel_state.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import 'daily_message_sheet.dart';
import 'gold_button.dart';
import 'premium_decor.dart';

/// Rangée de vignettes compactes sous la carte du guide (2 depuis le
/// 23/10/2026, la pensée du jour ayant sa grande carte) : chacune ouvre le
/// détail existant.
class HomeDailyTilesRow extends StatelessWidget {
  const HomeDailyTilesRow({super.key, required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const Key('home-daily-tiles'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 9),
          Expanded(child: tiles[i]),
        ],
      ],
    );
  }
}

/// Vignette compacte : pastille d'icône, titre, extrait en italique.
class HomeDailyTile extends StatelessWidget {
  const HomeDailyTile({
    super.key,
    required this.icon,
    required this.title,
    required this.snippet,
    required this.onTap,
    this.loading = false,
    this.semanticsLabel,
  });

  final IconData icon;
  final String title;
  final String snippet;
  final VoidCallback? onTap;
  final bool loading;
  final String? semanticsLabel;

  static const double height = 130;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return Semantics(
      button: true,
      label: semanticsLabel ?? title,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Ink(
            height: height,
            padding: const EdgeInsets.fromLTRB(11, 12, 10, 11),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: AuryelColors.hairlineGold),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AuryelColors.haloViolet.withValues(alpha: 0.20),
                  AuryelColors.glassSurface,
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AuryelColors.backgroundDeep.withValues(alpha: 0.5),
                    border: Border.all(color: AuryelColors.hairlineGold),
                  ),
                  alignment: Alignment.center,
                  child: PhosphorIcon(
                    icon,
                    size: 15,
                    color: AuryelColors.goldLight,
                  ),
                ),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: AuryelText.body(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AuryelColors.textCream,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Expanded(
                  child: loading
                      ? Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Container(
                            height: 8,
                            width: 60,
                            decoration: BoxDecoration(
                              color: AuryelColors.glassBorder,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        )
                      : Text(
                          snippet,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AuryelText.quote(
                            fontSize: 14.5,
                            color: AuryelColors.textSecondary,
                          ).copyWith(height: 1.15),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Vignette « Tirage oui / non » : ouvre l'écran existant.
class HomeYesNoTile extends StatelessWidget {
  const HomeYesNoTile({super.key});

  @override
  Widget build(BuildContext context) => HomeDailyTile(
    key: const Key('home-yes-no-tile'),
    icon: PhosphorIconsRegular.cards,
    title: 'Oui ou non',
    snippet: 'Une question, une carte',
    semanticsLabel: 'Tirage oui ou non',
    onTap: () =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const YesNoScreen())),
  );
}

/// Grande carte « Pensée du jour » (23/10/2026) : la phrase entière en
/// grand (Cormorant), un ornement doré, puis une vraie invitation à partager
/// (icônes des applications + bouton doré). Toucher la carte ou un bouton
/// ouvre la feuille de partage existante ([showDailyThoughtSheet]).
///
/// Détresse (`distress` serveur) : la pensée reste affichée, mais AUCUNE
/// invitation au partage (ni texte, ni icônes, ni bouton, ni feuille).
class HomeThoughtCard extends StatefulWidget {
  const HomeThoughtCard({super.key, this.repository, this.tracker});

  /// Injecté par les tests ; sinon le contenu distant / le pack local.
  final DailyThoughtRepository? repository;

  /// Injecté par les tests ; sinon le compteur local des jours partagés.
  final DailyShareTracker? tracker;

  /// Libellés visibles (repris par les tests de vocabulaire).
  static const String overline = 'PENSÉE DU JOUR';
  static const String invitation = 'Donne de la force à quelqu’un aujourd’hui';
  static const String shareLabel = 'Partager la pensée';

  /// Applications proposées (icônes Phosphor) : toutes ouvrent la même
  /// feuille de partage, qui laisse choisir l'application.
  static const List<(IconData, String)> shareTargets = [
    (PhosphorIconsRegular.tiktokLogo, 'TikTok'),
    (PhosphorIconsRegular.instagramLogo, 'Instagram'),
    (PhosphorIconsRegular.facebookLogo, 'Facebook'),
    (PhosphorIconsRegular.whatsappLogo, 'WhatsApp'),
    (PhosphorIconsRegular.shareNetwork, 'Autres applications'),
  ];

  /// « Déjà partagée 3 jours » ; `null` tant que rien n'a été partagé.
  static String? sharedLine(int days) {
    if (days <= 0) return null;
    return 'Déjà partagée $days jour${days > 1 ? 's' : ''}, merci';
  }

  @override
  State<HomeThoughtCard> createState() => _HomeThoughtCardState();
}

class _HomeThoughtCardState extends State<HomeThoughtCard>
    with WidgetsBindingObserver {
  late final DailyThoughtRepository _repo =
      widget.repository ?? DailyThoughtRepository();
  late final DailyShareTracker _tracker = widget.tracker ?? DailyShareTracker();
  ContentRepository? _content;
  bool _bootstrapped = false;
  DailyThought? _thought;
  DateTime? _loadedDay;
  int _sharedDays = 0;

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadSharedDays());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _content ??= ContentScope.maybeOf(context);
    if (!_bootstrapped) {
      _bootstrapped = true;
      unawaited(_refresh());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _loadSharedDays() async {
    try {
      final n = await _tracker.sharedDaysCount();
      if (mounted && n != _sharedDays) setState(() => _sharedDays = n);
    } catch (_) {
      // Compteur indisponible : aucune ligne affichée.
    }
  }

  Future<void> _refresh() async {
    if (_thought != null && _loadedDay == _today) return;
    try {
      final t = await (_content != null
          ? _content!.thoughtFor(DateTime.now())
          : _repo.thoughtFor(DateTime.now()));
      if (!mounted) return;
      setState(() {
        _thought = t;
        _loadedDay = _today;
      });
      unawaited(
        ThoughtWidgetSync.update(
          t,
          guideName: context
              .findAncestorWidgetOfExactType<AuryelStateScope>()
              ?.notifier
              ?.selectedAdvisor,
        ),
      );
    } catch (_) {
      // Garde la pensée précédente : jamais d'erreur affichée pour un décor.
    }
  }

  Future<void> _open() async {
    final t = _thought;
    if (t == null) return;
    await showDailyThoughtSheet(context, thought: t, tracker: _tracker);
    await _loadSharedDays();
  }

  @override
  Widget build(BuildContext context) {
    if (_loadedDay != null && _loadedDay != _today) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    }
    final consultation = ConsultationScope.maybeReadOf(context);
    if (consultation == null) return _card(distress: false);
    return ListenableBuilder(
      listenable: consultation,
      builder: (context, _) => _card(distress: consultation.distress),
    );
  }

  Widget _card({required bool distress}) {
    final t = _thought;
    final canOpen = t != null && !distress;
    final radius = BorderRadius.circular(26);
    final shared = HomeThoughtCard.sharedLine(_sharedDays);
    final narrow = MediaQuery.sizeOf(context).width < 380;
    return Container(
      key: const Key('home-daily-phrase'),
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: AuryelColors.hairlineGold),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AuryelColors.haloViolet.withValues(alpha: 0.30),
            AuryelColors.surface.withValues(alpha: 0.55),
            AuryelColors.backgroundDeep.withValues(alpha: 0.65),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Corps de la carte : ouvre la feuille de la pensée.
          Semantics(
            button: canOpen,
            label: t == null
                ? 'Pensée du jour'
                : 'Pensée du jour : ${t.phrase}',
            excludeSemantics: true,
            child: Material(
              color: Colors.transparent,
              borderRadius: radius,
              child: InkWell(
                key: const Key('home-thought-body'),
                borderRadius: radius,
                onTap: canOpen ? _open : null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const PhosphorIcon(
                            PhosphorIconsFill.quotes,
                            size: 13,
                            color: AuryelColors.gold,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            HomeThoughtCard.overline,
                            style: AuryelText.overline(color: AuryelColors.gold)
                                .copyWith(fontSize: 10.5, letterSpacing: 2.6),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (t == null)
                        const _PhraseSkeleton()
                      else
                        Text(
                          t.phrase,
                          key: const Key('home-thought-phrase'),
                          textAlign: TextAlign.center,
                          style: AuryelText.displaySerif(
                            fontSize: narrow ? 24 : 27,
                            weight: 500,
                            color: AuryelColors.textCream,
                            height: 1.22,
                          ),
                        ),
                      const SizedBox(height: 18),
                      const StarOrnament(),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (!distress)
            Padding(
              key: const Key('home-thought-share'),
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: '${HomeThoughtCard.invitation} '),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: PhosphorIcon(
                            PhosphorIconsFill.handHeart,
                            size: narrow ? 12 : 13,
                            color: AuryelColors.gold,
                          ),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: AuryelText.body(
                      fontSize: narrow ? 12.5 : 13.5,
                      fontWeight: FontWeight.w500,
                      color: AuryelColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, box) {
                      final n = HomeThoughtCard.shareTargets.length;
                      // 44 px par pastille, réduites sur très petit écran.
                      final size = ((box.maxWidth - 10 * (n - 1)) / n)
                          .clamp(32.0, 44.0)
                          .toDouble();
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < n; i++) ...[
                            if (i > 0) const SizedBox(width: 10),
                            _ShareTargetButton(
                              icon: HomeThoughtCard.shareTargets[i].$1,
                              label:
                                  'Partager sur '
                                  '${HomeThoughtCard.shareTargets[i].$2}',
                              size: size,
                              onTap: canOpen ? _open : null,
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  AuryelGoldButton(
                    key: const Key('home-thought-share-button'),
                    label: HomeThoughtCard.shareLabel,
                    enabled: canOpen,
                    onTap: () {
                      if (canOpen) unawaited(_open());
                    },
                  ),
                  if (shared != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      shared,
                      key: const Key('home-thought-shared-count'),
                      textAlign: TextAlign.center,
                      style: AuryelText.body(
                        fontSize: 11.5,
                        color: AuryelColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Pastille ronde d'une application de partage.
class _ShareTargetButton extends StatelessWidget {
  const _ShareTargetButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 44,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Ink(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AuryelColors.backgroundDeep.withValues(alpha: 0.45),
            border: Border.all(color: AuryelColors.hairlineGold),
          ),
          child: Center(
            child: PhosphorIcon(
              icon,
              size: size * 0.45,
              color: AuryelColors.goldLight,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Attente de la pensée : trois traits discrets à la place du texte.
class _PhraseSkeleton extends StatelessWidget {
  const _PhraseSkeleton();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final w in const [220.0, 180.0, 120.0])
        Container(
          width: w,
          height: 14,
          margin: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: AuryelColors.glassBorder,
            borderRadius: BorderRadius.circular(7),
          ),
        ),
    ],
  );
}
