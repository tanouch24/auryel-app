import 'dart:async';

import 'package:flutter/material.dart';

import '../services/review_prompter.dart';
import '../widgets/achat_tirage.dart'
    show estRefusSansTirage, ouvrirAchatTirage;
import '../widgets/explorer_du_jour.dart'
    show kExplorerPremiumRequis, kOffreDejaUtilisee, messageQuotaExplorer;
import '../widgets/explorer_report_button.dart';
import '../widgets/explorer_share.dart';
import '../analytics/first_party_analytics.dart';
import '../api/api_client.dart';
import '../data/crystal_ball.dart';
import '../data/consultation.dart';
import '../data/explorer_context.dart';
import '../screens/chat_screen.dart';
import '../state/auryel_state.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../state/rewards_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/advisors_carousel.dart';
import '../widgets/explorer_generation_transition.dart';
import '../widgets/explorer_screen_controls.dart';
import '../widgets/explorer_premium.dart';
import 'onboarding/email_auth_screen.dart';
import '../widgets/icones_gravees.dart';
import '../config/app_mode.dart';

enum _CrystalPhase { entry, activating, result }

/// Boule de cristal V1 : une lecture serveur courte, structurée et persistée.
/// L'activation est une révélation visuelle, jamais un délai artificiel ni un
/// faux calcul local.
class CrystalBallScreen extends StatefulWidget {
  const CrystalBallScreen({super.key});

  @override
  State<CrystalBallScreen> createState() => _CrystalBallScreenState();
}

class _CrystalBallScreenState extends State<CrystalBallScreen> {
  final _question = TextEditingController();
  _CrystalPhase _phase = _CrystalPhase.entry;
  CrystalBallReading? _reading;

