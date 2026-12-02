import 'dart:async';

import 'package:flutter/material.dart';

import '../services/review_prompter.dart';
import '../widgets/achat_tirage.dart'
    show estRefusSansTirage, ouvrirAchatTirage;
import '../widgets/explorer_du_jour.dart'
    show
        kConnexionImpossible,
        kExplorerPremiumRequis,
        kLectureNonEcrite,
        kOffreDejaUtilisee,
        estOffreDejaUtilisee,
        messageQuotaExplorer;
import '../widgets/explorer_report_button.dart';
import '../api/api_client.dart';
import '../analytics/first_party_analytics.dart';
import '../data/structured_explorer.dart';
import '../state/auth_controller.dart';
import '../state/rewards_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/explorer_generation_transition.dart';
import '../widgets/explorer_screen_controls.dart';
import 'onboarding/email_auth_screen.dart';
import 'structured_explorer_guide.dart';
import '../widgets/explorer_premium.dart';
import '../widgets/explorer_share.dart';
import '../widgets/icones_gravees.dart';
import '../config/app_mode.dart';

enum _CompatibilityPhase { entry, loading, result }

class CompatibilityScreen extends StatefulWidget {
  const CompatibilityScreen({
    super.key,
    this.initialName,
    this.initialRelation,
  });

  /// Pré-remplissage depuis « Mes proches » (11/10/2026).
  final String? initialName;
  final String? initialRelation;
  @override
  State<CompatibilityScreen> createState() => _CompatibilityScreenState();
}

class _CompatibilityScreenState extends State<CompatibilityScreen> {
  late final _name = TextEditingController(text: widget.initialName ?? '');
  late final _relation = TextEditingController(
    text: widget.initialRelation ?? '',
  );
  final _nameFocus = FocusNode();
  final _relationFocus = FocusNode();
  _CompatibilityPhase _phase = _CompatibilityPhase.entry;
  StructuredExplorerReading? _reading;

  /// Dernière lecture enregistrée : proposée par un lien, jamais imposée à
  /// l'ouverture (l'expérience s'ouvre toujours sur son entrée).
  StructuredExplorerReading? _lastReading;
  String? _error;
  String? _requestKey;

  /// Prénom et lien envoyés avec [_requestKey] : modifiés, ils repartent
  /// avec une nouvelle clé ; renvoyés à l'identique, ils gardent la même.
  String? _submittedInput;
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
      if (mounted) setState(() => _lastReading = reading);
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
    final input = '$name\u0000$relation';
    if (_submittedInput != input) {
      _requestKey = null;
      _submittedInput = input;
    }
    _requestKey ??= generateIdempotencyKey('compatibility');
    final generation = trackExplorerGeneration(
      api!.createCompatibility(
        bearer: token,
        otherName: name,
        relation: relation,
        idempotencyKey: _requestKey!,
      ),
    );
    setState(() {
      _error = null;
      _phase = _CompatibilityPhase.loading;
      _generation = generation;
    });
    _generationStarting = false;
  }

  void _showLastReading() {
    final reading = _lastReading;
    if (reading == null) return;
    setState(() {
      _reading = reading;
      _phase = _CompatibilityPhase.result;
    });
    unawaited(_log('explorer_result_viewed', reading));
  }

  void _generationSucceeded(StructuredExplorerReading reading) {
    if (!mounted) return;
    setState(() {
      _reading = reading;
      _lastReading = reading;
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
    // Compte gratuit sans tirage : prénom et lien restent écrits, l'achat
    // est proposé, puis la lecture relancée telle quelle.
    if (estRefusSansTirage(error)) {
      setState(() {
        _generation = null;
        _generationStarting = false;
        _phase = _CompatibilityPhase.entry;
        _error = null;
      });
      final achete = await ouvrirAchatTirage(
        context,
        experienceType: 'compatibility',
      );
      if (!mounted) return;
      if (achete) {
        await _create();
      } else {
        setState(() => _error = kExplorerPremiumRequis);
      }
      return;
    }
    setState(() {
      _generation = null;
      _generationStarting = false;
      _phase = _CompatibilityPhase.entry;
      _error =
          error is ApiException &&
              error.code == 'explorer_daily_quota_exhausted'
          ? messageQuotaExplorer(context)
          : estOffreDejaUtilisee(error)
          ? kOffreDejaUtilisee
          : error is ApiNetworkException
          ? kConnexionImpossible
          : error is ApiException && error.statusCode == 400
          ? 'Vérifie le prénom et le lien indiqués, puis réessaie.'
          : kLectureNonEcrite;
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
    // Entrée et résultat : en-têtes immersifs avec retour superposé.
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
            top: false,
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
    padding: EdgeInsets.zero,
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    children: [
      ExplorerHero(
        experienceType: 'compatibility',
        showVideo: _restoreResolved,
        title: 'Lire une dynamique',
        subtitle: 'Ce qui circule vraiment entre vous deux, et où ça va.',
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 10, 24, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('compatibility-name'),
              controller: _name,
              focusNode: _nameFocus,
              maxLength: 120,
              textInputAction: TextInputAction.next,
              scrollPadding: const EdgeInsets.only(bottom: 128),
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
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
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
              decoration: explorerInputDecoration(
                label: 'Contexte (facultatif)',
                hint: 'Ami, rencontre, relation…',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: AuryelText.body(color: Colors.redAccent),
                ),
              ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              key: const Key('compatibility-analyze'),
              onPressed: _create,
              icon: const IconeGravee(IconeAuryel.etoile, taille: 20),
              label: const Text('Éclairer la dynamique'),
            ),
            if (_lastReading != null) ...[
              const SizedBox(height: 6),
              ExplorerLastReadingLink(
                key: const Key('compatibility-last-reading'),
                onTap: _showLastReading,
              ),
            ],
          ],
        ),
      ),
    ],
  );

  Widget _result(StructuredExplorerReading reading) {
    String value(String key) => reading.value(key).trim();
    return ListView(
      key: const ValueKey('compatibility-result'),
      padding: EdgeInsets.zero,
      children: [
        ExplorerResultHeader(
          experienceType: 'compatibility',
          label: 'Compatibilité',
          title: value('title'),
          quote: value('summary'),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _section('Dynamique', value('dynamic')),
              _section('Points d’accord', value('accords')),
              _section('Tensions possibles', value('tensions')),
              _section('Piste', value('guidance')),
              const SizedBox(height: 18),
              ElevatedButton(
                key: const Key('compatibility-talk-to-guide'),
                onPressed: () => openStructuredExplorerGuide(context, reading),
                child: Text(coachText('En parler à mon guide')),
              ),
              const SizedBox(height: 10),
              ExplorerShareButton(reading: reading),
              const SizedBox(height: 6),
              ExplorerReportButton(
                experienceType: 'compatibility',
                readingId: reading.readingId,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _section(String title, String text) =>
      ExplorerResultSection(title: title, text: text, emptyPlaceholder: '—');
}
