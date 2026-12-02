import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../services/review_prompter.dart';
import '../widgets/achat_tirage.dart'
    show estRefusSansTirage, ouvrirAchatTirage;
import '../widgets/explorer_du_jour.dart'
    show
        kExplorerPremiumRequis,
        kOffreDejaUtilisee,
        estOffreDejaUtilisee,
        messageQuotaExplorer;
import '../widgets/explorer_report_button.dart';
import '../api/api_client.dart';
import '../ads/ad_service.dart';
import '../analytics/first_party_analytics.dart';
import '../data/advisor_audio.dart';
import '../data/consultation.dart';
import '../data/daily_like_store.dart';
import '../data/daily_mission_tracker.dart';
import '../data/explorer_context.dart';
import '../data/tarot_deck.dart';
import '../data/tirage.dart';
import '../data/tirages_du_jour.dart';
import '../screens/chat_screen.dart';
import '../state/auryel_state.dart';
import '../screens/onboarding/email_auth_screen.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../state/rewards_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/advisors_carousel.dart';
import '../widgets/carte_a_partager.dart';
import '../widgets/gold_button.dart';
import '../widgets/tarot_card_back.dart';
import '../widgets/tarot_fan.dart';
import '../widgets/explorer_generation_transition.dart';
import '../widgets/explorer_screen_controls.dart';
import '../widgets/icones_gravees.dart';
import '../widgets/explorer_share.dart';
import '../config/app_mode.dart';
import '../data/cartes_reflexion.dart';

/// Onglet « Tirage » — l'utilisateur choisit LUI-MÊME 3 cartes parmi les 22
/// arcanes majeurs, mélangés une fois à l'ouverture. Aucune carte n'est servie
/// d'office, l'ordre des taps est conservé.
///
/// TIRAGE T3 : « Révéler mon tirage » **sauvegarde d'abord le tirage côté
/// backend** (`POST /api/tirages`, aucun crédit, aucun LLM). Ce n'est qu'après
/// un 201 que les cartes se retournent, avec les noms / interprétations /
/// lecture d'ensemble **RENDUS PAR LE SERVEUR** ([TirageResult]). Le deck local
/// ne sert plus qu'au choix visuel et au mapping `key -> assetPath`.
class TirageScreen extends StatefulWidget {
  const TirageScreen({
    super.key,
    this.selectorAudioOverride,
    this.initialResult,
    this.explorerGeneration = false,
  });

  /// Test uniquement : lecteur audio injecté dans le sélecteur de conseillers
  /// ouvert par « En parler » (aucun canal plateforme en test).
  final AdvisorAudio? selectorAudioOverride;
  final TirageResult? initialResult;

  /// True only for a new Tarot generation opened from Explorer. The daily
  /// draw and historical result screens keep their existing contract.
  final bool explorerGeneration;

  @override
  State<TirageScreen> createState() => _TirageScreenState();
}

/// États du bouton / bandeau de sauvegarde.
enum _SaveState { idle, saving, saved, saveRetryable, requiresAuthentication }

class _TirageScreenState extends State<TirageScreen> {
  final Random _random = Random();

  /// Copie mélangée UNE fois (ouverture de l'écran, ou « Recommencer »).
  late List<TarotArcana> _deck;

  /// Index (dans [_deck]) des cartes touchées, dans l'ordre exact des taps.
  final List<int> _selectedIndexes = [];

  bool _revealed = false;
  _SaveState _save = _SaveState.idle;
  bool _generationReady = true;
  bool _generationLoading = false;
  String? _generationError;

  /// Le serveur demande un tirage ou Premium : le voile propose l'achat.
  bool _generationPremiumRequired = false;

  /// Vérification impossible (réseau) : le voile propose « Réessayer ».
  bool _generationRetryable = false;
  String? _generationRequestKey;
  bool _generationAccessRequested = false;
  bool _dailyQuotaExhausted = false;

  /// Tirage canonique renvoyé par le serveur (source de vérité de l'affichage).
  TirageResult? _result;
  Future<TirageResult>? _explorerGeneration;

  /// Panneau de lecture (phase révélée) — indice de scroll « Voir la suite ».
  final ScrollController _revealScroll = ScrollController();
  bool _revealScrollable = false;
  bool _revealAtBottom = false;

  static const int _maxCards = 3;

  @override
  void initState() {
    super.initState();
    AuryelAds.instance.setProtectedExperienceActive(true);
    _deck = List.of(kTarotMajorArcana)..shuffle(_random);
    _result = widget.initialResult;
    _revealed = widget.initialResult != null;
    _save = widget.initialResult == null ? _SaveState.idle : _SaveState.saved;
    if (widget.explorerGeneration && widget.initialResult == null) {
      _generationReady = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.explorerGeneration &&
        widget.initialResult == null &&
        !_generationAccessRequested) {
      _generationAccessRequested = true;
      unawaited(_loadGenerationAccess());
    }
  }

