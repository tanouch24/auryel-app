import '../../analytics/journey.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../analytics/first_party_analytics.dart';
import '../../data/ai_consent_store.dart';
import '../../data/birth_date_parser.dart';
import '../../data/discovery_quiz.dart';
import '../../data/gender_prefs.dart';
import '../../data/personality_sketch.dart';
import '../../data/portrait_variant.dart';
import '../../state/auryel_state.dart';
import '../../theme/auryel_theme.dart';
import '../../web/wa_arrival.dart';
import '../../widgets/advisors_carousel.dart';
import '../../widgets/birth_date_input_formatter.dart';
import '../../widgets/gold_button.dart';
import '../../widgets/gender_choice.dart';
import '../../widgets/premium_decor.dart';
import '../../widgets/quiz_widgets.dart';
import '../advisor_chooser_screen.dart';
import 'first_name_screen.dart' show WaInviteBanner;
import 'guide_assignment_entry_screen.dart';
import 'quiz_consent_screen.dart';
import '../../widgets/icones_gravees.dart';
import '../../config/app_mode.dart';

/// Étapes du quiz de découverte, dans l'ordre. [sign] n'existe qu'en mode
/// astro (Android, web) : jamais en mode Bien-être (iPhone).
enum QuizStep { name, birth, sign, theme, followUp, mood, expectation, guide }

/// Nombre d'unités de la barre de progression : 7 questions + l'accord.
const int kQuizProgressUnits = 6;

/// Quiz de découverte (22/10/2026) — remplace l'écran d'identité unique pour
/// une arrivée normale (l'arrivée WhatsApp garde [FirstNameScreen]).
///
/// Une question par écran, grandes cartes, moins d'une minute :
/// prénom (+ genre) -> date de naissance (-> signe révélé, astro seulement)
/// -> ce qui t'amène -> question de suite -> humeur -> attente -> guide
/// recommandé. Ensuite : accord IA + 18 ans ([QuizConsentScreen]), puis la
/// création du compte ([GuideAssignmentEntryScreen], inchangée) et les
/// activations.
///
/// RÈGLE 18+ : une date < 18 ans laisse « Continuer » désactivé et n'écrit
/// rien ([kMinimumAgeMessage]).
class DiscoveryQuizScreen extends StatefulWidget {
  const DiscoveryQuizScreen({
    super.key,
    this.initialStep,
    this.initialAnswers,
    this.wellbeing,
    this.searchDuration = const Duration(milliseconds: 3600),
  });

  /// Tests / captures : étape et réponses de départ.
  @visibleForTesting
  final QuizStep? initialStep;
  @visibleForTesting
  final QuizAnswers? initialAnswers;

  /// Force le mode (tests) ; sinon [quizWellbeingMode].
  final bool? wellbeing;

  /// Durée de l'animation « On cherche ton guide… ».
  final Duration searchDuration;

  @override
  State<DiscoveryQuizScreen> createState() => _DiscoveryQuizScreenState();
}