  /// Dernière vision enregistrée : proposée par un lien, jamais imposée
  /// (02/12/2026 : l'écran s'ouvre toujours sur une nouvelle question).
  CrystalBallReading? _lastReading;
  String? _error;
  String? _requestKey;
  String? _submittedQuestion;
  Future<CrystalBallReading>? _generation;
  bool _generationStarting = false;
  bool _restoreAttempted = false;
  bool _restoreResolved = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_restoreAttempted) return;
    _restoreAttempted = true;
    unawaited(_restoreBeforeShowingHero());
  }

  Future<void> _restoreBeforeShowingHero() async {
    try {
      await _restorePersistedReading();
    } finally {
      if (mounted) setState(() => _restoreResolved = true);
    }
  }

  Future<void> _restorePersistedReading() async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.crystalBallApi;
    final state = AuryelStateScope.of(context);
    final userId = auth?.account?.userId ?? state.userId ?? '';
    final selectedAdvisor = advisorByName(state.selectedAdvisor ?? '');
    if (api == null || userId.isEmpty || selectedAdvisor.guideKey.isEmpty) {
      return;
    }

    final storedContext = await ExplorerContextStore().load(
      userId: userId,
      advisorId: selectedAdvisor.guideKey,
    );
    if (!mounted || storedContext?.sourceType != 'crystal_ball') return;
    final readingId = storedContext!.payload['crystal_reading_id'];
    if (readingId == null || readingId.isEmpty) return;

    final token = await auth?.currentToken();
    if (!mounted || token == null || token.isEmpty) return;
    try {
      final reading = await api.get(bearer: token, readingId: readingId);
      if (!mounted) return;
      setState(() => _lastReading ??= reading);
    } on ApiUnauthorizedException {
      // The normal auth flow owns session expiry; reopening a result must not
      // turn a transient restore failure into a destructive navigation.
    } on ApiException {
      // Keep the entry state available. A failed read must never trigger a
      // new generation or consume the daily quota.
    } on ApiNetworkException {
      // The persisted context remains intact for a later retry/open.
    }
  }

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _createReading() async {
    if (_generationStarting || _phase == _CrystalPhase.activating) return;
    final question = _question.text.trim();
    if (question.isEmpty) {
      setState(() => _error = 'Écris une question ou une intention.');
      return;
    }
    if (question.length > 280) {
      setState(() => _error = 'Ta question doit rester courte.');
      return;
    }
    _generationStarting = true;
    final auth = AuthScope.of(context);
    final api = auth.crystalBallApi;
    if (api == null) {
      _generationStarting = false;
      setState(
        () => _error = 'Cette expérience est indisponible pour le moment.',
      );
      return;
    }
    final token = await auth.currentToken();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      _generationStarting = false;
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const EmailAuthScreen()));
      return;
    }
    if (_submittedQuestion != question) {
      _requestKey = generateIdempotencyKey('crystal_ball');
      _submittedQuestion = question;
    }
    final generation = trackExplorerGeneration(
      api.create(
        bearer: token,
        question: question,
        idempotencyKey: _requestKey!,
      ),
    );
    setState(() {
      _error = null;
      _phase = _CrystalPhase.activating;
      _generation = generation;
    });
    _generationStarting = false;
  }

  void _showLastReading() {
    final reading = _lastReading;
    if (reading == null) return;
    setState(() {
      _reading = reading;
      _phase = _CrystalPhase.result;
    });
  }

  /// « Nouvelle question » : retour à l'entrée, champ vide, nouvelle clé.
  void _newQuestion() {
    _question.clear();
    setState(() {
      _phase = _CrystalPhase.entry;
      _error = null;
      _requestKey = null;
      _submittedQuestion = null;
    });
  }

  void _generationSucceeded(CrystalBallReading reading) {
    if (!mounted) return;
    setState(() {
      _reading = reading;
      _lastReading = reading;
      _generation = null;
      _generationStarting = false;
      _phase = _CrystalPhase.result;
    });
    unawaited(_saveContext(reading));
    final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);
    unawaited(
      analytics?.log(
        'explorer_experience_completed',
        properties: const {'source_type': 'crystal_ball'},
        idempotencyKey: 'explorer_completed:${reading.readingId}',
      ),
    );
    unawaited(
      analytics?.log(
        'explorer_result_viewed',
        properties: const {'source_type': 'crystal_ball'},
        idempotencyKey: 'explorer_result:${reading.readingId}',
      ),
    );
    unawaited(ReviewPrompter.instance.onExplorerResultViewed());
  }

  Future<void> _generationFailed(Object error) async {
    final auth = AuthScope.of(context);
    if (error is ApiUnauthorizedException) {
      await auth.invalidateSession();
      if (!mounted) return;
      setState(() {
        _generation = null;
        _generationStarting = false;
        _phase = _CrystalPhase.entry;
      });
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
        (_) => false,
      );
      return;
    }
    if (!mounted) return;
    // Compte gratuit sans tirage : la question reste écrite, l'achat est
    // proposé, puis la vision est relancée telle quelle.
    if (estRefusSansTirage(error)) {
      setState(() {
        _generation = null;
        _generationStarting = false;
        _phase = _CrystalPhase.entry;
        _error = null;
      });
      final achete = await ouvrirAchatTirage(
        context,
        experienceType: 'crystal_ball',
      );
      if (!mounted) return;
      if (achete) {
        await _createReading();
      } else {
        setState(() => _error = kExplorerPremiumRequis);
      }
      return;
    }
    setState(() {
      _generation = null;
      _generationStarting = false;
      _phase = _CrystalPhase.entry;
      _error = error is ApiException
          ? switch (error.code) {
              'question_required' => 'Écris une question ou une intention.',
              'question_too_long' => 'Ta question doit rester courte.',
              'explorer_daily_quota_exhausted' => messageQuotaExplorer(context),
              'explorer_offer_already_used' => kOffreDejaUtilisee,
              _ =>
                'La boule n’a pas pu répondre cette fois. Ta question est '
                    'conservée : réessaie dans un instant.',
            }
          : error is ApiNetworkException
          ? 'Connexion impossible. Vérifie ton réseau : ta question est '
                'conservée.'
          : 'La boule n’a pas pu répondre cette fois. Ta question est '
                'conservée : réessaie dans un instant.';
    });
  }

  Future<void> _saveContext(CrystalBallReading reading) async {
    final state = AuryelStateScope.of(context);
    final auth = AuthScope.maybeOf(context);
    final advisor = advisorByName(state.selectedAdvisor ?? '');
    final userId = auth?.account?.userId ?? state.userId ?? '';
    if (userId.isEmpty) return;
    final contextValue = ExplorerContext.fromCrystalBall(
      readingId: reading.readingId,
      userId: userId,
      advisorId: advisor.guideKey,
      createdAt: reading.createdAt,
      theme: reading.theme,
    );
    try {
      await ExplorerContextStore().save(contextValue);
    } catch (_) {
      // Le résultat serveur reste réouvrable même si le cache local échoue.
    }
  }

  Future<void> _talkToGuide() async {
    final reading = _reading;
    if (reading == null) return;
    final state = AuryelStateScope.of(context);
    final auth = AuthScope.maybeOf(context);
    final advisor = advisorByName(state.selectedAdvisor ?? '');
    final userId = auth?.account?.userId ?? state.userId ?? '';
    final explorerContext = ExplorerContext.fromCrystalBall(
      readingId: reading.readingId,
      userId: userId,
      advisorId: advisor.guideKey,
      createdAt: reading.createdAt,
      theme: reading.theme,
    );
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        'explorer_talk_to_guide_clicked',
        properties: {
          'source_type': 'crystal_ball',
          'advisor_id': advisor.guideKey,
        },
        idempotencyKey: 'explorer_talk:${reading.readingId}',
      ),
    );
    final controller = ConsultationScope.maybeReadOf(context);
    await controller?.refreshConsultations();
    if (!mounted) return;
    ConsultationSummaryDto? existing;
    for (final item
        in controller?.consultations ?? const <ConsultationSummaryDto>[]) {
      if (item.advisorId == advisor.guideKey) {
        existing = item;
        break;
      }
    }
    final navigator = Navigator.of(context);
    if (existing != null) {
      _logContextAttached(reading, advisor.guideKey);
      navigator.push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            consultationId: existing!.id,
            advisor: advisor,
            explorerContext: explorerContext,
          ),
        ),
      );
      return;
    }
    if (controller == null) return;
    try {
      final token = await auth?.currentToken();
      if (token == null || token.isEmpty) return;
      final dto = await controller.openAdvisor(advisor.guideKey);
      if (!mounted) return;
      _logContextAttached(reading, advisor.guideKey);
      navigator.push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            consultationId: dto.id,
            advisor: advisor,
            explorerContext: explorerContext,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Connexion impossible — réessaie.')),
        );
      }
    }
  }

  void _logContextAttached(CrystalBallReading reading, String advisorId) {
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        'explorer_context_attached',
        properties: {'source_type': 'crystal_ball', 'advisor_id': advisorId},
        idempotencyKey: 'explorer_attached:${reading.readingId}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('crystal-ball-screen'),
      backgroundColor: AuryelColors.backgroundDeep,
      // Entrée et résultat : en-têtes immersifs avec retour superposé.
      body: _phase == _CrystalPhase.activating && _generation != null
          ? Stack(
              children: [
                Positioned.fill(
                  child: ExplorerGenerationTransition<CrystalBallReading>(
                    assetPath: explorerVideoAssetFor('crystal_ball')!,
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
                duration: const Duration(milliseconds: 260),
                child: switch (_phase) {
                  _CrystalPhase.entry => _buildEntry(),
                  _CrystalPhase.activating => const SizedBox.shrink(),
                  _CrystalPhase.result => _buildResult(),
                },
              ),
            ),
    );
  }

  Widget _buildEntry() => ListView(
    key: const ValueKey('crystal-entry'),
    padding: EdgeInsets.zero,
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    children: [
      ExplorerHero(
        experienceType: 'crystal_ball',
        showVideo: _restoreResolved,
        title: 'Une question, un peu d’espace.',
        subtitle: 'Pose ta question, je te dis ce que je vois.',
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 10, 24, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _question,
              maxLength: 280,
              minLines: 2,
              maxLines: 4,
              textInputAction: TextInputAction.done,
              scrollPadding: const EdgeInsets.only(bottom: 128),
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              decoration: explorerInputDecoration(
                label: 'Ta question ou ton intention',
                hint: 'Écris ta question ici…',
              ),
              onSubmitted: (_) => _createReading(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: AuryelText.body(color: Colors.redAccent)),
            ],
            const SizedBox(height: 18),
            ElevatedButton.icon(
              key: const Key('crystal-activate'),
              onPressed: _createReading,
              icon: const IconeGravee(IconeAuryel.etoile, taille: 20),
              label: const Text('Entrer dans la vision'),
            ),
            if (_lastReading != null) ...[
              const SizedBox(height: 10),
              ExplorerLastReadingLink(
                key: const Key('crystal-last-reading'),
                onTap: _showLastReading,
              ),
            ],
          ],
        ),
      ),
    ],
  );

  Widget _buildResult() {
    final reading = _reading!;
    return ListView(
      key: const ValueKey('crystal-result'),
      padding: EdgeInsets.zero,
      children: [
        ExplorerResultHeader(
          experienceType: 'crystal_ball',
          label: 'Ta vision',
          title: reading.visionTitle,
          quote: reading.vision,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ReadingSection(
                title: 'Ce que ta vision veut dire',
                text: reading.interpretation,
              ),
              _ReadingSection(
                title: 'Une piste pour maintenant',
                text: reading.guidance,
              ),
              const SizedBox(height: 28),
              // 18/11/2026 : chaque résultat se partage (#auryel).
              // 02/12/2026 : « Nouvelle question » (le serveur décide si une
              // nouvelle vision est possible, achat proposé sinon).
              BoutonPartagerResultat(
                content: ExplorerShareContent(
                  experienceType: 'crystal_ball',
                  label: 'BOULE DE CRISTAL',
                  phrase: ExplorerShareContent.shorten(reading.vision),
                  invitation: 'Et toi, que montre ta boule de cristal ?',
                ),
                guideName: ExplorerShareButton.guideNameFor(reading.advisorId),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                key: const Key('crystal-talk-to-guide'),
                onPressed: _talkToGuide,
                child: Text(coachText('En parler à mon guide')),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                key: const Key('crystal-new-question'),
                onPressed: _newQuestion,
                child: const Text('Nouvelle question'),
              ),
              ExplorerReportButton(
                experienceType: 'crystal_ball',
                readingId: reading.readingId,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReadingSection extends StatelessWidget {
  const _ReadingSection({required this.title, required this.text});
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) =>
      ExplorerResultSection(title: title, text: text, emptyPlaceholder: text);
}