  Future<void> _loadGenerationAccess() async {
    final auth = AuthScope.maybeOf(context);
    final rewards = auth?.rewardsApi;
    if (auth == null || rewards == null) {
      // Isolated legacy fixtures do not provide the rewards API. The server
      // remains authoritative when the real app is wired.
      if (mounted) setState(() => _generationReady = true);
      return;
    }
    setState(() {
      _generationLoading = true;
      _generationError = null;
      _generationPremiumRequired = false;
      _generationRetryable = false;
    });
    final token = await auth.currentToken();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      setState(() {
        _generationLoading = false;
        _generationRetryable = true;
        _generationError = 'Vérifie ta connexion pour continuer.';
      });
      return;
    }
    try {
      final status = await rewards.getExplorerGenerationStatus(
        bearer: token,
        experienceType: 'tarot',
      );
      if (!mounted) return;
      setState(() {
        _generationReady = status.canGenerate;
        _dailyQuotaExhausted = status.dailyQuotaExhausted;
        if (status.premiumRequired) {
          _generationPremiumRequired = true;
          _generationError = kExplorerPremiumRequis;
        } else if (_dailyQuotaExhausted) {
          _generationError = messageQuotaExplorer(context);
        } else if (!status.canGenerate) {
          _generationPremiumRequired = true;
          _generationError = _rewardRequiredMessage;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _generationReady = false;
        _generationRetryable = e.code != 'invalid_experience_type';
        _generationError = e.code == 'invalid_experience_type'
            ? 'Cette expérience est indisponible.'
            : 'La vérification n’a pas abouti. Réessaie dans un instant.';
      });
    } on ApiNetworkException {
      if (!mounted) return;
      setState(() {
        _generationReady = false;
        _generationRetryable = true;
        _generationError = 'Vérifie ta connexion pour continuer.';
      });
    } finally {
      if (mounted) setState(() => _generationLoading = false);
    }
  }

  /// 11/11/2026 : plus de déblocage par vidéo récompensée dans l'Explorer.
  /// Hors abonnement, seule l'expérience du jour est ouverte.
  String get _rewardRequiredMessage => kExplorerPremiumRequis;

  @override
  void dispose() {
    AuryelAds.instance.setProtectedExperienceActive(false);
    _revealScroll.dispose();
    super.dispose();
  }

  void _onRevealScrollMetrics() {
    if (!_revealScroll.hasClients) return;
    final p = _revealScroll.position;
    final scrollable = p.maxScrollExtent > 8;
    final atBottom = p.pixels >= p.maxScrollExtent - 24;
    if (scrollable != _revealScrollable || atBottom != _revealAtBottom) {
      setState(() {
        _revealScrollable = scrollable;
        _revealAtBottom = atBottom;
      });
    }
  }

  /// Ordre du deck mélangé (slugs) — pour les tests uniquement.
  @visibleForTesting
  List<String> get debugDeckKeys => _deck.map((c) => c.key).toList();

  /// Slugs sélectionnés, dans l'ordre exact des taps — pour les tests uniquement.
  @visibleForTesting
  List<String> get debugSelectionKeys =>
      _selectedIndexes.map((i) => _deck[i].key).toList();

  void _select(int deckIndex) {
    if (_revealed || _save == _SaveState.saving) return;
    if (_selectedIndexes.contains(deckIndex)) return;
    if (_selectedIndexes.length >= _maxCards) return;
    setState(() => _selectedIndexes.add(deckIndex));
  }

  List<String> get _selectedKeys =>
      _selectedIndexes.map((i) => _deck[i].key).toList(growable: false);

  /// « Révéler mon tirage » : sauvegarde backend PUIS révélation.
  Future<void> _saveAndReveal() async {
    if (_revealed ||
        _save == _SaveState.saving ||
        _selectedIndexes.length != _maxCards) {
      return;
    }
    final auth = AuthScope.of(context); // capturé avant tout await
    setState(() => _save = _SaveState.saving);

    final token = await auth.currentToken();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      setState(() => _save = _SaveState.requiresAuthentication);
      return;
    }

