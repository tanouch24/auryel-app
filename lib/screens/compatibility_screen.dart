import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/api_client.dart';
import '../analytics/first_party_analytics.dart';
import '../data/structured_explorer.dart';
import '../state/auth_controller.dart';
import '../state/rewards_controller.dart';
import '../theme/auryel_theme.dart';
import 'onboarding/email_auth_screen.dart';
import 'structured_explorer_guide.dart';

enum _CompatibilityPhase { entry, loading, result }

class CompatibilityScreen extends StatefulWidget {
  const CompatibilityScreen({super.key});
  @override
  State<CompatibilityScreen> createState() => _CompatibilityScreenState();
}

class _CompatibilityScreenState extends State<CompatibilityScreen> {
  final _name = TextEditingController();
  final _relation = TextEditingController();
  _CompatibilityPhase _phase = _CompatibilityPhase.entry;
  StructuredExplorerReading? _reading;
  String? _error;
  String? _requestKey;
  bool _restored = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_restored) {
      _restored = true;
      unawaited(_restore());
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
      if (mounted)
        setState(() {
          _reading = reading;
          _phase = _CompatibilityPhase.result;
        });
    } on ApiException catch (e) {
      if (e.statusCode != 404) return;
    } on ApiNetworkException {}
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    final relation = _relation.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Indique le prénom de la personne.');
      return;
    }
    final auth = AuthScope.of(context);
    final api = auth.structuredExplorerApi;
    final token = await auth.currentToken();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const EmailAuthScreen()));
      return;
    }
    _requestKey ??= generateIdempotencyKey('compatibility');
    setState(() {
      _error = null;
      _phase = _CompatibilityPhase.loading;
    });
    try {
      final reading = await api!.createCompatibility(
        bearer: token,
        otherName: name,
        relation: relation,
        idempotencyKey: _requestKey!,
      );
      if (!mounted) return;
      setState(() {
        _reading = reading;
        _phase = _CompatibilityPhase.result;
      });
      unawaited(_log('explorer_experience_completed', reading));
      unawaited(_log('explorer_result_viewed', reading));
    } on ApiUnauthorizedException {
      await auth.invalidateSession();
    } on ApiException catch (e) {
      if (mounted)
        setState(() {
          _phase = _CompatibilityPhase.entry;
          _error = e.code == 'explorer_daily_quota_exhausted'
              ? 'Ton exploration du jour est terminée. Une nouvelle exploration sera disponible demain.'
              : 'Cette lecture ne peut pas être préparée pour le moment.';
        });
    } on ApiNetworkException {
      if (mounted)
        setState(() {
          _phase = _CompatibilityPhase.entry;
          _error = 'Connexion impossible. Réessaie dans un instant.';
        });
    }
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('compatibility-screen'),
    backgroundColor: AuryelColors.backgroundDeep,
    appBar: AppBar(
      title: const Text('Compatibilité'),
      backgroundColor: Colors.transparent,
    ),
    body: SafeArea(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        child: switch (_phase) {
          _CompatibilityPhase.entry => _entry(),
          _CompatibilityPhase.loading => const Center(
            child: CircularProgressIndicator(),
          ),
          _CompatibilityPhase.result => _result(_reading!),
        },
      ),
    ),
  );

  Widget _entry() => ListView(
    key: const ValueKey('compatibility-entry'),
    padding: const EdgeInsets.fromLTRB(24, 36, 24, 36),
    children: [
      const Icon(
        PhosphorIconsRegular.heartStraight,
        size: 62,
        color: AuryelColors.goldLight,
      ),
      const SizedBox(height: 26),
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
        maxLength: 120,
        decoration: const InputDecoration(
          labelText: 'Prénom de l’autre personne',
        ),
      ),
      TextField(
        key: const Key('compatibility-relation'),
        controller: _relation,
        maxLength: 160,
        decoration: const InputDecoration(
          labelText: 'Contexte (facultatif)',
          hintText: 'Ami·e, rencontre, relation…',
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
        const Icon(
          PhosphorIconsRegular.heartStraight,
          size: 54,
          color: AuryelColors.goldLight,
        ),
        const SizedBox(height: 20),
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
