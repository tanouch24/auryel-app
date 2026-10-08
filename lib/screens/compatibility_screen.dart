import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../services/review_prompter.dart';
import '../widgets/explorer_report_button.dart';
import '../api/api_client.dart';
import '../analytics/first_party_analytics.dart';
import '../data/structured_explorer.dart';
import '../state/auth_controller.dart';
import '../state/rewards_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/explorer_generation_transition.dart';
import '../widgets/explorer_hero_video.dart';
import '../widgets/explorer_screen_controls.dart';
import 'onboarding/email_auth_screen.dart';
import 'structured_explorer_guide.dart';
import '../state/auryel_state.dart';
import '../widgets/advisors_carousel.dart' show advisorByName;
import '../widgets/explorer_share.dart';

enum _CompatibilityPhase { entry, loading, result }

class CompatibilityScreen extends StatefulWidget {
  const CompatibilityScreen({super.key});
  @override
  State<CompatibilityScreen> createState() => _CompatibilityScreenState();
}

class _CompatibilityScreenState extends State<CompatibilityScreen> {
  final _name = TextEditingController();
  final _relation = TextEditingController();
  final _nameFocus = FocusNode();
  final _relationFocus = FocusNode();
  _CompatibilityPhase _phase = _CompatibilityPhase.entry;
  StructuredExplorerReading? _reading;
  String? _error;
  String? _requestKey;
  Future<StructuredExplorerReading>? _generation;
  bool _generationStarting = false;
  bool _restored = false;
  bool _restoreResolved = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_restored) {
      _restored = true;
      unawaited(_restoreBeforeShowingHero());
    }
  }

  Future<void> _restoreBeforeShowingHero() async {
    try {
      await _restore();
    } finally {
      if (mounted) setState(() => _restoreResolved = true);
    }
  }

  Future<void> _restore() async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.structuredExplorerApi;
    final token = await auth?.currentToken();
    if (!mounted || api == null || token == null || token.isEmpty) return;
    try {
      final reading = await api.latest(
        bearer: token,
        experienceType: 'compatibility',
      );
      if (mounted && _phase == _CompatibilityPhase.entry) {
        setState(() {
          _reading = reading;
          _phase = _CompatibilityPhase.result;
        });
      }
    } on ApiException catch (e) {
      if (e.statusCode != 404) return;
    } on ApiNetworkException {
      // Keep the entry available; a later visit can retry the read.
    }
  }

  Future<void> _create() async {
    if (_generationStarting || _phase == _CompatibilityPhase.loading) return;
    final name = _name.text.trim();
    final relation = _relation.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Indique le prénom de la personne.');
      return;
    }
    _generationStarting = true;
    final auth = AuthScope.of(context);
    final api = auth.structuredExplorerApi;
    final token = await auth.currentToken();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      _generationStarting = false;
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const EmailAuthScreen()));
      return;
    }
    _requestKey ??= generateIdempotencyKey('compatibility');
    final generation = api!.createCompatibility(
      bearer: token,
      otherName: name,
      relation: relation,
      idempotencyKey: _requestKey!,
    );
    setState(() {
      _error = null;
      _phase = _CompatibilityPhase.loading;
      _generation = generation;
    });
    _generationStarting = false;
  }

  void _generationSucceeded(StructuredExplorerReading reading) {
    if (!mounted) return;
    setState(() {
      _reading = reading;
      _generation = null;
      _generationStarting = false;
      _phase = _CompatibilityPhase.result;
    });
    unawaited(_log('explorer_experience_completed', reading));
    unawaited(_log('explorer_result_viewed', reading));
    unawaited(ReviewPrompter.instance.onExplorerResultViewed());
  }

  Future<void> _generationFailed(Object error) async {
    if (error is ApiUnauthorizedException) {
      final auth = AuthScope.of(context);
      await auth.invalidateSession();
      if (!mounted) return;
      setState(() {
        _generation = null;
        _generationStarting = false;
        _phase = _CompatibilityPhase.entry;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _generation = null;
      _generationStarting = false;
      _phase = _CompatibilityPhase.entry;
      _error =
          error is ApiException &&
              error.code == 'explorer_daily_quota_exhausted'
          ? 'Ton exploration du jour est terminée. Une nouvelle exploration sera disponible demain.'
          : error is ApiNetworkException
          ? 'Connexion impossible. Réessaie dans un instant.'
          : 'Cette lecture ne peut pas être préparée pour le moment.';
    });
  }

  Future<void> _log(String event, StructuredExplorerReading reading) async =>
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        event,
        properties: const {'source_type': 'compatibility'},
        idempotencyKey: '$event:${reading.readingId}',
      );

  @override
  void dispose() {
    _name.dispose();
    _relation.dispose();
    _nameFocus.dispose();
    _relationFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('compatibility-screen'),
    backgroundColor: AuryelColors.backgroundDeep,
    appBar: _phase == _CompatibilityPhase.loading
        ? null
        : AppBar(
            leading: const ExplorerBackButton(),
            automaticallyImplyLeading: false,
            title: const Text('Compatibilité'),
            backgroundColor: Colors.transparent,
          ),
    body: _phase == _CompatibilityPhase.loading && _generation != null
        ? Stack(
            children: [
              Positioned.fill(
                child: ExplorerGenerationTransition<StructuredExplorerReading>(
                  assetPath: explorerVideoAssetFor('compatibility')!,
                  result: _generation!,
                  onSuccess: _generationSucceeded,
                  onError: _generationFailed,
                ),
              ),
              const Positioned(
                top: 4,
                left: 6,
                child: SafeArea(child: ExplorerBackButton()),
              ),
            ],
          )
        : SafeArea(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              child: switch (_phase) {
                _CompatibilityPhase.entry => _entry(),
                _CompatibilityPhase.loading => const SizedBox.shrink(),
                _CompatibilityPhase.result => _result(_reading!),
              },
            ),
          ),
  );

  Widget _entry() => ListView(
    key: const ValueKey('compatibility-entry'),
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 36),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    children: [
      if (_restoreResolved)
        const ExplorerHeroVideo(experienceType: 'compatibility', height: 340),
      const SizedBox(height: 14),
      Text('Lire une dynamique', style: AuryelText.display(fontSize: 28)),
      const SizedBox(height: 10),
      Text(
        'Une lecture symbolique pour observer ce qui circule entre vous, sans prédire les intentions de l’autre.',
        style: AuryelText.body(color: AuryelColors.textMuted),
      ),
      const SizedBox(height: 24),
      TextField(
        key: const Key('compatibility-name'),
        controller: _name,
        focusNode: _nameFocus,
        maxLength: 120,
        textInputAction: TextInputAction.next,
        scrollPadding: const EdgeInsets.only(bottom: 128),
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        onSubmitted: (_) => _relationFocus.requestFocus(),
        decoration: explorerInputDecoration(
          label: 'Prénom de l’autre personne',
          hint: 'Ex. Camille',
        ),
      ),
      TextField(
        key: const Key('compatibility-relation'),
        controller: _relation,
        focusNode: _relationFocus,
        maxLength: 160,
        textInputAction: TextInputAction.done,
        scrollPadding: const EdgeInsets.only(bottom: 128),
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        decoration: explorerInputDecoration(
          label: 'Contexte (facultatif)',
          hint: 'Ami·e, rencontre, relation…',
        ),
      ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_error!, style: AuryelText.body(color: Colors.redAccent)),
        ),
      const SizedBox(height: 18),
      ElevatedButton.icon(
        key: const Key('compatibility-analyze'),
        onPressed: _create,
        icon: const Icon(PhosphorIconsRegular.sparkle),
        label: const Text('Éclairer la dynamique'),
      ),
    ],
  );

  Widget _result(StructuredExplorerReading reading) {
    String value(String key) => reading.value(key).trim();
    return ListView(
      key: const ValueKey('compatibility-result'),
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
      children: [
        Text(value('title'), style: AuryelText.display(fontSize: 27)),
        const SizedBox(height: 22),
        _section('Dynamique', value('dynamic')),
        _section('Points d’accord', value('accords')),
        _section('Tensions possibles', value('tensions')),
        _section('Piste', value('guidance')),
        _section('Synthèse', value('summary')),
        const SizedBox(height: 18),
        ElevatedButton(
          key: const Key('compatibility-talk-to-guide'),
          onPressed: () => openStructuredExplorerGuide(context, reading),
          child: const Text('En parler avec mon guide'),
        ),
        const SizedBox(height: 10),
        ExplorerShareButton(
          reading: reading,
          guideName: advisorByName(
            AuryelStateScope.of(context).selectedAdvisor ?? '',
          ).name,
        ),
        const SizedBox(height: 6),
        ExplorerReportButton(
          experienceType: 'compatibility',
          readingId: reading.readingId,
        ),
      ],
    );
  }

  Widget _section(String title, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AuryelText.body(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
          text.isEmpty ? '—' : text,
          style: AuryelText.body(fontSize: 16, color: AuryelColors.textMuted),
        ),
      ],
    ),
  );
}