    try {
      final generation = trackExplorerGeneration(
        auth.tirageApi.create(
          bearer: token,
          cardKeys: _selectedKeys,
          experienceType: widget.explorerGeneration ? 'tarot' : null,
          idempotencyKey: widget.explorerGeneration
              ? (_generationRequestKey ??= generateIdempotencyKey('tarot'))
              : null,
        ),
      );
      if (widget.explorerGeneration) {
        setState(() {
          _explorerGeneration = generation;
        });
        return;
      }
      final result = await generation;
      if (!mounted) return;
      await _acceptTirage(result);
    } on ApiUnauthorizedException {
      await auth.invalidateSession();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
        (route) => false,
      );
    } on ApiNetworkException {
      if (!mounted) return;
      setState(() => _save = _SaveState.saveRetryable);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (estRefusSansTirage(e)) {
        await _proposerAchatPuisRelancer();
        return;
      }
      if (e.code == 'explorer_daily_quota_exhausted') {
        setState(() {
          _save = _SaveState.idle;
          _generationReady = false;
          _dailyQuotaExhausted = true;
          _generationError = messageQuotaExplorer(context);
        });
        return;
      }
      if (estOffreDejaUtilisee(e)) _signalerOffreDejaUtilisee();
      setState(() => _save = _SaveState.saveRetryable);
    }
  }

  /// `409 explorer_offer_already_used` : les cartes restent choisies, un
  /// message clair, puis « Réessayer ».
  void _signalerOffreDejaUtilisee() {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(const SnackBar(content: Text(kOffreDejaUtilisee)));
  }

  Future<void> _acceptTirage(TirageResult result) async {
    if (!mounted) return;
    setState(() {
      _explorerGeneration = null;
      _result = result;
      _revealed = true;
      _save = _SaveState.saved;
    });
    DailyMissionTracker().markDone(DailyMissionTracker.tirage);
    // 18/11/2026 : la carte du jour quitte l'onglet Tirages jusqu'à demain.
    if (!widget.explorerGeneration) {
      unawaited(TiragesDuJour.marquer(TiragesDuJour.carteDuJour));
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _onRevealScrollMetrics(),
    );
    await _storeExplorerContext(result);
  }

  /// Refus sans tirage : les trois cartes restent posées, l'achat est
  /// proposé, puis le tirage est relancé avec la même clé (sûr côté serveur).
  Future<void> _proposerAchatPuisRelancer() async {
    setState(() => _save = _SaveState.idle);
    final achete = await ouvrirAchatTirage(context, experienceType: 'tarot');
    if (!mounted) return;
    if (achete) {
      await _saveAndReveal();
      return;
    }
    setState(() {
      _generationReady = false;
      _generationPremiumRequired = true;
      _generationError = _rewardRequiredMessage;
    });
  }

  /// Bouton du voile : achat, puis nouvelle vérification serveur.
  Future<void> _debloquerDepuisVoile() async {
    final achete = await ouvrirAchatTirage(context, experienceType: 'tarot');
    if (!mounted || !achete) return;
    await _loadGenerationAccess();
  }

  Future<void> _failExplorerGeneration(Object error) async {
    if (error is ApiUnauthorizedException) {
      final auth = AuthScope.of(context);
      await auth.invalidateSession();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
        (route) => false,
      );
      return;
    }
    if (!mounted) return;
    if (error is ApiNetworkException) {
      setState(() {
        _explorerGeneration = null;
        _save = _SaveState.saveRetryable;
      });
      return;
    }
    if (estRefusSansTirage(error)) {
      setState(() => _explorerGeneration = null);
      await _proposerAchatPuisRelancer();
      return;
    }
    if (error is ApiException &&
        error.code == 'explorer_daily_quota_exhausted') {
      setState(() {
        _explorerGeneration = null;
        _save = _SaveState.idle;
        _generationReady = false;
        _dailyQuotaExhausted = true;
        _generationError = messageQuotaExplorer(context);
      });
      return;
    }
    if (estOffreDejaUtilisee(error)) _signalerOffreDejaUtilisee();
    setState(() {
      _explorerGeneration = null;
      _save = _SaveState.saveRetryable;
    });
  }

  String get _subtitle {
    switch (_selectedIndexes.length) {
      case 0:
        return 'Choisis trois cartes.';
      case 1:
        return 'Encore deux cartes…';
      case 2:
        return 'Encore une carte…';
      default:
        return pourIphone('Ton tirage est prêt.', 'Tes cartes sont prêtes.');
    }
  }

  /// Chemins des faces (ordre serveur = ordre de sélection), ou `null` avant
  /// révélation.
  List<String?> get _slotFaces {
    if (!_revealed || _result == null) {
      return const [null, null, null];
    }
    final cards = _result!.cards.isNotEmpty
        ? _result!.cards.map((c) => c.key).toList()
        : _result!.cardKeys;
    return [
      for (var i = 0; i < 3; i++)
        i < cards.length ? tarotArcanaByKey(cards[i])?.assetPath : null,
    ];
  }

  @override
  Widget build(BuildContext context) {
    // B8.4 — fond = TAPIS VIDE fourni (`tarot_table_blank.webp`), 3 emplacements
    // centraux libres. UNE seule représentation des cartes choisies : la carte
    // dos (`tarot_card_back.webp`) posée sur l'emplacement, qui se retourne sur
    // place à la révélation. Aucun récap, aucune 2e rangée d'images.
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: AuryelColors.backgroundGradient,
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                'assets/images/tarot_table_blank.webp',
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xE6120E17),
                      Color(0x73120E17),
                      Color(0x8C120E17),
                      Color(0xF2120E17),
                    ],
                    stops: [0.0, 0.34, 0.66, 1.0],
                  ),
                ),
              ),
            ),
            // LA représentation unique des cartes choisies (dos -> face sur
            // place). En dessous du contenu : la lecture, en phase révélée,
            // occupe un panneau bas qui ne recouvre jamais les cartes.
            Positioned.fill(
              child: IgnorePointer(
                child: _TapisCards(
                  count: _selectedIndexes.length,
                  revealed: _revealed,
                  faces: _slotFaces,
                ),
              ),
            ),
            SafeArea(
              child: _revealed
                  ? _buildReveal(context)
                  : _buildSelection(context),
            ),
            // Cœur « j'aime » local du tirage (inchangé).
            const Positioned(
              top: 4,
              right: 6,
              child: SafeArea(child: _TirageLikeButton()),
            ),
            if (widget.explorerGeneration && !_revealed && !_generationReady)
              Positioned.fill(child: _buildGenerationGate()),
            if (_explorerGeneration case final generation?)
              Positioned.fill(
                child: ExplorerGenerationTransition<TirageResult>(
                  assetPath: explorerVideoAssetFor('tarot')!,
                  result: generation,
                  onSuccess: _acceptTirage,
                  onError: _failExplorerGeneration,
                ),
              ),
            // Un contrôle Explorer unique, toujours au même emplacement, y
            // compris pendant la transition plein écran.
            Positioned(
              top: 4,
              left: 6,
              child: SafeArea(
                child: ExplorerBackButton(
                  tooltip: _revealed ? 'Retour' : 'Retour aux tirages',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGenerationGate() {
    // Tant que le serveur n'a pas répondu, aucun texte de paiement : un
    // compte Premium ou avec des tirages ne doit pas le voir passer.
    final loading = _generationLoading || _generationError == null;
    return ColoredBox(
      color: const Color(0xE6120E17),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                loading ? 'Vérification…' : 'Un nouveau tirage',
                textAlign: TextAlign.center,
                style: AuryelText.displaySerif(fontSize: 30),
              ),
              const SizedBox(height: 12),
              Text(
                loading ? 'Un instant.' : _generationError!,
                textAlign: TextAlign.center,
                style: AuryelText.body(color: AuryelColors.textMuted),
              ),
              const SizedBox(height: 22),
              if (loading)
                const CircularProgressIndicator()
              else if (_generationPremiumRequired)
                FilledButton(
                  key: const Key('tirage-gate-debloquer'),
                  onPressed: _debloquerDepuisVoile,
                  child: const Text('Débloquer ce tirage'),
                )
              else if (_generationRetryable)
                OutlinedButton(
                  key: const Key('tirage-gate-reessayer'),
                  onPressed: _loadGenerationAccess,
                  child: const Text('Réessayer'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Phase 1 — choix des 3 cartes (face cachée) + sauvegarde
  // ---------------------------------------------------------------------------

  Widget _buildSelection(BuildContext context) {
    final count = _selectedIndexes.length;
    return Column(
      children: [
        const SizedBox(height: 24),
        Text(
          pourIphone('Ton tirage', 'Tes cartes'),
          style: AuryelText.displaySerif(fontSize: 32),
        ).animate().fadeIn(duration: 500.ms),
        const SizedBox(height: 8),
        Text(
          _subtitle,
          textAlign: TextAlign.center,
          style: AuryelText.quote(fontSize: 17),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AuryelColors.hairlineGold),
            color: AuryelColors.glassSurface,
          ),
          child: Text(
            '$count / $_maxCards',
            style: AuryelText.body(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
              letterSpacing: 1,
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Éventail des 22 arcanes en haut (inchangé). Les cartes choisies se
        // POSENT sur les emplacements du tapis (overlay `_TapisCards`) — pas de
        // récap ailleurs.
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Align(
              alignment: Alignment.topCenter,
              child: FractionallySizedBox(
                heightFactor: 0.62,
                child: Opacity(
                  opacity: count == _maxCards ? 0.72 : 1,
                  child: TarotFan(
                    count: _deck.length,
                    selectionNumberFor: _selectionNumber,
                    onTap: _select,
                    enabled:
                        !_revealed &&
                        _save != _SaveState.saving &&
                        count < _maxCards,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (count == _maxCards) _buildSaveArea(),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildSaveArea() {
    final saving = _save == _SaveState.saving;
    final retry = _save == _SaveState.saveRetryable;
    final needsAuth = _save == _SaveState.requiresAuthentication;

    String? message;
    if (saving) {
      message = 'Enregistrement de ton tirage…';
    } else if (retry) {
      message = "Impossible d'enregistrer ton tirage pour le moment.";
    } else if (needsAuth) {
      message = 'Reconnecte-toi pour enregistrer ton tirage.';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 4, 28, 8),
      child: Column(
        children: [
          if (message != null) ...[
            Text(
              message,
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 12.5,
                color: saving ? AuryelColors.textMuted : AuryelColors.goldLight,
              ),
            ),
            const SizedBox(height: 10),
          ],
          AuryelGoldButton(
            label: saving
                ? 'Enregistrement…'
                : (retry
                      ? 'Réessayer'
                      : pourIphone(
                          'Révéler mon tirage',
                          'Retourner mes cartes',
                        )),
            enabled: !saving,
            onTap: _saveAndReveal,
          ).animate().fadeIn(duration: 300.ms),
        ],
      ),
    );
  }

  /// Rang (1..3) de la carte [deckIndex] dans la sélection, ou `null`.
  int? _selectionNumber(int deckIndex) {
    final pos = _selectedIndexes.indexOf(deckIndex);
    return pos == -1 ? null : pos + 1;
  }

  // ---------------------------------------------------------------------------
  // Phase 2 — révélation (données SERVEUR) + lecture + CTA
  // ---------------------------------------------------------------------------

  /// TIRAGE « EN PARLER » (J6-F2 §13) — l'utilisateur choisit LUI-MÊME le
  /// conseiller (plus de `selectedAdvisor` automatique), puis :
  ///
  ///  A. un fil existe déjà pour ce conseiller -> on rouvre CE fil, tirage en
  ///     attente ;
  ///  B. aucun fil -> `controller.openAdvisor()` puis ChatScreen sur le fil
  ///     renvoyé, tirage en attente.
  ///
  /// Le `tirage_id` n'est envoyé qu'avec le PREMIER message (géré par
  /// ChatScreen) : ouvrir le chat n'envoie rien au serveur, ne consomme aucun
  /// crédit, n'appelle jamais `changeAdvisor` / ne PATCH aucun profil.
  String _tirageContext(TirageResult result) {
    final cards = result.cards
        .map((card) => '- ${card.name}')
        .where((line) => line != '- ')
        .join('\n');
    final interpretation = (result.reading ?? '').trim().isNotEmpty
        ? result.reading!.trim()
        : result.combinedInterpretation.trim();
    return 'J’aimerais parler de mon tirage avec toi.\n\n'
        'Mon tirage :\n${cards.isEmpty ? result.cardKeys.join(', ') : cards}'
        '${interpretation.isEmpty ? '' : '\n\nRésumé :\n$interpretation'}\n\n'
        'J’aimerais mieux comprendre ce qu’il signifie pour moi.';
  }

  Future<ExplorerContext?> _storeExplorerContext(TirageResult result) async {
    final state = AuryelStateScope.of(context);
    final auth = AuthScope.maybeOf(context);
    final advisor = advisorByName(state.selectedAdvisor ?? '');
    final userId = auth?.account?.userId ?? state.userId ?? '';
    if (userId.isEmpty) return null;
    final explorerContext = ExplorerContext.fromTirage(
      result: result,
      userId: userId,
      advisorId: advisor.guideKey,
    );
    try {
      await ExplorerContextStore().save(explorerContext);
    } catch (_) {
      // Le mécanisme Tarot serveur (`tirage_id`) reste la source de vérité.
      // Une panne du cache local ne doit pas empêcher la révélation.
    }
    if (!mounted) return explorerContext;
    final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);
    unawaited(
      analytics?.log(
        'explorer_experience_completed',
        properties: {'source_type': explorerContext.sourceType},
        idempotencyKey: 'explorer_completed:${explorerContext.sourceId}',
      ),
    );
    unawaited(
      analytics?.log(
        'explorer_result_viewed',
        properties: {'source_type': explorerContext.sourceType},
        idempotencyKey: 'explorer_result:${explorerContext.sourceId}',
      ),
    );
    unawaited(ReviewPrompter.instance.onExplorerResultViewed());
    return explorerContext;
  }

  Future<void> _talkAboutTirage(TirageResult result) async {
    final tirageId = result.tirageId;
    final controller = ConsultationScope.maybeReadOf(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final state = AuryelStateScope.of(context);
    final advisor = advisorByName(state.selectedAdvisor ?? '');
    final auth = AuthScope.maybeOf(context);
    final userId = auth?.account?.userId ?? state.userId ?? '';
    final explorerContext = ExplorerContext.fromTirage(
      result: result,
      userId: userId,
      advisorId: advisor.guideKey,
    );
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        'explorer_talk_to_guide_clicked',
        properties: {
          'source_type': explorerContext.sourceType,
          'advisor_id': advisor.guideKey,
        },
        idempotencyKey: 'explorer_talk:${explorerContext.sourceId}',
      ),
    );

    // On repart de la liste serveur à jour : « fil existant » ne doit pas
    // dépendre d'un état périmé.
    await controller?.refreshConsultations();
    if (!mounted) return;

    ConsultationSummaryDto? known;
    for (final consultation
        in controller?.consultations ?? const <ConsultationSummaryDto>[]) {
      if (consultation.advisorId == advisor.guideKey) {
        known = consultation;
        break;
      }
    }
    final existing = known;
    if (existing != null) {
      unawaited(
        FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
          'explorer_context_attached',
          properties: {
            'source_type': explorerContext.sourceType,
            'advisor_id': advisor.guideKey,
          },
          idempotencyKey: 'explorer_attached:${explorerContext.sourceId}',
        ),
      );
      navigator.push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            consultationId: existing.id,
            advisor: advisor,
            tirageId: tirageId,
            initialMessage: _tirageContext(result),
            explorerContext: explorerContext,
          ),
        ),
      );
      return;
    }
    if (controller == null) return;

    try {
      final dto = await controller.openAdvisor(advisor.guideKey);
      if (!mounted) return;
      navigator.push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            consultationId: dto.id,
            advisor: advisor,
            tirageId: tirageId,
            initialMessage: _tirageContext(result),
            explorerContext: explorerContext,
          ),
        ),
      );
      unawaited(
        FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
          'explorer_context_attached',
          properties: {
            'source_type': explorerContext.sourceType,
            'advisor_id': advisor.guideKey,
          },
          idempotencyKey: 'explorer_attached:${explorerContext.sourceId}',
        ),
      );
    } on ApiUnauthorizedException {
      await AuthScope.of(context).invalidateSession();
      if (!mounted) return;
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
        (route) => false,
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Connexion impossible — réessaie.')),
      );
    }
  }

  Widget _buildReveal(BuildContext context) {
    final result = _result!;
    // Ordre = celui renvoyé par le serveur (= ordre de sélection).
    final cards = result.cards.isNotEmpty
        ? result.cards
        : [
            for (final k in result.cardKeys)
              TirageCardDto(key: k, name: k, interpretation: ''),
          ];

    // B8.4 §17-18 — AUCUNE nouvelle rangée d'images : ce sont les 3 cartes
    // POSÉES SUR LE TAPIS (overlay `_TapisCards`) qui se retournent. Ici, sous
    // les cartes, uniquement la LECTURE, dans un panneau bas scrollable.
    // TIRAGE-UX §6 — les 3 cartes (overlay `_TapisCards`, `_cy` remonté)
    // deviennent le centre visuel. 19/10/2026 : le panneau de lecture démarre
    // SOUS les cartes (calculé depuis leur position réelle), le texte ne
    // défile plus jamais par-dessus, quel que soit le format d'écran.
    final mq = MediaQuery.of(context);
    final cardsBottom =
        mq.size.height * (_TapisCards._cyReveal + _TapisCards._cardHFrac / 2);
    return LayoutBuilder(
      builder: (context, box) {
        final panelTop = (cardsBottom + 8 - mq.padding.top).clamp(
          44.0,
          box.maxHeight * 0.62,
        );
        return Stack(
          children: [
            Positioned(
              top: 10,
              left: 0,
              right: 0,
              child: Center(
                child: Text(
                  pourIphone('Ton tirage est prêt.', 'Tes cartes sont prêtes.'),
                  style: AuryelText.quote(fontSize: 18),
                ),
              ),
            ),
            Positioned(
              top: panelTop,
              left: 0,
              right: 0,
              bottom: 0,
              child: _revealPanel(cards, result),
            ),
          ],
        );
      },
    );
  }

  Widget _revealPanel(List<TirageCardDto> cards, TirageResult result) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00120E17), Color(0xF2120E17)],
          stops: [0.0, 0.14],
        ),
      ),
      child: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (n) {
              _onRevealScrollMetrics();
              return false;
            },
            child: SingleChildScrollView(
              controller: _revealScroll,
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < cards.length; i++) ...[
                    _CardDetail(index: i, card: cards[i]),
                    if (i < cards.length - 1) ...[
                      const SizedBox(height: 16),
                      const Divider(
                        color: AuryelColors.hairlineGold,
                        height: 1,
                        thickness: 1,
                      ),
                      const SizedBox(height: 16),
                    ] else
                      const SizedBox(height: 22),
                  ],
                  // TIRAGE-UX — plus de recopie des 3 explications : une
                  // vraie SYNTHÈSE qui relie les cartes et conclut. Le
                  // champ serveur `combined_interpretation` n'étant qu'un
                  // assemblage de ces mêmes textes, on ne l'affiche plus
                  // ici (double lecture supprimée).
                  _TirageSynthesis(cards: cards, reading: result.reading),
                  const SizedBox(height: 24),
                  // 18/11/2026 (test sur téléphone) : un vrai « Partager »
                  // pour le tirage de 3 cartes (#auryel), jamais en détresse.
                  if (cards.isNotEmpty &&
                      !(ConsultationScope.maybeReadOf(context)?.distress ??
                          false)) ...[
                    BoutonPartagerResultat(
                      content: ExplorerShareContent(
                        experienceType: 'tarot',
                        label: 'TIRAGE DE TAROT',
                        phrase: ExplorerShareContent.shorten(
                          '${cards.map((c) => c.name).join(' · ')}. '
                          '${modeReflexion ? 'Trois cartes pour réfléchir à ma situation.' : cards.last.interpretation}',
                        ),
                        invitation: 'Et toi, que disent tes cartes ?',
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  AuryelGoldButton(
                    label: coachText('En parler à mon guide'),
                    onTap: () => _talkAboutTirage(result),
                  ),
                  // Étape 7 (11/11/2026) : la carte réellement tirée à
                  // partager (jamais en détresse, jamais la lecture perso).
                  if (cards.isNotEmpty &&
                      !(ConsultationScope.maybeReadOf(context)?.distress ??
                          false))
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: OutlinedButton(
                        key: const Key('tirage-carte-du-jour'),
                        onPressed: () {
                          final nom = AuryelStateScope.of(context)
                              .selectedAdvisor;
                          final carte = CarteDuJour.depuis(
                            cards.last.key,
                            guide: (nom == null || nom.isEmpty)
                                ? coachText('ton guide')
                                : nom,
                          );
                          if (carte != null) {
                            ouvrirCarteAPartager(context, carte: carte);
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          side: const BorderSide(color: AuryelColors.gold),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          'Créer ma carte du jour',
                          style: AuryelText.body(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AuryelColors.goldLight,
                          ),
                        ),
                      ),
                    ),
                  // 18/11/2026 (Nathanyel) : plus de « Recommencer le
                  // tirage » ; un tirage par jour, on n'en retire pas un autre.
                  const SizedBox(height: 12),
                  ExplorerReportButton(
                    experienceType: 'tarot',
                    readingId: result.tirageId,
                  ),
                ],
              ),
            ),
          ),
          // TIRAGE-UX §7 — indice de scroll : chevron + « Voir la suite »,
          // léger va-et-vient vertical, RETIRÉ de l'arbre une fois le bas
          // atteint (ou si le contenu tient déjà à l'écran) — donc aucune
          // animation résiduelle.
          if (_revealScrollable && !_revealAtBottom)
            const Positioned(
              left: 0,
              right: 0,
              bottom: 6,
              child: IgnorePointer(child: _ScrollHint()),
            ),
        ],
      ),
    );
  }
}