class _DiscoveryQuizScreenState extends State<DiscoveryQuizScreen>
    with SingleTickerProviderStateMixin {
  late final bool _wellbeing = widget.wellbeing ?? quizWellbeingMode;
  late QuizAnswers _answers =
      widget.initialAnswers ??
      QuizAnswers(mode: _wellbeing ? 'wellbeing' : 'astro');

  final _nameCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  DateTime? _parsed;
  String? _genre;
  bool _prefilled = false;
  bool _busy = false;

  QuizStep _step = QuizStep.name;
  bool _forward = true;

  /// Guide : recherche animée, puis révélation.
  late final AnimationController _search = AnimationController(
    vsync: this,
    duration: widget.searchDuration,
  );
  bool _guideRevealed = false;
  AdvisorInfo? _recommended;
  AdvisorInfo? _chosen;

  /// Choix en cours d'animation (évite un double appui pendant l'avance).
  bool _advancing = false;

  /// 09/11/2026 (audit ChatGPT, arrivée par une pub) : signe, humeur et
  /// attentes retirés du parcours, le premier message passe avant. Leurs
  /// écrans restent dans le code (accès direct par `initialStep`).
  List<QuizStep> get _order => [
    QuizStep.name,
    QuizStep.birth,
    QuizStep.theme,
    QuizStep.followUp,
    QuizStep.guide,
  ];

  double get _progress {
    final questions = _order.where((s) => s != QuizStep.sign).toList();
    final step = _step == QuizStep.sign ? QuizStep.birth : _step;
    return (questions.indexOf(step) + 1) / kQuizProgressUnits;
  }

  @override
  void initState() {
    super.initState();
    _step = widget.initialStep ?? QuizStep.name;
    if (_wellbeing && _step == QuizStep.sign) _step = QuizStep.theme;
    _search.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _guideRevealed = true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    // Reprise (retour arrière, app relancée) : jamais de vide.
    final state = AuryelStateScope.of(context);
    final name = state.firstName;
    if (name != null && name.trim().isNotEmpty) _nameCtrl.text = name;
    final birth = state.birthDate;
    if (birth != null) {
      _dateCtrl.text = formatBirthDateFr(birth);
      _parsed = parseBirthDate(_dateCtrl.text);
    }
    final saved = state.quizAnswers;
    if (widget.initialAnswers == null &&
        saved != null &&
        saved.wellbeing == _wellbeing) {
      _answers = saved;
    }
    final waName = WaArrival.invite.value?.firstName;
    if (waName != null && _nameCtrl.text.trim().isEmpty) {
      _nameCtrl.text = waName;
    }
    GenderPrefs.load().then((v) {
      if (mounted && v != null && _genre == null) setState(() => _genre = v);
    });
    if (_step == QuizStep.guide) _prepareGuide();
    _trackStep(_step);
  }

  /// Parcours (03/11/2026) : question du quiz atteinte.
  void _trackStep(QuizStep step) =>
      Journey.step('quiz:${step.name}', _order.indexOf(step) + 1);

  @override
  void dispose() {
    _signTimer?.cancel();
    _search.dispose();
    _nameCtrl.dispose();
    _dateCtrl.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Navigation
  // -------------------------------------------------------------------------

  void _go(QuizStep step) {
    if (!mounted) return;
    final order = _order;
    FocusScope.of(context).unfocus();
    setState(() {
      _forward = order.indexOf(step) >= order.indexOf(_step);
      _step = step;
      _advancing = false;
    });
    _trackStep(step);
    _signTimer?.cancel();
    // Le signe s'annonce puis on avance tout seul (écran presque vide).
    if (step == QuizStep.sign && _forward) {
      _signTimer = Timer(const Duration(milliseconds: 1600), () {
        if (mounted && _step == QuizStep.sign) _next();
      });
    }
    if (step == QuizStep.guide) _prepareGuide();
  }

  void _next() {
    final order = _order;
    final i = order.indexOf(_step);
    if (i >= 0 && i < order.length - 1) _go(order[i + 1]);
  }

  void _back() {
    final order = _order;
    final i = order.indexOf(_step);
    if (i > 0) _go(order[i - 1]);
  }

  Timer? _signTimer;

  /// Choix sur une carte : on montre la sélection, puis on avance.
  void _pickThen(VoidCallback apply) {
    if (_advancing) return;
    setState(() {
      apply();
      _advancing = true;
    });
    final from = _step;
    Future<void>.delayed(const Duration(milliseconds: 340), () {
      if (mounted && _step == from) _next();
    });
  }

  // -------------------------------------------------------------------------
  // Étapes « identité »
  // -------------------------------------------------------------------------

  bool get _tooYoung => _parsed != null && !meetsMinimumAge(_parsed!);
  bool get _dateValid => _parsed != null && !_tooYoung;

  Future<void> _pickFromCalendar() async {
    final now = DateTime.now();
    final result = await showDatePicker(
      context: context,
      initialDate: _parsed ?? DateTime(now.year - 25),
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
    if (result == null) return;
    _dateCtrl.text = formatBirthDateFr(result);
    setState(() => _parsed = parseBirthDate(_dateCtrl.text));
  }

  Future<void> _saveIdentity() async {
    final name = _nameCtrl.text.trim();
    final date = _parsed;
    // Refus propre : rien n'est écrit, aucune navigation.
    if (_busy || name.isEmpty || date == null || !meetsMinimumAge(date)) {
      return;
    }
    _busy = true;
    FocusScope.of(context).unfocus();
    final state = AuryelStateScope.of(context);
    final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);
    await state.setFirstName(name);
    await state.setBirthDate(date);
    if (_genre != null) await GenderPrefs.save(_genre!);
    unawaited(analytics?.log('identity_completed'));
    _busy = false;
    if (!mounted) return;
    _answers = _answers.copyWith(sign: _wellbeing ? null : zodiacSignFor(date));
    _next();
  }

  // -------------------------------------------------------------------------
  // Guide recommandé
  // -------------------------------------------------------------------------

  void _prepareGuide() {
    // Arrivée WhatsApp : le guide de la conversation reste celui proposé.
    final wa = WaArrival.invite.value;
    final waAdvisor = wa == null ? null : advisorByGuideKey(wa.guideKey);
    final advisor =
        waAdvisor ??
        advisorByGuideKey(recommendGuideKey(_answers)) ??
        kAdvisors.first;
    _recommended = advisor;
    _chosen ??= advisor;
    if (_guideRevealed || _search.isAnimating) return;
    // Animations réduites (réglage d'accessibilité) : état final direct.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _search.value = 1;
      _guideRevealed = true;
      return;
    }
    _search.forward(from: 0);
  }

  Future<void> _chooseOther() async {
    final picked = await Navigator.of(context).push<AdvisorInfo>(
      MaterialPageRoute(
        builder: (routeContext) => AdvisorChooserScreen(
          currentName: _chosen?.name,
          onPick: (a) => Navigator.of(routeContext).pop(a),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _chosen = picked);
  }

  Future<void> _finish() async {
    final advisor = _chosen;
    if (_busy || advisor == null) return;
    _busy = true;
    final state = AuryelStateScope.of(context);
    final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);
    final navigator = Navigator.of(context);
    final birth = state.birthDate;
    final answers = _answers.copyWith(
      recommendedGuide: _recommended?.guideKey,
      chosenGuide: advisor.guideKey,
      sign: _wellbeing || birth == null ? null : zodiacSignFor(birth),
      answeredAt: DateTime.now(),
    );
    _answers = answers;
    await state.setQuizAnswers(answers);
    final keepVariant =
        state.selectedAdvisor == advisor.name &&
        state.portraitVariantId != null;
    await state.setAssignment(
      advisorName: advisor.name,
      variantId: keepVariant
          ? state.portraitVariantId!
          : (defaultPortraitVariantId(advisor.guideKey) ??
                portraitVariantFor(advisor.guideKey, null)!.id),
    );
    await state.markGuideRevealed();
    unawaited(
      analytics?.log(
        'quiz_completed',
        properties: {
          'mode': answers.mode,
          'theme': ?answers.theme,
          'advisor_id': advisor.guideKey,
          'recommended': advisor.guideKey == _recommended?.guideKey,
        },
      ),
    );
    final consented = await AiConsentStore.hasConsented();
    _busy = false;
    if (!mounted) return;
    Route<void> assignment() => MaterialPageRoute<void>(
      builder: (_) => const GuideAssignmentEntryScreen(),
    );
    if (consented) {
      unawaited(navigator.push(assignment()));
      return;
    }
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (routeContext) => QuizConsentScreen(
            progress: 1,
            onBack: () => Navigator.of(routeContext).pop(),
            onAccepted: () => navigator.pushReplacement(assignment()),
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Construction
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final canBack = _order.indexOf(_step) > 0;
    return PopScope(
      canPop: !canBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: QuizShell(
        progress: _progress,
        onBack: canBack ? _back : null,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            final incoming = child.key == ValueKey(_pageKey);
            final dx = (incoming == _forward ? 1 : -1) * 0.06;
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: Offset(dx, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: KeyedSubtree(key: ValueKey(_pageKey), child: _page()),
        ),
      ),
    );
  }

  String get _pageKey => _step.name;

  String get _firstName => _nameCtrl.text.trim();

  Widget _page() {
    switch (_step) {
      case QuizStep.name:
        return _namePage();
      case QuizStep.birth:
        return _birthPage();
      case QuizStep.sign:
        return _signPage();
      case QuizStep.theme:
        return _themePage();
      case QuizStep.followUp:
        return _followUpPage();
      case QuizStep.mood:
        return _moodPage();
      case QuizStep.expectation:
        return _expectationPage();
      case QuizStep.guide:
        return _guideStepPage();
    }
  }

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: AuryelText.displaySerif(
      fontSize: 26,
      color: AuryelColors.textMuted,
    ),
    enabledBorder: const UnderlineInputBorder(
      borderSide: BorderSide(color: AuryelColors.hairlineGold),
    ),
    focusedBorder: const UnderlineInputBorder(
      borderSide: BorderSide(color: AuryelColors.goldLight, width: 1.5),
    ),
  );

  TextStyle get _fieldStyle => AuryelText.displaySerif(fontSize: 28);

  Widget _namePage() {
    return QuizPage(
      title: 'Comment veux-tu qu’on t’appelle ?',
      subtitle: coachText('C’est ainsi que ton guide te parlera.'),
      ctaKey: const Key('quiz-name-continue'),
      ctaLabel: 'Continuer',
      ctaEnabled: _firstName.isNotEmpty,
      onCta: () => _go(QuizStep.birth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ValueListenableBuilder<WaInvite?>(
            valueListenable: WaArrival.invite,
            builder: (_, invite, _) => WaInviteBanner(invite: invite),
          ),
          TextField(
            key: const Key('quiz-first-name'),
            controller: _nameCtrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            style: _fieldStyle,
            cursorColor: AuryelColors.goldLight,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (_firstName.isNotEmpty) _go(QuizStep.birth);
            },
            decoration: _decoration('Ton prénom'),
          ),
          const SizedBox(height: 30),
          Text(
            'Tu es',
            style: AuryelText.body(
              fontSize: 13,
              color: AuryelColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          GenderChoice(
            value: _genre,
            onChanged: (v) => setState(() => _genre = v),
          ),
          const SizedBox(height: 8),
          Text(
            coachText('Pour que ton guide te parle au bon accord.'),
            style: AuryelText.body(fontSize: 12, color: AuryelColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _birthPage() {
    final raw = _dateCtrl.text.trim();
    final showError = raw.isNotEmpty && _parsed == null;
    return QuizPage(
      title: _firstName.isEmpty
          ? 'Ta date de naissance'
          : 'Ta date de naissance, $_firstName ?',
      subtitle: _wellbeing
          ? coachText('Elle reste entre toi et ton guide.')
          : 'Ton signe en dit déjà beaucoup sur toi.',
      ctaKey: const Key('quiz-birth-continue'),
      ctaLabel: 'Continuer',
      ctaEnabled: _dateValid,
      onCta: _saveIdentity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('quiz-birth-date'),
                  controller: _dateCtrl,
                  autofocus: true,
                  keyboardType: TextInputType.datetime,
                  inputFormatters: const [BirthDateInputFormatter()],
                  textInputAction: TextInputAction.done,
                  style: _fieldStyle,
                  cursorColor: AuryelColors.goldLight,
                  onChanged: (v) => setState(() => _parsed = parseBirthDate(v)),
                  onSubmitted: (_) => _saveIdentity(),
                  decoration: _decoration('jj/mm/aaaa'),
                ),
              ),
              IconButton(
                tooltip: 'Choisir dans le calendrier',
                onPressed: _pickFromCalendar,
                icon: const PhosphorIcon(
                  PhosphorIconsLight.calendarBlank,
                  size: 24,
                  color: AuryelColors.goldLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_tooYoung)
            Text(
              kMinimumAgeMessage,
              key: const Key('quiz-minor'),
              style: AuryelText.body(
                fontSize: 13.5,
                height: 1.4,
                color: AuryelColors.textSecondary,
              ),
            )
          else if (_parsed != null)
            Text(
              'Date retenue : ${formatBirthDateFr(_parsed!)}',
              style: AuryelText.body(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
              ),
            )
          else if (showError)
            Text(
              'Vérifie ta date de naissance',
              style: AuryelText.body(
                fontSize: 13.5,
                color: AuryelColors.textMuted,
              ),
            ),
        ],
      ),
    );
  }

  Widget _signPage() {
    final birth = _parsed ?? AuryelStateScope.of(context).birthDate;
    final sign = birth == null ? null : zodiacSignFor(birth);
    if (sign == null) return _themePage();
    return QuizPage(
      centered: true,
      ctaKey: const Key('quiz-sign-continue'),
      ctaLabel: 'Continuer',
      onCta: _next,
      child: _SignReveal(
        sign: sign,
        glyph: kZodiacGlyphs[sign] ?? '',
        line: kZodiacRevealLines[sign] ?? '',
      ),
    );
  }

  Widget _themePage() {
    final themes = quizThemes(wellbeing: _wellbeing);
    Widget tile(int i, {bool wide = false}) {
      final o = themes[i];
      return QuizEntrance(
        index: i,
        child: SizedBox(
          height: wide ? 84 : 124,
          child: QuizTile(
            key: Key('quiz-theme-${o.id}'),
            wide: wide,
            label: o.label,
            icon: o.icon,
            selected: _answers.theme == o.id,
            onTap: () => _pickThen(() {
              if (_answers.theme != o.id) {
                _answers = _answers.copyWith(theme: o.id, clearSubTheme: true);
              }
            }),
          ),
        ),
      );
    }

    return QuizPage(
      title: _firstName.isEmpty
          ? 'Qu’est-ce qui t’amène ?'
          : 'Qu’est-ce qui t’amène, $_firstName ?',
      subtitle: 'Choisis ce qui compte le plus en ce moment.',
      child: Column(
        children: [
          for (var r = 0; r < themes.length; r += 2) ...[
            if (r > 0) const SizedBox(height: 12),
            if (r + 1 < themes.length)
              Row(
                children: [
                  Expanded(child: tile(r)),
                  const SizedBox(width: 12),
                  Expanded(child: tile(r + 1)),
                ],
              )
            else
              tile(r, wide: true),
          ],
        ],
      ),
    );
  }

  Widget _cards(
    List<QuizOption> options, {
    required String? selected,
    required String keyPrefix,
    required void Function(String id) onPick,
  }) {
    return Column(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          QuizEntrance(
            index: i,
            child: QuizChoiceCard(
              key: Key('$keyPrefix-${options[i].id}'),
              label: options[i].label,
              icon: options[i].icon,
              hint: options[i].hint,
              selected: selected == options[i].id,
              onTap: () => _pickThen(() => onPick(options[i].id)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _followUpPage() {
    final theme = _answers.theme;
    final options = theme == null ? const <QuizOption>[] : quizFollowUps(theme);
    return QuizPage(
      title: theme == null ? 'Dis-m’en un peu plus' : quizFollowUpTitle(theme),
      subtitle: coachText('Ton guide commencera par là.'),
      secondaryKey: const Key('quiz-skip'),
      secondaryLabel: 'Passer',
      onSecondary: _next,
      child: _cards(
        options,
        selected: _answers.subTheme,
        keyPrefix: 'quiz-sub',
        onPick: (id) => _answers = _answers.copyWith(subTheme: id),
      ),
    );
  }

  Widget _moodPage() {
    final mood = _answers.mood;
    return QuizPage(
      title: 'Comment tu te sens en ce moment ?',
      subtitle: 'Il n’y a pas de mauvaise réponse.',
      secondaryKey: const Key('quiz-skip'),
      secondaryLabel: 'Passer',
      onSecondary: _next,
      child: Column(
        children: [
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < kQuizMoods.length; i++)
                QuizEntrance(
                  index: i,
                  child: _MoodButton(
                    key: Key('quiz-mood-${i + 1}'),
                    option: kQuizMoods[i],
                    selected: mood == i + 1,
                    onTap: () => _pickThen(
                      () => _answers = _answers.copyWith(mood: i + 1),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 34),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: Text(
              mood == null ? ' ' : quizMoodEcho(mood),
              key: ValueKey(mood),
              textAlign: TextAlign.center,
              style: AuryelText.quote(
                fontSize: 21,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _expectationPage() {
    return QuizPage(
      title: coachText('Ce que tu attends de ton guide'),
      subtitle: 'Une seule réponse, la plus juste.',
      secondaryKey: const Key('quiz-skip'),
      secondaryLabel: 'Passer',
      onSecondary: _next,
      child: _cards(
        quizExpectations(wellbeing: _wellbeing),
        selected: _answers.expectation,
        keyPrefix: 'quiz-expect',
        onPick: (id) => _answers = _answers.copyWith(expectation: id),
      ),
    );
  }

  /// Étape 7 : roulette des dix guides qui ralentit et s'arrête sur le guide
  /// recommandé, puis la révélation apparaît sur place (une seule animation,
  /// sans coupure). Un appui saute à la fin ; « animations réduites » ->
  /// directement l'état final.
  Widget _guideStepPage() {
    final advisor = _chosen ?? _recommended ?? kAdvisors.first;
    final recommended = advisor.guideKey == _recommended?.guideKey;
    final compact = MediaQuery.sizeOf(context).height < 760;
    return AnimatedBuilder(
      animation: _search,
      builder: (context, _) {
        final t = _search.value;
        final searching = 1 - _interval(t, 0.62, 0.78);
        final reveal = _interval(t, 0.80, 1);
        final buttons = _interval(t, 0.90, 1);
        return QuizPage(
          centered: true,
          footer: IgnorePointer(
            ignoring: !_guideRevealed,
            child: Opacity(
              opacity: buttons,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AuryelGoldButton(
                    key: const Key('quiz-guide-continue'),
                    label: 'Continuer avec ${advisor.name}',
                    onTap: _finish,
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    key: const Key('quiz-guide-other'),
                    onPressed: _chooseOther,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(120, 44),
                    ),
                    child: Text(
                      coachText('Découvrir les autres guides'),
                      style: AuryelText.body(
                        fontSize: 14.5,
                        color: AuryelColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          child: GestureDetector(
            key: const Key('quiz-guide-roulette'),
            behavior: HitTestBehavior.opaque,
            // Appui pendant la roulette : on saute à la fin.
            onTap: _guideRevealed ? null : () => _search.value = 1,
            child: Column(
              children: [
                Opacity(
                  opacity: reveal,
                  child: Text(
                    recommended ? coachText('TON GUIDE') : 'TON CHOIX',
                    style: AuryelText.overline(color: AuryelColors.goldLight)
                        .copyWith(letterSpacing: 3),
                  ),
                ),
                const SizedBox(height: 8),
                _GuideRoulette(
                  progress: t,
                  targetKey: advisor.guideKey,
                  height: compact ? 250 : 290,
                ),
                const SizedBox(height: 14),
                Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    if (searching > 0)
                      Opacity(
                        opacity: searching,
                        child: Column(
                          children: [
                            Text(
                              coachText('On cherche ton guide…'),
                              textAlign: TextAlign.center,
                              style: AuryelText.displaySerif(fontSize: 32),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Tes réponses guident le choix.',
                              textAlign: TextAlign.center,
                              style: AuryelText.quote(fontSize: 18.5),
                            ),
                          ],
                        ),
                      ),
                    if (reveal > 0)
                      Opacity(
                        opacity: reveal,
                        child: Transform.translate(
                          offset: Offset(0, (1 - reveal) * 16),
                          child: Column(
                            children: [
                              Text(
                                advisor.specialty,
                                textAlign: TextAlign.center,
                                style: AuryelText.body(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 2.4,
                                  color: AuryelColors.goldLight,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                advisor.name,
                                key: const Key('quiz-guide-name'),
                                textAlign: TextAlign.center,
                                style: AuryelText.guideName(
                                  fontSize: compact ? 42 : 48,
                                ),
                              ),
                              const SizedBox(height: 12),
                              const SizedBox(width: 200, child: StarOrnament()),
                              const SizedBox(height: 12),
                              Text(
                                recommended
                                    ? recommendationReason(
                                        advisor.name,
                                        _answers,
                                      )
                                    : advisor.tagline,
                                textAlign: TextAlign.center,
                                style: AuryelText.quote(fontSize: 19),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

double _interval(double t, double begin, double end) =>
    ((t - begin) / (end - begin)).clamp(0.0, 1.0);

/// Révélation du signe : médaillon qui grandit, symbole, nom, une ligne.
class _SignReveal extends StatelessWidget {
  const _SignReveal({
    required this.sign,
    required this.glyph,
    required this.line,
  });

  final String sign;
  final String glyph;
  final String line;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        final glyphT = Curves.easeOutBack.transform(
          ((t - 0.1) / 0.6).clamp(0.0, 1.0),
        );
        final textT = ((t - 0.45) / 0.55).clamp(0.0, 1.0);
        return Column(
          children: [
            Transform.rotate(
              angle: (1 - t) * -0.6,
              child: Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 0.7 + 0.3 * t,
                  child: QuizMedallion(
                    size: 140,
                    child: Transform.scale(
                      scale: glyphT,
                      child: Text(
                        glyph,
                        key: const Key('quiz-sign-glyph'),
                        style: AuryelText.displaySerif(
                          fontSize: 64,
                          color: AuryelColors.goldLight,
                          height: 1.1,
                        ).copyWith(fontFamilyFallback: kSymbolFontFallback),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Opacity(
              opacity: textT,
              child: Transform.translate(
                offset: Offset(0, (1 - textT) * 14),
                child: Column(
                  children: [
                    Text(
                      'TON SIGNE',
                      style: AuryelText.overline(color: AuryelColors.goldLight)
                          .copyWith(letterSpacing: 3),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      sign,
                      key: const Key('quiz-sign-name'),
                      textAlign: TextAlign.center,
                      style: AuryelText.displaySerif(fontSize: 48),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      line,
                      textAlign: TextAlign.center,
                      style: AuryelText.quote(fontSize: 21),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Polices de symboles (♈…♓) quand la police d'affichage ne les a pas.
const List<String> kSymbolFontFallback = [
  'AuryelZodiaque', // embarquée : la seule sûre sur Android (sinon émoji)
  'Noto Sans Symbols',
  'Noto Sans Symbols 2',
  'Apple Symbols',
  'Segoe UI Symbol',
];

class _MoodButton extends StatelessWidget {
  const _MoodButton({
    super.key,
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final QuizOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: option.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 62,
          child: Column(
            children: [
              AnimatedScale(
                scale: selected ? 1.14 : 1,
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutBack,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: selected ? AuryelColors.goldMetalGradient : null,
                    color: selected ? null : AuryelColors.glassSurface,
                    border: Border.all(
                      color: selected
                          ? AuryelColors.goldLight
                          : AuryelColors.hairlineGold,
                    ),
                    boxShadow: selected
                        ? [
                            BoxShadow(
                              color: AuryelColors.gold.withValues(alpha: 0.3),
                              blurRadius: 20,
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: PhosphorIcon(
                      option.icon,
                      size: 30,
                      color: selected
                          ? AuryelColors.backgroundDeep
                          : AuryelColors.goldLight,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                option.label,
                textAlign: TextAlign.center,
                maxLines: 1,
                style: AuryelText.body(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? AuryelColors.goldLight
                      : AuryelColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Roulette des dix guides : un anneau en perspective qui tourne vite puis
/// ralentit (décélération douce) et s'arrête sur [targetKey] au premier
/// plan ; ce portrait grandit, monte au centre avec un halo or, les autres
/// s'effacent. [progress] va de 0 à 1 :
///   0 -> 0.68 : rotation (3 tours, `easeOutQuart`) ;
///   0.62 -> 0.84 : mise en avant du guide choisi.
class _GuideRoulette extends StatelessWidget {
  const _GuideRoulette({
    required this.progress,
    required this.targetKey,
    required this.height,
  });

  final double progress;
  final String targetKey;
  final double height;

  static const double _turns = 3;

  @override
  Widget build(BuildContext context) {
    final n = kAdvisors.length;
    final target = math.max(
      0,
      kAdvisors.indexWhere((a) => a.guideKey == targetKey),
    );
    final spin = Curves.easeOutQuart.transform(_interval(progress, 0, 0.68));
    final focus = Curves.easeInOutCubic.transform(
      _interval(progress, 0.62, 0.84),
    );
    // Angle de base : la cible arrive devant (angle 0) à la fin du tour.
    final finalBase = -target * 2 * math.pi / n;
    final base = finalBase - (1 - spin) * _turns * 2 * math.pi;
    final targetVariant = portraitVariantFor(kAdvisors[target].guideKey, null);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = math.min(constraints.maxWidth, 360.0);
        final cx = w / 2;
        final cy = height * 0.45;
        final rx = w * 0.40;
        final ry = height * 0.2;
        final items = <(double depth, Widget child)>[];
        for (var i = 0; i < n; i++) {
          final theta = base + i * 2 * math.pi / n;
          final depth = (math.cos(theta) + 1) / 2; // 1 = devant
          final isTarget = i == target;
          var size = 36 + 48 * depth;
          var x = cx + rx * math.sin(theta);
          var y = cy + ry * math.cos(theta);
          var opacity = 0.3 + 0.7 * depth;
          if (isTarget) {
            // Monte au centre et grandit.
            final bigSize = height * 0.62;
            x = x + (cx - x) * focus;
            y = y + (height / 2 - y) * focus;
            size = size + (bigSize - size) * focus;
            opacity = opacity + (1 - opacity) * focus;
          } else {
            opacity *= 1 - focus;
            size *= 1 - 0.25 * focus;
          }
          items.add((
            isTarget ? depth + 2 * focus : depth,
            Positioned(
              left: x - size / 2,
              top: y - size / 2,
              width: size,
              height: size,
              child: Opacity(
                opacity: opacity.clamp(0.0, 1.0),
                child: _RouletteAvatar(
                  asset: isTarget && targetVariant != null
                      ? targetVariant.assetPath
                      : kAdvisors[i].assetPath,
                  glow: isTarget ? focus : 0,
                ),
              ),
            ),
          ));
        }
        items.sort((a, b) => a.$1.compareTo(b.$1));
        return SizedBox(
          width: w,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Halo violet derrière l'anneau, puis halo or sur la cible.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        Color.lerp(
                          AuryelColors.haloViolet,
                          AuryelColors.gold,
                          focus * 0.35,
                        )!.withValues(alpha: 0.55),
                        AuryelColors.haloViolet.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: cx - rx,
                top: cy - ry,
                width: rx * 2,
                height: ry * 2,
                child: Opacity(
                  opacity: 1 - focus,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.all(Radius.elliptical(rx, ry)),
                      border: Border.all(color: AuryelColors.hairlineGold),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: cx - 17,
                top: cy - 17 - ry * 0.2,
                child: Opacity(
                  opacity: 1 - focus,
                  child: const IconeGravee(
                    IconeAuryel.etoile,
                    taille: 34,
                    couleur: AuryelColors.goldLight,
                  ),
                ),
              ),
              for (final (_, child) in items) child,
            ],
          ),
        );
      },
    );
  }
}

class _RouletteAvatar extends StatelessWidget {
  const _RouletteAvatar({required this.asset, required this.glow});

  final String asset;

  /// 0 -> 1 : liseré et halo or du guide choisi.
  final double glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(1.5 + 2 * glow),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AuryelColors.goldGradient,
        boxShadow: [
          if (glow > 0)
            BoxShadow(
              color: AuryelColors.gold.withValues(alpha: 0.45 * glow),
              blurRadius: 36 * glow,
              spreadRadius: 2 * glow,
            ),
        ],
      ),
      child: ClipOval(
        child: Image.asset(
          asset,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) =>
              const ColoredBox(color: AuryelColors.surface),
        ),
      ),
    );
  }
}
