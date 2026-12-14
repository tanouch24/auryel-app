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
import 'icones_gravees.dart';
import 'home_machine_tile.dart';
import 'tuiles_animees.dart';
import '../screens/carte_du_jour_screen.dart';

import '../data/heure_paris.dart';
import '../data/tirages_du_jour.dart';

/// Rangée de pastilles fines sous la carte du guide (24/10/2026 : ciel du
/// jour + oui / non, ou énergie du jour seule sur iPhone) : chacune ouvre le
/// détail existant.
class HomeDailyTilesRow extends StatefulWidget {
  const HomeDailyTilesRow({super.key, required this.tiles});

  final List<Widget> tiles;

  @override
  State<HomeDailyTilesRow> createState() => _HomeDailyTilesRowState();
}

class _HomeDailyTilesRowState extends State<HomeDailyTilesRow> {
  /// La tuile Machine des Arcanes n'existe que si le serveur le dit : elle
  /// le fait savoir ici. Visible, elle a exactement la même largeur que ses
  /// voisines (la gouttière est hors de l'emplacement, comme pour elles) ;
  /// absente, elle ne laisse ni emplacement ni gouttière.
  final ValueNotifier<bool> _machineVisible = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _machineVisible.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tiles = widget.tiles;
    return HomeMachineVisibilite(
      visible: _machineVisible,
      child: ValueListenableBuilder<bool>(
        valueListenable: _machineVisible,
        builder: (context, machine, _) => Row(
          key: const Key('home-daily-tiles'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0)
                SizedBox(
                  width: tiles[i] is HomeMachineTile && !machine ? 0 : 10,
                ),
              Expanded(
                flex: tiles[i] is HomeMachineTile && !machine ? 0 : 1,
                child: tiles[i],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pastille fine (24/10/2026, tout l'accueil tient sans défiler) : icône,
/// titre et extrait sur une ligne chacun, chevron discret.
class HomeDailyTile extends StatelessWidget {
  const HomeDailyTile({
    super.key,
    required this.icone,
    required this.title,
    required this.snippet,
    required this.onTap,
    this.loading = false,
    this.semanticsLabel,
    this.fond,
    this.pastille,
  });

  /// Court repère en haut de la vignette à fond (« Reviens demain »).
  final String? pastille;

  /// Fond animé (vidéo, carte, animation) : remplace l'icône (19/11/2026).
  final Widget? fond;

  final IconeAuryel icone;
  final String title;
  final String snippet;
  final VoidCallback? onTap;
  final bool loading;
  final String? semanticsLabel;

  static const double height = 48;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // 11/11/2026 (maquette écran 6) : trois vignettes côte à côte -> icône
    // au-dessus, titre dessous sur deux lignes, sans extrait.
    builder: (context, box) =>
        box.maxWidth < 150 ? _vertical(context) : _horizontal(context),
  );

  Widget _vertical(BuildContext context) {
    final radius = BorderRadius.circular(18);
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
          child: fond != null
              ? _avecFond(radius)
              : Ink(
                  height: 104,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(color: AuryelColors.hairlineGold),
                    color: AuryelColors.glassSurface,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconeGravee(
                        icone,
                        taille: 26,
                        couleur: AuryelColors.goldLight,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AuryelText.body(
                          fontSize: 14,
                          height: 1.2,
                          color: AuryelColors.textCream,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _avecFond(BorderRadius radius) => Container(
    height: 104,
    foregroundDecoration: BoxDecoration(
      borderRadius: radius,
      border: Border.all(color: AuryelColors.hairlineGold),
    ),
    child: ClipRRect(
      borderRadius: radius,
      child: Stack(
        fit: StackFit.expand,
        children: [
          fond!,
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.45, 1],
                colors: [Color(0x00000000), Color(0xCC0B0816)],
              ),
            ),
          ),
          // Après le dégradé : l'étiquette a son propre fond, lisible sur
          // une carte claire.
          if (pastille != null)
            Positioned(
              top: 6,
              left: 4,
              right: 4,
              // Rétrécit au lieu de couper (tuile étroite, gros caractères).
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topLeft,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xCC0B0816),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    child: Text(
                      pastille!,
                      key: const Key('tuile-pastille'),
                      maxLines: 1,
                      style: AuryelText.body(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AuryelText.body(
                  fontSize: 13.5,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  /// Vignette seule sur la largeur (iPhone : la carte du jour) : le carré
  /// animé à gauche, le titre et l'invitation à droite.
  Widget _largeAvecFond(BorderRadius radius) => SizedBox(
    height: 96,
    child: Ink(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: AuryelColors.hairlineGold),
        color: AuryelColors.glassSurface,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.horizontal(left: radius.topLeft),
            child: SizedBox(width: 96, height: 96, child: fond),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AuryelText.displaySerif(fontSize: 21),
                ),
                const SizedBox(height: 2),
                Flexible(
                  child: Text(
                    snippet,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AuryelText.body(
                      fontSize: 13,
                      color: AuryelColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(right: 12),
            child: Icon(Icons.chevron_right, color: AuryelColors.goldLight),
          ),
        ],
      ),
    ),
  );

  Widget _horizontal(BuildContext context) {
    final radius = BorderRadius.circular(18);
    if (fond != null) {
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
            child: _largeAvecFond(radius),
          ),
        ),
      );
    }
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
            padding: const EdgeInsets.fromLTRB(9, 0, 8, 0),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: AuryelColors.hairlineGold),
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  AuryelColors.haloViolet.withValues(alpha: 0.22),
                  AuryelColors.glassSurface,
                ],
              ),
            ),
            child: Row(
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
                  child: IconeGravee(
                    icone,
                    taille: 19,
                    couleur: AuryelColors.goldLight,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AuryelText.body(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AuryelColors.textCream,
                        ),
                      ),
                      const SizedBox(height: 1),
                      if (loading)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          height: 7,
                          width: 56,
                          decoration: BoxDecoration(
                            color: AuryelColors.glassBorder,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        )
                      else
                        Text(
                          snippet,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AuryelText.quote(
                            fontSize: 14,
                            color: AuryelColors.textSecondary,
                          ).copyWith(height: 1.1),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                PhosphorIcon(
                  PhosphorIconsRegular.caretRight,
                  size: 13,
                  color: AuryelColors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Vignette « Tirage oui / non » : ouvre l'écran existant. Une fois la
/// question du jour posée, elle affiche la réponse (02/12/2026).
class HomeYesNoTile extends StatefulWidget {
  const HomeYesNoTile({super.key});

  @override
  State<HomeYesNoTile> createState() => _HomeYesNoTileState();
}

class _HomeYesNoTileState extends State<HomeYesNoTile> {
  String? _verdict;

  @override
  void initState() {
    super.initState();
    TiragesDuJour.changements.addListener(_lire);
    _lire();
  }

  @override
  void dispose() {
    TiragesDuJour.changements.removeListener(_lire);
    super.dispose();
  }

  Future<void> _lire() async {
    String? v;
    try {
      v = await YesNoQuota.verdictDuJour();
    } catch (_) {}
    if (mounted && v != _verdict) setState(() => _verdict = v);
  }

  static String? _libelle(String? v) => switch (v) {
    'oui' => 'Réponse du jour : oui',
    'non' => 'Réponse du jour : non',
    'pas_encore' => 'Réponse du jour : pas encore',
    _ => null,
  };

  @override
  Widget build(BuildContext context) => HomeDailyTile(
    key: const Key('home-yes-no-tile'),
    icone: IconeAuryel.ouiNon,
    fond: const OuiNonAnime(),
    title: 'Oui ou non',
    snippet: _libelle(_verdict) ?? 'Une question, une carte',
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
  const HomeThoughtCard({
    super.key,
    this.repository,
    this.tracker,
    this.compactShare = false,
  });

  /// Injecté par les tests ; sinon le contenu distant / le pack local.
  final DailyThoughtRepository? repository;

  /// Injecté par les tests ; sinon le compteur local des jours partagés.
  final DailyShareTracker? tracker;

  /// Accueil tourné vers la consultation (01/11/2026) : la carte reste
  /// visible avec la phrase entière, mais le partage passe au second plan
  /// (bouton en contour, sans icônes ni invitation) pour laisser le seul
  /// bouton doré à la consultation.
  final bool compactShare;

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
    final n = heureParis();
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
    if (widget.compactShare) return _compactCard(distress: distress);
    final t = _thought;
    final canOpen = t != null && !distress;
    final radius = BorderRadius.circular(26);
    final shared = HomeThoughtCard.sharedLine(_sharedDays);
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
      child: LayoutBuilder(
        builder: (context, box) {
          final plan = _ThoughtCardPlan.compute(
            context,
            box: box,
            phrase: t?.phrase,
            share: !distress,
            sharedLine: shared != null,
          );
          final bounded = box.hasBoundedHeight;
          final phrase = t == null
              ? const _PhraseSkeleton()
              : Text(
                  t.phrase,
                  key: const Key('home-thought-phrase'),
                  textAlign: TextAlign.center,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: _ThoughtCardPlan.phraseStyle(plan.font),
                );
          final body = Padding(
            padding: const EdgeInsets.fromLTRB(
              _ThoughtCardPlan.hPad,
              _ThoughtCardPlan.bodyTop,
              _ThoughtCardPlan.hPad,
              _ThoughtCardPlan.bodyBottom,
            ),
            child: Column(
              mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const IconeGravee(
                      IconeAuryel.citation,
                      taille: 12,
                      couleur: AuryelColors.gold,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      HomeThoughtCard.overline,
                      style: AuryelText.overline(color: AuryelColors.gold)
                          .copyWith(fontSize: 10, letterSpacing: 2.6),
                    ),
                  ],
                ),
                const SizedBox(height: _ThoughtCardPlan.overlineGap),
                if (bounded)
                  // La phrase occupe la place libre, centrée ; réduite
                  // seulement si elle ne tient vraiment pas.
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(width: plan.phraseWidth, child: phrase),
                      ),
                    ),
                  )
                else
                  phrase,
                if (plan.ornament) ...[
                  const SizedBox(height: _ThoughtCardPlan.ornamentGap),
                  const StarOrnament(),
                ],
              ],
            ),
          );
          return Column(
            mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Corps de la carte : ouvre la feuille de la pensée.
              _flex(
                bounded,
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
                      child: body,
                    ),
                  ),
                ),
              ),
              if (!distress)
                Padding(
                  key: const Key('home-thought-share'),
                  padding: const EdgeInsets.fromLTRB(
                    _ThoughtCardPlan.hPad,
                    0,
                    _ThoughtCardPlan.hPad,
                    _ThoughtCardPlan.shareBottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (plan.invitation) ...[
                        Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(
                                text: '${HomeThoughtCard.invitation} ',
                              ),
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: IconeGravee(
                                  IconeAuryel.mainCoeur,
                                  taille: 13,
                                  couleur: AuryelColors.gold,
                                ),
                              ),
                            ],
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AuryelText.body(
                            fontSize: plan.narrow ? 12.5 : 13,
                            fontWeight: FontWeight.w500,
                            color: AuryelColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: _ThoughtCardPlan.invitationGap),
                      ],
                      if (plan.icons) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (
                              var i = 0;
                              i < HomeThoughtCard.shareTargets.length;
                              i++
                            ) ...[
                              if (i > 0)
                                const SizedBox(width: _ThoughtCardPlan.iconGap),
                              _ShareTargetButton(
                                icon: HomeThoughtCard.shareTargets[i].$1,
                                label:
                                    'Partager sur '
                                    '${HomeThoughtCard.shareTargets[i].$2}',
                                size: plan.iconSize,
                                onTap: canOpen ? _open : null,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: _ThoughtCardPlan.iconsGap),
                      ],
                      AuryelGoldButton(
                        key: const Key('home-thought-share-button'),
                        label: HomeThoughtCard.shareLabel,
                        height: _ThoughtCardPlan.buttonHeight,
                        enabled: canOpen,
                        onTap: () {
                          if (canOpen) unawaited(_open());
                        },
                      ),
                      if (plan.sharedLine && shared != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          shared,
                          key: const Key('home-thought-shared-count'),
                          textAlign: TextAlign.center,
                          maxLines: 1,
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
          );
        },
      ),
    );
  }

  static Widget _flex(bool bounded, Widget child) =>
      bounded ? Expanded(child: child) : child;

  /// Version compacte (accueil tourné vers la consultation) : la phrase
  /// entière à gauche, un bouton rond « Partager » en contour à droite.
  Widget _compactCard({required bool distress}) {
    final t = _thought;
    final canOpen = t != null && !distress;
    final radius = BorderRadius.circular(22);
    return Container(
      key: const Key('home-daily-phrase'),
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: AuryelColors.hairlineGold),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AuryelColors.haloViolet.withValues(alpha: 0.26),
            AuryelColors.surface.withValues(alpha: 0.55),
          ],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final bounded = box.hasBoundedHeight;
          final roomy = bounded && box.maxHeight >= 150;
          final phrase = t == null
              ? const _PhraseSkeleton()
              : Text(
                  t.phrase,
                  key: const Key('home-thought-phrase'),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: _ThoughtCardPlan.phraseStyle(roomy ? 20 : 16.5),
                );
          final text = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const IconeGravee(
                    IconeAuryel.citation,
                    taille: 11,
                    couleur: AuryelColors.gold,
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      HomeThoughtCard.overline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.overline(color: AuryelColors.gold)
                          .copyWith(fontSize: 9.5, letterSpacing: 2.4),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              phrase,
            ],
          );
          return Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              key: const Key('home-thought-body'),
              borderRadius: radius,
              onTap: canOpen ? _open : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: bounded
                          ? Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: SizedBox(
                                  width: box.maxWidth - 16 - 12 - 12 - 58,
                                  child: text,
                                ),
                              ),
                            )
                          : text,
                    ),
                    if (!distress) ...[
                      const SizedBox(width: 12),
                      _CompactShareButton(
                        key: const Key('home-thought-share-button'),
                        onTap: canOpen ? () => unawaited(_open()) : null,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Ce que la carte affiche selon la hauteur dont elle dispose : tout quand
/// la place le permet ; sinon on retire, dans l'ordre, le compteur,
/// l'ornement, on réduit un peu la phrase, puis les icônes et enfin
/// l'invitation. Le bouton « Partager la pensée » reste toujours visible.
class _ThoughtCardPlan {
  const _ThoughtCardPlan({
    required this.font,
    required this.phraseWidth,
    required this.ornament,
    required this.invitation,
    required this.icons,
    required this.sharedLine,
    required this.iconSize,
    required this.narrow,
  });

  final double font;
  final double phraseWidth;
  final bool ornament;
  final bool invitation;
  final bool icons;
  final bool sharedLine;
  final double iconSize;
  final bool narrow;

  static const double hPad = 20;
  static const double bodyTop = 14;
  static const double bodyBottom = 10;
  static const double overlineGap = 10;
  static const double ornamentGap = 12;
  static const double invitationGap = 8;
  static const double iconGap = 10;
  static const double iconsGap = 10;
  static const double buttonHeight = 46;
  static const double shareBottom = 14;

  static TextStyle phraseStyle(double font) => AuryelText.displaySerif(
    fontSize: font,
    weight: 500,
    color: AuryelColors.textCream,
    height: 1.2,
  );

  static _ThoughtCardPlan compute(
    BuildContext context, {
    required BoxConstraints box,
    required String? phrase,
    required bool share,
    required bool sharedLine,
  }) {
    final width = box.maxWidth;
    final narrow = width < 330;
    final phraseWidth = width - 2 * hPad - 2;
    final n = HomeThoughtCard.shareTargets.length;
    final iconSize = ((phraseWidth - iconGap * (n - 1)) / n).clamp(30.0, 36.0);
    // Phrase plus grande sur grand écran, un peu plus petite si elle est
    // longue (le pack va jusqu'à ~100 signes).
    final len = phrase?.length ?? 60;
    var base = width >= 380 ? 24.0 : (width >= 340 ? 22.0 : 21.0);
    if (len > 90) {
      base -= 2;
    } else if (len > 70) {
      base -= 1;
    }
    final scaler = MediaQuery.textScalerOf(context);

    double phraseH(double font) {
      if (phrase == null) return 3 * 26;
      final tp = TextPainter(
        text: TextSpan(text: phrase, style: phraseStyle(font)),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 4,
        textScaler: scaler,
      )..layout(maxWidth: phraseWidth);
      // Jamais d'ellipse : une taille qui dépasse 4 lignes est écartée.
      final h = tp.didExceedMaxLines ? double.infinity : tp.height;
      tp.dispose();
      return h;
    }

    _ThoughtCardPlan plan(
      double font, {
      bool ornament = true,
      bool invitation = true,
      bool icons = true,
      bool counter = true,
    }) => _ThoughtCardPlan(
      font: font,
      phraseWidth: phraseWidth,
      ornament: ornament,
      invitation: share && invitation,
      icons: share && icons,
      sharedLine: share && counter && sharedLine,
      iconSize: iconSize,
      narrow: narrow,
    );

    if (!box.hasBoundedHeight) return plan(base);
    // Marge de confort : la carte ne doit jamais paraître tassée.
    const comfort = 12.0;

    double need(_ThoughtCardPlan p) {
      var h =
          bodyTop +
          scaler.scale(14) +
          overlineGap +
          phraseH(p.font) +
          bodyBottom;
      if (p.ornament) h += ornamentGap + 14;
      if (share) h += buttonHeight + shareBottom;
      if (p.invitation) h += scaler.scale(18) + invitationGap;
      if (p.icons) h += p.iconSize + iconsGap;
      if (p.sharedLine) h += 8 + scaler.scale(15);
      return h;
    }

    final candidates = [
      // Grand écran : la phrase grandit pour remplir la carte.
      plan(base + 6),
      plan(base + 3),
      plan(base),
      plan(base, counter: false),
      plan(base, counter: false, ornament: false),
      plan(base - 2, counter: false, ornament: false),
      plan(base - 2, counter: false, ornament: false, icons: false),
      plan(
        base - 3,
        counter: false,
        ornament: false,
        icons: false,
        invitation: false,
      ),
    ];
    for (final p in candidates) {
      if (need(p) + comfort <= box.maxHeight) return p;
    }
    return candidates.last;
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

/// Bouton rond « Partager » en contour doré (accueil tourné vers la
/// consultation : l'or plein reste réservé au bouton du guide).
class _CompactShareButton extends StatelessWidget {
  const _CompactShareButton({super.key, required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: HomeThoughtCard.shareLabel,
    excludeSemantics: true,
    child: SizedBox(
      width: 58,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Ink(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AuryelColors.gold.withValues(alpha: 0.08),
                  border: Border.all(
                    color: AuryelColors.gold.withValues(alpha: 0.65),
                  ),
                ),
                child: const Center(
                  child: IconeGravee(
                    IconeAuryel.partager,
                    taille: 18,
                    couleur: AuryelColors.goldLight,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Partager',
            maxLines: 1,
            style: AuryelText.body(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
            ),
          ),
        ],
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

/// Vignette « Ta carte du jour » (11/11/2026, maquette écran 6) : ouvre le
/// tirage du jour, gratuit pour tous (un par jour, sans IA), qui propose en
/// fin de tirage « Créer ma carte du jour ». Le Tarot de l'Explorer, lui,
/// est réservé à Premium (sauf jour où il est l'expérience offerte).
class HomeCardOfDayTile extends StatelessWidget {
  const HomeCardOfDayTile({super.key});

  @override
  Widget build(BuildContext context) => HomeDailyTile(
    key: const Key('home-card-of-day-tile'),
    icone: IconeAuryel.carteDuJour,
    fond: const CarteFlottante(),
    title: 'Ta carte du jour',
    snippet: 'Tire ta carte du jour.',
    semanticsLabel: 'Ta carte du jour',
    onTap: () => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const CarteDuJourScreen())),
  );
}