/// Indice « il y a une suite » : chevron bas + libellé court. Petit va-et-vient
/// vertical FINI (quelques allers-retours puis repos) — jamais d'animation
/// infinie, pour ne pas bloquer `pumpAndSettle`. Le widget est de toute façon
/// retiré de l'arbre dès qu'on a assez scrollé.
class _ScrollHint extends StatelessWidget {
  const _ScrollHint();

  @override
  Widget build(BuildContext context) {
    final chevron =
        const PhosphorIcon(
              PhosphorIconsBold.caretDown,
              size: 13,
              color: AuryelColors.goldLight,
            )
            .animate(onPlay: (c) => c.repeat(reverse: true, count: 6))
            .moveY(
              begin: -2,
              end: 3,
              duration: 650.ms,
              curve: Curves.easeInOut,
            );

    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: AuryelColors.backgroundDeep.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AuryelColors.gold.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Voir la suite',
              style: AuryelText.body(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(width: 6),
            chevron,
          ],
        ),
      ),
    );
  }
}

/// B8.4 §12-18 — LA représentation unique des cartes choisies : jusqu'à 3
/// cartes DOS (`tarot_card_back.webp`) posées sur les 3 emplacements CENTRAUX du
/// tapis vide, qui se retournent SUR PLACE (même position, même taille) à la
/// révélation. Overlay `IgnorePointer` : les taps passent vers l'éventail / les
/// boutons.
class _TapisCards extends StatelessWidget {
  const _TapisCards({
    required this.count,
    required this.revealed,
    required this.faces,
  });

