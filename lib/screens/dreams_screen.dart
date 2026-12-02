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

enum _DreamPhase { entry, loading, result }

class DreamsScreen extends StatefulWidget {
  const DreamsScreen({super.key});
  @override
  State<DreamsScreen> createState() => _DreamsScreenState();
}

class _DreamsScreenState extends State<DreamsScreen> {
  final _dream = TextEditingController();
  _DreamPhase _phase = _DreamPhase.entry;
  StructuredExplorerReading? _reading;

  /// Dernière lecture enregistrée : proposée par un lien, jamais imposée à
  /// l'ouverture (l'expérience s'ouvre toujours sur son entrée).
  StructuredExplorerReading? _lastReading;
  String? _error;
  String? _requestKey;

  /// Texte envoyé avec [_requestKey] : un récit modifié repart avec une
  /// nouvelle clé, un renvoi à l'identique garde la même.
  String? _submittedText;
  Future<StructuredExplorerReading>? _generation;
  bool _generationStarting = false;
  bool _restored = false;
  bool _restoreResolved = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_restored) return;
    _restored = true;
    unawaited(_restoreBeforeShowingHero());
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
      final reading = await api.latest(bearer: token, experienceType: 'dreams');
      if (mounted) setState(() => _lastReading = reading);
    } on ApiException catch (e) {
      if (e.statusCode != 404) return;
    } on ApiNetworkException {
      // The entry remains available; opening again retries the read.
    }
  }

  Future<void> _create() async {
    if (_generationStarting || _phase == _DreamPhase.loading) return;
    final text = _dream.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Raconte ce dont tu te souviens.');
      return;
    }
    if (text.length > 4000) {
      setState(() => _error = 'Garde seulement les images essentielles.');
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
    if (_submittedText != text) {
      _requestKey = null;
      _submittedText = text;
    }
    _requestKey ??= generateIdempotencyKey('dreams');
    final generation = trackExplorerGeneration(
      api!.createDream(
        bearer: token,
        dream: text,
        idempotencyKey: _requestKey!,
      ),
    );
    setState(() {
      _error = null;
      _phase = _DreamPhase.loading;
      _generation = generation;
    });
    _generationStarting = false;
  }

  void _showLastReading() {
    final reading = _lastReading;
    if (reading == null) return;
    setState(() {
      _reading = reading;
      _phase = _DreamPhase.result;
    });
    unawaited(_analytics('explorer_result_viewed', reading));
  }

  void _generationSucceeded(StructuredExplorerReading reading) {
    if (!mounted) return;
    setState(() {
      _reading = reading;
      _lastReading = reading;
      _generation = null;
      _generationStarting = false;
      _phase = _DreamPhase.result;
    });
    unawaited(_analytics('explorer_experience_completed', reading));
    unawaited(_analytics('explorer_result_viewed', reading));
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
        _phase = _DreamPhase.entry;
      });
      return;
    }
    if (!mounted) return;
    // Compte gratuit sans tirage : le récit reste écrit, l'achat est
    // proposé, puis la lecture relancée telle quelle.
    if (estRefusSansTirage(error)) {
      setState(() {
        _generation = null;
        _generationStarting = false;
        _phase = _DreamPhase.entry;
        _error = null;
      });
      final achete = await ouvrirAchatTirage(context, experienceType: 'dreams');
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
      _phase = _DreamPhase.entry;
      _error =
          error is ApiException &&
              error.code == 'explorer_daily_quota_exhausted'
          ? messageQuotaExplorer(context)
          : estOffreDejaUtilisee(error)
          ? kOffreDejaUtilisee
          : error is ApiNetworkException
          ? kConnexionImpossible
          : error is ApiException && error.statusCode == 400
          ? 'Ce récit ne peut pas être lu tel quel. Reformule-le simplement.'
          : kLectureNonEcrite;
    });
  }

  Future<void> _analytics(
    String event,
    StructuredExplorerReading reading,
  ) async {
    await FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
      event,
      properties: const {'source_type': 'dreams'},
      idempotencyKey: '$event:${reading.readingId}',
    );
  }

  @override
  void dispose() {
    _dream.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('dreams-screen'),
    backgroundColor: AuryelColors.backgroundDeep,
    // Entrée et résultat : en-têtes immersifs avec retour superposé.
    body: _phase == _DreamPhase.loading && _generation != null
        ? Stack(
            children: [
              Positioned.fill(
                child: ExplorerGenerationTransition<StructuredExplorerReading>(
                  assetPath: explorerVideoAssetFor('dreams')!,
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
                _DreamPhase.entry => _entry(),
                _DreamPhase.loading => const SizedBox.shrink(),
                _DreamPhase.result => _result(_reading!),
              },
            ),
          ),
  );

  Widget _entry() => ListView(
    key: const ValueKey('dreams-entry'),
    padding: EdgeInsets.zero,
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    children: [
      ExplorerHero(
        experienceType: 'dreams',
        showVideo: _restoreResolved,
        title: 'Ce qui a traversé ta nuit',
        subtitle: 'Raconte ton rêve, je t’aide à en lire les symboles.',
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 10, 24, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('dreams-input'),
              controller: _dream,
              maxLength: 4000,
              minLines: 5,
              maxLines: 9,
              textInputAction: TextInputAction.done,
              scrollPadding: const EdgeInsets.only(bottom: 128),
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
              decoration: explorerInputDecoration(
                label: 'Ton rêve',
                hint: 'Raconte ton rêve ici…',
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
              key: const Key('dreams-analyze'),
              onPressed: _create,
              icon: const IconeGravee(IconeAuryel.etoile, taille: 20),
              label: const Text('Éclairer ce rêve'),
            ),
            if (_lastReading != null) ...[
              const SizedBox(height: 6),
              ExplorerLastReadingLink(
                key: const Key('dreams-last-reading'),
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
      key: const ValueKey('dreams-result'),
      padding: EdgeInsets.zero,
      children: [
        ExplorerResultHeader(
          experienceType: 'dreams',
          label: 'Lecture de rêve',
          title: value('title'),
          quote: value('reflection'),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _section('Symboles', value('symbols')),
              _section('Ambiance', value('atmosphere')),
              _section('Lecture', value('interpretation')),
              const SizedBox(height: 18),
              ElevatedButton(
                key: const Key('dreams-talk-to-guide'),
                onPressed: () => openStructuredExplorerGuide(context, reading),
                child: Text(coachText('En parler à mon guide')),
              ),
              const SizedBox(height: 10),
              ExplorerShareButton(reading: reading),
              const SizedBox(height: 6),
              ExplorerReportButton(
                experienceType: 'dreams',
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
