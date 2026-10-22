import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../data/content_repository.dart';
import '../data/daily_share_tracker.dart';
import '../data/daily_thought.dart';
import '../data/thought_widget_sync.dart';
import '../screens/yes_no_screen.dart';
import '../state/auryel_state.dart';
import '../theme/auryel_theme.dart';
import 'daily_message_sheet.dart';

/// Rangée unique de 3 vignettes compactes sous la carte du guide
/// (22/10/2026) : chacune ouvre le détail existant.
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

/// Vignette « Pensée du jour » : ouvre la feuille partageable existante
/// (« Donne de la force à tes amis » : TikTok, Instagram, WhatsApp…).
class HomeThoughtTile extends StatefulWidget {
  const HomeThoughtTile({super.key, this.repository});

  /// Injecté par les tests ; sinon le contenu distant / le pack local.
  final DailyThoughtRepository? repository;

  @override
  State<HomeThoughtTile> createState() => _HomeThoughtTileState();
}

class _HomeThoughtTileState extends State<HomeThoughtTile>
    with WidgetsBindingObserver {
  late final DailyThoughtRepository _repo =
      widget.repository ?? DailyThoughtRepository();
  final DailyShareTracker _tracker = DailyShareTracker();
  ContentRepository? _content;
  bool _bootstrapped = false;
  DailyThought? _thought;
  DateTime? _loadedDay;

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

  @override
  Widget build(BuildContext context) {
    if (_loadedDay != null && _loadedDay != _today) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    }
    final t = _thought;
    return HomeDailyTile(
      key: const Key('home-daily-phrase'),
      icon: PhosphorIconsRegular.quotes,
      title: 'Pensée du jour',
      snippet: t?.phrase ?? '',
      loading: t == null,
      semanticsLabel: 'Pensée du jour, à partager',
      onTap: t == null
          ? null
          : () => showDailyThoughtSheet(context, thought: t, tracker: _tracker),
    );
  }
}