  final int count;
  final bool revealed;
  final List<String?> faces;

  // Emplacements des 3 cartes sur le TAPIS VIDE (fractions d'écran), calibrés
  // sur tarot_table_blank.webp. En SÉLECTION : sous l'éventail (`_cySelect`).
  // APRÈS RÉVÉLATION (`_cyReveal`) : nettement remontées — les cartes
  // deviennent le centre visuel, moins d'espace mort au-dessus (TIRAGE-UX §6).
  static const List<double> _cx = [0.255, 0.500, 0.745];
  static const double _cySelect = 0.545;
  static const double _cyReveal = 0.40;
  static const double _cardHFrac = 0.165; // hauteur carte / hauteur écran
  static const double _ratio = 781 / 1312; // w/h de tarot_card_back.webp

  double get _cy => revealed ? _cyReveal : _cySelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final h = c.maxHeight;
        final cardH = h * _cardHFrac;
        final cardW = cardH * _ratio;
        // Le groupe de cartes glisse doucement vers le haut à la révélation
        // (mêmes positions X, même taille — seule la hauteur du groupe change).
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(end: _cy),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          builder: (context, cy, _) => Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < 3; i++)
                if (revealed || i < count)
                  Positioned(
                    left: w * _cx[i] - cardW / 2,
                    top: h * cy - cardH / 2,
                    width: cardW,
                    height: cardH,
                    child: _Slot(
                      index: i,
                      revealed: revealed,
                      facePath: faces.length > i ? faces[i] : null,
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({
    required this.index,
    required this.revealed,
    required this.facePath,
  });

  final int index;
  final bool revealed;
  final String? facePath;

  @override
  Widget build(BuildContext context) {
    final showFace = revealed && facePath != null;
    final Widget child = showFace
        ? ClipRRect(
            key: ValueKey('tarot-reveal-$index'),
            borderRadius: BorderRadius.circular(10),
            child: Image.asset(facePath!, fit: BoxFit.contain),
          )
        : Stack(
            key: const ValueKey('back'),
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              const Positioned.fill(child: TarotCardBack(selected: true)),
              Positioned(top: -10, child: _NumberPastille(number: index + 1)),
            ],
          );
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (w, anim) {
        // Retournement Y simple.
        final rotate = Tween<double>(begin: 3.1416 / 2, end: 0).animate(anim);
        return AnimatedBuilder(
          animation: rotate,
          child: w,
          builder: (_, ch) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY(rotate.value),
            child: Opacity(opacity: anim.value, child: ch),
          ),
        );
      },
      child: child,
    );
  }
}

