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
  String? _error;
  String? _requestKey;
  bool _restored = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_restored) return;
    _restored = true;
    unawaited(_restore());
  }

  Future<void> _restore() async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.structuredExplorerApi;
    final token = await auth?.currentToken();
    if (!mounted || api == null || token == null || token.isEmpty) return;
    try {
      final reading = await api.latest(bearer: token, experienceType: 'dreams');
      if (mounted)
        setState(() {
          _reading = reading;
          _phase = _DreamPhase.result;
        });
    } on ApiException catch (e) {
      if (e.statusCode != 404) return;
    } on ApiNetworkException {
      // The entry remains available; opening again retries the read.
    }
  }

  Future<void> _create() async {
    final text = _dream.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Raconte ce dont tu te souviens.');
      return;
    }
    if (text.length > 4000) {
      setState(() => _error = 'Garde seulement les images essentielles.');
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
    _requestKey ??= generateIdempotencyKey('dreams');
    setState(() {
      _error = null;
      _phase = _DreamPhase.loading;
    });
    try {
      final reading = await api!.createDream(
        bearer: token,
        dream: text,
        idempotencyKey: _requestKey!,
      );
      if (!mounted) return;
      setState(() {
        _reading = reading;
        _phase = _DreamPhase.result;
      });
      unawaited(_analytics('explorer_experience_completed', reading));
      unawaited(_analytics('explorer_result_viewed', reading));
    } on ApiUnauthorizedException {
      await auth.invalidateSession();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _DreamPhase.entry;
        _error = e.code == 'explorer_daily_quota_exhausted'
            ? 'Ton exploration du jour est terminée. Une nouvelle exploration sera disponible demain.'
            : 'Cette lecture ne peut pas être préparée pour le moment.';
      });
    } on ApiNetworkException {
      if (mounted)
        setState(() {
          _phase = _DreamPhase.entry;
          _error = 'Connexion impossible. Réessaie dans un instant.';
        });
    }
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
    appBar: AppBar(
      title: const Text('Rêves'),
      backgroundColor: Colors.transparent,
    ),
    body: SafeArea(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        child: switch (_phase) {
          _DreamPhase.entry => _entry(),
          _DreamPhase.loading => const Center(
            child: CircularProgressIndicator(),
          ),
          _DreamPhase.result => _result(_reading!),
        },
      ),
    ),
  );

  Widget _entry() => ListView(
    key: const ValueKey('dreams-entry'),
    padding: const EdgeInsets.fromLTRB(24, 36, 24, 36),
    children: [
      const Icon(
        PhosphorIconsRegular.moonStars,
        size: 64,
        color: AuryelColors.goldLight,
      ),
      const SizedBox(height: 26),
      Text(
        'Ce qui a traversé ta nuit',
        style: AuryelText.display(fontSize: 28),
      ),
      const SizedBox(height: 10),
      Text(
        'Dépose les images dont tu te souviens. Cette lecture propose un angle de réflexion, pas une certitude.',
        style: AuryelText.body(color: AuryelColors.textMuted),
      ),
      const SizedBox(height: 24),
      TextField(
        key: const Key('dreams-input'),
        controller: _dream,
        maxLength: 4000,
        minLines: 5,
        maxLines: 9,
        decoration: const InputDecoration(
          labelText: 'Ton rêve',
          hintText: 'Les lieux, les personnes, les sensations…',
        ),
      ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_error!, style: AuryelText.body(color: Colors.redAccent)),
        ),
      const SizedBox(height: 18),
      ElevatedButton.icon(
        key: const Key('dreams-analyze'),
        onPressed: _create,
        icon: const Icon(PhosphorIconsRegular.sparkle),
        label: const Text('Éclairer ce rêve'),
      ),
    ],
  );

  Widget _result(StructuredExplorerReading reading) {
    String value(String key) => reading.value(key).trim();
    return ListView(
      key: const ValueKey('dreams-result'),
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
      children: [
        const Icon(
          PhosphorIconsRegular.moonStars,
          size: 54,
          color: AuryelColors.goldLight,
        ),
        const SizedBox(height: 20),
        Text(value('title'), style: AuryelText.display(fontSize: 27)),
        const SizedBox(height: 22),
        _section('Symboles', value('symbols')),
        _section('Ambiance', value('atmosphere')),
        _section('Lecture', value('interpretation')),
        _section('Piste pour maintenant', value('reflection')),
        const SizedBox(height: 18),
        ElevatedButton(
          key: const Key('dreams-talk-to-guide'),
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