/// Pastille or numérotée (1/2/3) posée sur le coin d'une carte de l'emplacement.
class _NumberPastille extends StatelessWidget {
  const _NumberPastille({required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: AuryelColors.goldGradient,
      ),
      child: Text(
        '$number',
        style: AuryelText.body(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AuryelColors.backgroundDeep,
        ),
      ),
    );
  }
}

/// B8.3 §4-D — cœur « j'aime » local du tirage du jour (bucket `tarot`).
class _TirageLikeButton extends StatefulWidget {
  const _TirageLikeButton();

  @override
  State<_TirageLikeButton> createState() => _TirageLikeButtonState();
}

class _TirageLikeButtonState extends State<_TirageLikeButton> {
  final DailyLikeStore _store = DailyLikeStore(bucket: 'tarot');
  bool _liked = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await _store.isLikedToday();
      if (mounted) setState(() => _liked = v);
    } catch (_) {
      /* défaut : non aimé */
    }
  }

  Future<void> _toggle() async {
    if (_busy) return;
    _busy = true;
    setState(() => _liked = !_liked);
    try {
      final v = await _store.toggleToday();
      if (mounted && v != _liked) setState(() => _liked = v);
    } catch (_) {
      /* garde l'état optimiste */
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: _liked
          ? 'Retirer le tirage des favoris'
          : 'Ajouter le tirage aux favoris',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _toggle,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: IconeGravee(
              IconeAuryel.coeur,
              taille: 20,
              couleur: _liked ? AuryelColors.goldLight : AuryelColors.textMuted,
              active: _liked,
            ),
          ),
        ),
      ),
    );
  }
}

/// Synthèse / morale du tirage : relie les 3 cartes par leur POSITION (décor /
/// nœud / direction) sans recopier aucune interprétation individuelle, et
/// conclut sur une note « piste, pas certitude » (ton évocateur Auryel). La
/// lecture fine reliée à la situation se fait ensuite avec le conseiller.
class _TirageSynthesis extends StatelessWidget {
  const _TirageSynthesis({required this.cards, this.reading});

  final List<TirageCardDto> cards;

  /// Lecture écrite par le guide : remplace le texte générique quand elle
  /// existe.
  final String? reading;

  bool get _hasReading => (reading ?? '').trim().isNotEmpty;

  String _name(int i) {
    if (i < 0 || i >= cards.length) return '';
    final n = cards[i].name.trim();
    return n.isEmpty ? cards[i].key.trim() : n;
  }

  String get _body {
    if (modeReflexion) return coachText(kEnsembleReflexion);
    if (cards.length < 3) {
      return 'Prises ensemble, ces cartes dessinent un même mouvement.';
    }
    return coachText(
      '« ${_name(0)} » pose le décor, « ${_name(1)} » montre ce qui se '
      'joue vraiment, « ${_name(2)} » indique la direction qui se dessine. '
      'La lecture reliée à ta situation se fait avec ton guide.',
    );
  }

  @override
  Widget build(BuildContext context) {
    // Bloc PREMIUM distinct des interprétations carte par carte : fond de
    // surface, liseré doré, coin arrondi. La logique du texte est inchangée.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _hasReading
                ? coachText('LA LECTURE DE TON GUIDE')
                : 'LA LECTURE D’ENSEMBLE',
            style: AuryelText.overline(color: AuryelColors.goldLight)
                .copyWith(fontSize: 10, letterSpacing: 2.2),
          ),
          const SizedBox(height: 6),
          Text(
            'Ce que dit l’ensemble',
            style: AuryelText.displaySerif(fontSize: 24),
          ),
          const SizedBox(height: 10),
          Text(
            _hasReading ? reading!.trim() : _body,
            key: const Key('tirage-synthesis-body'),
            style: AuryelText.bodyText(
              color: _hasReading
                  ? AuryelColors.textCream
                  : AuryelColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bloc « Carte N » + nom + interprétation — **texte serveur** ([TirageCardDto]).
class _CardDetail extends StatelessWidget {
  const _CardDetail({required this.index, required this.card});

  final int index;
  final TirageCardDto card;

  /// Rôle de la position, cohérent avec la lecture d'ensemble.
  static const _roles = ['LE DÉCOR', 'CE QUI SE JOUE', 'LA DIRECTION'];

  @override
  Widget build(BuildContext context) {
    final label = AuryelText.overline(color: AuryelColors.goldLight)
        .copyWith(fontSize: 10, letterSpacing: 2.2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          children: [
            Text('Carte ${index + 1}', style: label),
            if (index < _roles.length)
              Text(
                '  ·  ${modeReflexion ? kPlacesReflexion[index] : _roles[index]}',
                style: label,
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(card.name, style: AuryelText.displaySerif(fontSize: 26)),
        const SizedBox(height: 8),
        Text(
          // iPhone : une question de réflexion, jamais une annonce.
          modeReflexion
              ? questionReflexion(card.key, index)
              : card.interpretation,
          style: AuryelText.bodyText(color: AuryelColors.textSecondary),
        ),
      ],
    );
  }
}
