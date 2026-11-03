import '../analytics/journey.dart';

import 'dart:math' as math;
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../api/ai_report_api.dart';
import '../api/api_client.dart';
import '../config/ads_config.dart';
import '../data/consultation.dart';
import '../data/purchase.dart';
import '../data/advisor_audio.dart';
import '../data/chat_tirage.dart';
import '../data/consultation_intro.dart';
import '../data/discovery_quiz.dart';
import '../data/quiz_answers_sync.dart';
import '../data/gender_prefs.dart';
import '../data/install_referrer.dart';
import '../web/install_nudge.dart';
import '../web/pending_question_store.dart';
import '../web/wa_code.dart';
import '../web/web_platform.dart' as web_platform;
import '../web/web_push_logic.dart';
import '../widgets/chat_tirage_row.dart';
import '../widgets/install_nudge_bubble.dart';
import 'web_push_screen.dart';
import '../web/wa_arrival.dart';
import '../data/explorer_context.dart';
import '../data/portrait_variant.dart';
import '../data/streak_sync.dart';
import '../analytics/first_party_analytics.dart';
import '../data/content_recommendation.dart';
import '../state/auth_controller.dart';
import '../state/auryel_state.dart';
import '../state/consultation_controller.dart';
import '../state/purchase_controller.dart';
import '../state/rewards_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/gift_wheel_dialog.dart';
import '../widgets/locked_reply_bubble.dart';
import '../widgets/advisors_carousel.dart';
import '../widgets/ai_report_sheet.dart';
import '../widgets/ai_transparency_note.dart';
import '../widgets/main_nav_scope.dart';
import '../widgets/premium_decor.dart';
import '../notifications/morning_permission_prompt.dart';
import 'adult_gate.dart';
import 'onboarding/email_auth_screen.dart';
import 'premium_screen.dart';
import '../widgets/session_end_sheet.dart';
import 'rewards_wallet_screen.dart';
import 'ebook_reader_screen.dart';
import 'meditation_library_screen.dart';
import 'exercise_detail_screen.dart';

/// Au-delà de ce délai sans réponse, l'indicateur de saisie ajoute une
/// phrase douce (« … réfléchit encore… ») : en 4G lente, la réponse de l'IA
/// peut prendre plusieurs dizaines de secondes (délai réseau : 60 s).
const Duration kChatSlowReplyHintDelay = Duration(seconds: 8);

/// Délai de présentation naturel après réception de la réponse réelle.
/// Le réseau n’est jamais ralenti : seule l’apparition de la réponse est
/// temporisée pendant que l’indicateur de saisie reste visible.
Duration consultationReplyPresentationDelay(
  String reply, {
  int variationMs = 0,
}) {
  final length = reply.trim().length;
  final base = length < 120
      ? 1800
      : length < 420
      ? 3200
      : 5200;
  return Duration(milliseconds: (base + variationMs).clamp(1500, 8000));
}

/// Chat réel connecté à `POST /api/consultation/message` (F3 + F4).
///
/// - À l'ouverture (F4) : si une consultation active existe déjà dans
///   [ConsultationScope], on la reprend directement — en-tête au bon
///   conseiller backend, temps restant visible, AUCUNE confirmation.
/// - Sinon (F3) : le 1er message déclenche la confirmation « consultation de
///   2 h ». Le backend reste seule source de vérité : aucun décompte local.
/// - 200 -> l'état renvoyé (consultation + quota) est aussi poussé dans
///   [ConsultationController] pour le reste de l'app.
/// - 402 -> mur Premium (quota resynchronisé, aucune session fabriquée).
///   401 -> purge session + retour login. Réseau/5xx -> texte conservé +
///   bouton Réessayer, sans dupliquer la bulle.
/// - Reprise d'une session active : l'historique backend est chargé UNE seule
///   fois via `GET /api/consultation/messages` (lecture seule, aucun crédit,
///   aucun POST). Le `consultation_id` renvoyé doit correspondre à la session
///   active, sinon rien n'est injecté. Un échec de ce chargement n'empêche
///   jamais d'écrire : un retry discret est proposé.
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.advisor,
    this.consultationId,
    this.tirageId,
    this.initialMessage,
    this.explorerContext,
    this.aiReportApi,
    this.portraitVariantId,
    this.onboardingIntro = false,
    this.onFirstConsultationExitToHome,
    this.introAudioOverride,
    this.onIntroReady,
    this.playIntroAudio = true,
    this.resumeQuestion,
  });

  /// Version web : question en suspens à relancer telle quelle (retour du
  /// paiement Stripe). `null` partout ailleurs.
  final PendingQuestion? resumeQuestion;

  /// Conseiller du fil. Sur le chemin multi-consultations (J6-F2), il est
  /// AUTORITAIRE : il correspond au `advisor_id` du fil ciblé et n'est jamais
  /// remplacé par `AuryelState.selectedAdvisor` ni par `kAdvisors.first`. Sur le
  /// chemin hérité (sans [consultationId]), il sert d'affichage tant que le
  /// backend n'a pas renvoyé de consultation, puis `consultation.advisor_id`
  /// prime.
  final AdvisorInfo advisor;

  /// J6-F2 — identifiant EXACT du fil à reprendre. Fourni, ChatScreen cible ce
  /// fil précis : historique via `?consultation_id=<id>`, chaque envoi porte
  /// `consultation_id`, aucun repli vers « le dernier fil du compte ». Absent
  /// -> comportement hérité (fil courant choisi par le backend).
  final String? consultationId;

  /// Signalement d'une réponse IA. Test uniquement en injection directe ; en
  /// production on retombe sur `AuthScope.maybeOf(context)?.aiReportApi`.
  final AiReportApi? aiReportApi;
  final String? portraitVariantId;
  final bool onboardingIntro;
  final VoidCallback? onFirstConsultationExitToHome;
  final AdvisorAudio? introAudioOverride;
  final VoidCallback? onIntroReady;

  /// Faux quand le vocal de présentation a déjà été joué (fiche du guide).
  final bool playIntroAudio;

  /// T3 — tirage à rattacher à la consultation. Envoyé avec le PREMIER message
  /// tant qu'il n'a pas obtenu un 200 ; ni le passage ici ni le clic du CTA
  /// « En parler avec … » n'ouvrent une consultation ou ne consomment de crédit.
  final String? tirageId;

  /// Contexte préparé par un écran qui souhaite en parler au conseiller.
  /// Il reste un brouillon : aucune consultation ni consommation n’a lieu
  /// avant l’envoi explicite du premier message.
  final String? initialMessage;

  /// Contexte structuré provenant d'Explorer. Il n'est jamais rendu comme un
  /// message utilisateur ; pour Tarot, son `tirage_id` continue d'emprunter
  /// le contrat serveur existant au premier message réel.
  final ExplorerContext? explorerContext;

  /// Exposé pour les tests : formatage de `seconds_remaining`.
  static String debugFormatRemaining(int seconds) =>
      _ChatScreenState.formatRemaining(seconds);

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatMessage {
  const _ChatMessage({
    required this.fromUser,
    required this.text,
    this.messageId,
    this.recommendation,
    this.tirage,
  });
  final bool fromUser;
  final String text;

  /// Identifiant stable backend de la réponse assistant — sert à cibler le
  /// signalement. `null` pour un message utilisateur ou une réponse d'un
  /// backend qui ne l'expose pas encore (le signalement retombe alors sur le
  /// `consultation_id`).
  final String? messageId;
  final ContentRecommendation? recommendation;

  /// Tirage de cartes du guide, montré avant le texte.
  final ChatTirage? tirage;
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();

  final List<_ChatMessage> _messages = [];
  ConsultationDto? _consultation;

  bool _sending = false;
  bool _pendingRewardedMicro = false;
  bool _firstMessageConfirmed = false;

  /// Message en cours d'envoi / en échec — renvoyé tel quel, jamais dupliqué.
  String? _pending;
  String? _pendingIdempotencyKey;
  String? _networkError;

  bool _noCredit = false;
  QuotaDto? _noCreditQuota;

  /// Une réponse du guide est arrivée pendant cette visite : en partant, on
  /// propose « Ce qu'on retient » + « Ça t'a aidé ? » (01/11/2026).
  bool _repliedThisVisit = false;

  /// Feuille de fin de séance déjà passée : le retour se fait normalement.
  bool _endSheetDone = false;

  /// Détresse signalée par le serveur (`distress` du 402 ou du quota) :
  /// panneau de fin de temps sans aucune promotion, avec la ligne d'aide.
  bool _noCreditDistress = false;

  bool _seeded = false;
  bool _introPrepared = false;

  /// Bulles d'accueil déjà en tête de liste : l'historique s'insère après.
  int _introLineCount = 0;

  /// Vrai pendant que le guide « écrit » un message d'accueil.
  bool _introTyping = false;
  AdvisorAudio? _introAudio;
  bool _firstRealUserMessageTracked = false;

  /// Réponses du guide reçues pendant cette visite (parcours, 03/11/2026).
  int _repliesThisVisit = 0;
  final Set<String> _recommendationBusy = <String>{};

  /// Chargement de l'historique backend : tenté au plus une fois par ouverture
  /// (le retry remet le drapeau à `false`). `_historyLoading` / `_historyError`
  /// ne pilotent qu'un bandeau discret — jamais le blocage de la saisie.
  AuthController? _auth;
  bool _historyRequested = false;
  bool _historyLoading = false;
  bool _historyError = false;
  Timer? _replyDelayTimer;
  Completer<void>? _replyDelayCompleter;

  /// Exposé pour les tests.
  @visibleForTesting
  bool get debugHistoryError => _historyError;

  /// T3 — tirage rattaché au PREMIER message. Effacé après le premier 200 (les
  /// messages suivants n'envoient plus `tirage_id`) ; CONSERVÉ sur réseau /
  /// timeout / 5xx / 402 pour que le retry garde le contexte.
  String? _pendingTirageId;
  String? _pendingExplorerContextId;

  /// Exposé pour les tests.
  @visibleForTesting
  String? get debugPendingTirageId => _pendingTirageId;

  @override
  void initState() {
    super.initState();
    Journey.at('chat');
    _pendingTirageId =
        widget.tirageId ?? widget.explorerContext?.payload['tirage_id'];
    _pendingExplorerContextId = widget.explorerContext?.sourceId;
    _input.text = widget.initialMessage?.trim() ?? '';
    // Web sur ordinateur : Entrée envoie, Maj+Entrée va à la ligne. Mobile
    // (applis et navigateurs de téléphone) : inchangé.
    if (isDesktopWeb()) _inputFocus.onKeyEvent = _onInputKey;
    final resume = widget.resumeQuestion;
    if (resume != null) {
      // Reprise exacte : même texte, même clé d'idempotence, même aperçu.
      _pending = resume.message;
      _pendingIdempotencyKey = resume.idempotencyKey;
      _teaserId = resume.teaserId;
      _firstMessageConfirmed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_resumePendingQuestion());
      });
    }
  }

  /// Retour du paiement web : attend l'historique du fil puis renvoie la
  /// question en suspens (le serveur rend la réponse préparée).
  Future<void> _resumePendingQuestion() async {
    if (_historyRequested) {
      try {
        await _historyDone.future.timeout(const Duration(seconds: 15));
      } catch (_) {}
    }
    if (!mounted || _pending == null || _sending) return;
    await _onSendPressed();
  }

  /// Version web : garde la question en suspens avant de partir payer (le
  /// paiement Stripe recharge la page).
  Future<void> _rememberPendingForPayment() async {
    final text = _pending;
    final userId = _auth?.account?.userId;
    if (!kIsWeb || text == null || userId == null || userId.isEmpty) return;
    await const PendingQuestionStore().save(
      PendingQuestion(
        userId: userId,
        consultationId: _threadId,
        guideKey: _headerAdvisor.guideKey,
        message: text,
        teaserId: _teaserId,
        idempotencyKey: _pendingIdempotencyKey,
        savedAt: DateTime.now(),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seeded) return;
    _seeded = true;
    _auth = AuthScope.maybeOf(context);

    // J6-F2 — fil ciblé explicitement : on reprend CE fil, jamais « le dernier
    // du compte ». Le conseiller fourni fait autorité. Historique en lecture
    // seule via `?consultation_id=<id>`.
    if (widget.consultationId != null && widget.consultationId!.isNotEmpty) {
      _firstMessageConfirmed = true; // fil existant -> pas de confirmation
      _loadHistory();
      _prepareOnboardingIntro();
      return;
    }

    // F4 / TIMER-D.1 — reprise d'une consultation LOGIQUE déjà ouverte : on
    // part du state partagé, pas d'un écran vierge. `hasResumableConsultation`
    // (et non `hasActiveSession`) : l'historique reste visible même hors
    // fenêtre de 5 min et même si le portefeuille de temps est bas. Lecture
    // seule, aucun POST.
    final controller = ConsultationScope.maybeReadOf(context);
    if (controller != null && controller.hasResumableConsultation) {
      _consultation = controller.active;
      _firstMessageConfirmed =
          true; // consultation existante -> pas de confirmation
      _loadHistory();
      _prepareOnboardingIntro();
    }
  }

  /// Accueil du guide (3 bulles locales). Installé au 1er passage depuis
  /// l'onboarding, puis RÉAFFICHÉ en tête du même fil à chaque réouverture
  /// (avant : le fil rouvert depuis l'accueil paraissait vide).
  Future<void> _prepareOnboardingIntro() async {
    if (_introPrepared) return;
    final auth = _auth;
    final threadId = _threadId;
    final accountId = auth?.account?.userId;
    if (threadId == null || accountId == null || accountId.isEmpty) return;
    _introPrepared = true;
    final store = ConsultationIntroStore();
    final installed = await store.isInstalled(
      userId: accountId,
      consultationId: threadId,
    );
    // 09/10/2026 : TOUTE discussion qui démarre sans historique (depuis
    // l'onboarding OU depuis l'accueil) commence par l'accueil du guide.
    var fresh = !installed && widget.onboardingIntro;
    if (!installed && !widget.onboardingIntro) {
      await _historyDone.future;
      if (!mounted || _historyError || _serverHistoryCount != 0) return;
      fresh = true;
    }
    if (!installed) {
      await store.markInstalled(userId: accountId, consultationId: threadId);
    }
    if (!mounted) return;
    // L'esquisse de personnalité n'est faite qu'une fois par compte : la
    // toute première rencontre, quel que soit le chemin.
    DateTime? birthDate;
    // Quiz de découverte : la toute 1re rencontre s'ouvre sur le sujet
    // choisi (question + amorces adaptées), une seule fois par compte.
    QuizAnswers? quiz;
    if (fresh && !await store.isSketchShown(userId: accountId)) {
      if (!mounted) return;
      final stateElement = context
          .getElementForInheritedWidgetOfExactType<AuryelStateScope>();
      final appState = stateElement?.widget is AuryelStateScope
          ? (stateElement!.widget as AuryelStateScope).notifier
          : null;
      birthDate = appState?.birthDate;
      final answers = appState?.quizAnswers;
      if (answers != null && answers.theme != null) quiz = answers;
      if (birthDate != null || quiz != null) {
        await store.markSketchShown(userId: accountId);
      }
      if (quiz != null) {
        await store.markQuizThread(userId: accountId, consultationId: threadId);
        final auth = _auth;
        if (auth != null) {
          unawaited(
            QuizAnswersSync.sendIfNeeded(
              answers: quiz,
              send: auth.sendOnboardingAnswers,
            ),
          );
        }
      }
    } else if (!fresh) {
      birthDate = await store.sketchBirthDateFor(
        userId: accountId,
        consultationId: threadId,
      );
    }
    if (fresh && birthDate != null) {
      await store.rememberSketchThread(
        userId: accountId,
        consultationId: threadId,
        birthDate: birthDate,
      );
    }
    if (!mounted) return;
    // Fil rouvert : le texte exact de son accueil (la salutation dépend de
    // l'heure). Anciens fils sans texte gardé : accueil recalculé.
    var texts = fresh
        ? null
        : await store.introLinesFor(
            userId: accountId,
            consultationId: threadId,
          );
    if (texts == null) {
      final gender = await GenderPrefs.load();
      if (!mounted) return;
      final stateElement = context
          .getElementForInheritedWidgetOfExactType<AuryelStateScope>();
      final firstName = stateElement?.widget is AuryelStateScope
          ? (stateElement!.widget as AuryelStateScope).notifier?.firstName
          : null;
      // Compte venu de WhatsApp : le guide reprend le fil (1re rencontre
      // seulement ; erreur / délai -> accueil normal). VERSION WEB seulement
      // (seule porte d'entrée de l'accueil WhatsApp) : Android / iOS
      // n'attendent jamais le réseau pour afficher l'accueil.
      var wa = WaContext.none;
      if ((kIsWeb || InstallReferrerWa.arrivedThisSession) &&
          fresh &&
          WaArrival.api != null) {
        final auth = AuthScope.maybeOf(context);
        wa = await WaArrival.contextFor(await auth?.currentToken());
        if (!mounted) return;
      }
      final fromWhatsapp =
          wa.fromWhatsapp &&
          (wa.guideKey == null || wa.guideKey == widget.advisor.guideKey);
      texts = ConsultationIntroStore.introLines(
        widget.advisor,
        birthDate,
        firstName: (firstName?.trim().isNotEmpty ?? false)
            ? firstName
            : (fromWhatsapp ? wa.firstName : firstName),
        gender: gender,
        seed: accountId,
        fromWhatsapp: fromWhatsapp,
        whatsappThemeLabel: fromWhatsapp ? wa.themeLabel : null,
        whatsappSummary: fromWhatsapp ? wa.whatsappSummary : null,
        whatsappThemePhrase: fromWhatsapp ? wa.themePhrase : null,
        quiz: quiz,
      );
      if (fresh) {
        await store.rememberIntroLines(
          userId: accountId,
          consultationId: threadId,
          lines: texts,
        );
      }
    }
    if (!mounted) return;
    // Amorces du sujet choisi au quiz (fil de la 1re rencontre).
    final quizThread =
        quiz != null ||
        (!fresh &&
            await store.isQuizThread(
              userId: accountId,
              consultationId: threadId,
            ));
    if (!mounted) return;
    if (quizThread) {
      final stateElement = context
          .getElementForInheritedWidgetOfExactType<AuryelStateScope>();
      final answers =
          quiz ??
          (stateElement?.widget is AuryelStateScope
              ? (stateElement!.widget as AuryelStateScope).notifier?.quizAnswers
              : null);
      final starters = answers == null
          ? const <QuizStarter>[]
          : quizStarters(answers);
      if (starters.isNotEmpty) {
        _quizStarters = [
          for (final st in starters) (st.label, null, st.prefill),
        ];
      }
    }
    final lines = [
      for (final text in texts) _ChatMessage(fromUser: false, text: text),
    ];
    if (!fresh) {
      // Fil rouvert : l'accueil fait partie de l'historique, affiché d'un bloc.
      setState(() {
        _introLineCount = lines.length;
        _messages.insertAll(0, lines);
      });
    } else {
      // Première rencontre : le guide écrit ses messages un par un, avec
      // « écrit… » entre chaque, comme une vraie conversation.
      for (final line in lines) {
        setState(() => _introTyping = true);
        await Future<void>.delayed(
          Duration(milliseconds: 900 + line.text.length * 14),
        );
        if (!mounted) return;
        setState(() {
          _introTyping = false;
          _messages.insert(_introLineCount.clamp(0, _messages.length), line);
          _introLineCount++;
        });
        _scrollToEnd();
      }
    }
    if (widget.onboardingIntro) widget.onIntroReady?.call();
    // Le vocal a déjà été joué sur la fiche du guide : pas de double voix.
    if (installed || !widget.playIntroAudio) return;
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        'advisor_intro_started',
        properties: {'advisor_id': widget.advisor.guideKey},
        idempotencyKey: 'advisor_intro_started:$threadId',
      ),
    );
    _introAudio = widget.introAudioOverride ?? AudioPlayersAdvisorAudio();
    try {
      await _introAudio!.play(widget.advisor.voicePath);
    } finally {
      if (mounted) {
        unawaited(
          FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
            'advisor_intro_completed',
            properties: {'advisor_id': widget.advisor.guideKey},
            idempotencyKey: 'advisor_intro_completed:$threadId',
          ),
        );
      }
    }
    _scrollToEnd();
  }

  /// Identifiant du fil courant : le fil ciblé (J6-F2) prime, sinon la
  /// consultation logique du state partagé.
  String? get _threadId => widget.consultationId ?? _consultation?.id;

  /// Charge l'historique de la consultation active. Lecture seule : aucun
  /// crédit, aucun POST. N'injecte les messages QUE si le `consultation_id`
  /// renvoyé correspond à la session active. Idempotent tant que
  /// `_historyRequested` est vrai (protège contre un `didChangeDependencies`
  /// rappelé).
  /// Terminé quand le chargement d'historique est fini (succès ou échec).
  final Completer<void> _historyDone = Completer<void>();

  /// Messages renvoyés par le serveur pour ce fil (null = inconnu).
  int? _serverHistoryCount;

  Future<void> _loadHistory() async {
    try {
      await _loadHistoryInner();
    } finally {
      if (!_historyDone.isCompleted) _historyDone.complete();
    }
  }

  Future<void> _loadHistoryInner() async {
    if (_historyRequested) return;
    final auth = _auth;
    final activeId = _threadId;
    if (auth == null || activeId == null || activeId.isEmpty) return;

    _historyRequested = true;
    setState(() {
      _historyLoading = true;
      _historyError = false;
    });

    try {
      final token = await auth.currentToken();
      if (!mounted) return;
      if (token == null || token.isEmpty) {
        setState(() => _historyLoading = false);
        return;
      }
      // J6-F2 — toujours cibler le fil réellement repris. Le chemin issu de
      // l'état partagé possède lui aussi un identifiant fiable (`activeId`) :
      // ne pas retomber sur le choix serveur du « dernier fil ».
      final res = await auth.consultationApi.getMessages(
        bearer: token,
        consultationId: activeId,
      );
      if (!mounted) return;

      // consultation_id inattendu / inaccessible -> on n'injecte AUCUN message
      // (jamais l'historique d'un autre fil), et on affiche le bandeau d'erreur
      // contrôlée si le fil ciblé est introuvable.
      if (res.consultationId == null || res.consultationId != activeId) {
        if (widget.consultationId != null) {
          _failHistory();
          return;
        }
        setState(() => _historyLoading = false);
        return;
      }

      final restored = <_ChatMessage>[
        for (final m in res.messages)
          if (m.content.trim().isNotEmpty)
            _ChatMessage(
              fromUser: m.isUser,
              text: m.isUser || m.tirage == null
                  ? m.content
                  : m.tirage!.displayText(m.content),
              messageId: m.messageId,
              recommendation: m.recommendation,
              // Relecture de l'historique : cartes déjà retournées.
              tirage: m.isUser ? null : m.tirage,
            ),
      ];
      _serverHistoryCount = restored.length;
      setState(() {
        _historyLoading = false;
        // Inséré en tête : d'éventuels messages tapés pendant le chargement
        // restent après l'historique, dans l'ordre.
        if (restored.isNotEmpty) {
          _messages.insertAll(
            _introLineCount.clamp(0, _messages.length),
            restored,
          );
        }
      });
      _scrollToEnd();
    } on ApiUnauthorizedException {
      // Un simple chargement d'historique ne casse pas la session : le
      // prochain envoi de message traitera le 401 proprement.
      _failHistory();
    } on ApiNetworkException {
      _failHistory();
    } on ApiException {
      _failHistory();
    } catch (_) {
      _failHistory();
    }
  }

  void _failHistory() {
    if (!mounted) return;
    setState(() {
      _historyLoading = false;
      _historyError = true;
    });
  }

  void _retryHistory() {
    _historyRequested = false;
    _loadHistory();
  }

  @override
  void dispose() {
    _replyDelayTimer?.cancel();
    _replyDelayCompleter?.complete();
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    unawaited(_introAudio?.stop());
    _introAudio?.dispose();
    super.dispose();
  }

  AdvisorInfo get _headerAdvisor {
    // J6-F2 — fil ciblé : le conseiller fourni fait autorité (il correspond au
    // `advisor_id` du fil). Aucun repli vers `selectedAdvisor` / `kAdvisors`.
    if (widget.consultationId != null) return widget.advisor;
    return advisorByGuideKey(_consultation?.advisorId) ?? widget.advisor;
  }

  /// Roue cadeau déjà proposée sur cet écran (le serveur garantit l'unicité).
  bool _giftWheelTried = false;

  /// Web (iPhone pas installé) : le guide propose d'ajouter Auryel à l'écran
  /// d'accueil après 10 min de discussion. Affichage seul.
  DateTime? _firstSendAt;
  int? _remainingAtFirstSend;
  bool _installNudgeVisible = false;
  bool _installNudgeDone = false;

  Future<void> _maybeShowInstallNudge(ConsultationMessageResponse res) async {
    if (!kIsWeb || _installNudgeDone || _installNudgeVisible) return;
    final env = web_platform.readWebPushEnv();
    final start = _remainingAtFirstSend;
    final now = res.time?.totalRemainingSeconds;
    final consumed = (start != null && now != null && start > now)
        ? Duration(seconds: start - now)
        : Duration.zero;
    final since = _firstSendAt == null
        ? Duration.zero
        : DateTime.now().difference(_firstSendAt!);
    final distress =
        res.quota.distress ||
        (ConsultationScope.maybeReadOf(context)?.distress ?? false);
    final (count, day) = await const InstallNudgePrefs().read();
    if (!mounted) return;
    final show = shouldShowInstallNudge(
      step: webPushStep(env),
      distress: distress,
      consumed: consumed,
      sinceFirstMessage: since,
      shownCount: count,
      lastShownDay: day,
      now: DateTime.now(),
    );
    if (!show) return;
    _installNudgeDone = true;
    await const InstallNudgePrefs().markShown(DateTime.now());
    if (!mounted) return;
    setState(() => _installNudgeVisible = true);
    _scrollToEnd();
  }

  Future<void> _installNudgeOpenSafari() async {
    web_platform.openWebUrl(
      safariOpenUrl(
        path: web_platform.webCurrentPath(),
        waCode: WaCodeStore.current,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (!mounted || !web_platform.webPageVisible()) return;
    // Safari ne s'est pas ouvert : la page complète, avec les gestes.
    await openWebPushScreen(context);
  }

  Widget _installNudgeBubble() {
    final env = web_platform.readWebPushEnv();
    final device = detectWebDevice(
      env.userAgent,
      maxTouchPoints: env.maxTouchPoints,
    );
    final stateElement = context
        .getElementForInheritedWidgetOfExactType<AuryelStateScope>();
    final firstName = stateElement?.widget is AuryelStateScope
        ? (stateElement!.widget as AuryelStateScope).notifier?.firstName
        : null;
    return InstallNudgeBubble(
      text: installNudgeText(firstName),
      steps: installNudgeSteps(device, env.userAgent),
      onOpenSafari: installNudgeOffersSafari(device)
          ? _installNudgeOpenSafari
          : null,
      onLater: () => setState(() => _installNudgeVisible = false),
      onHowTo: () => openWebPushScreen(context),
    );
  }

  /// Réponse en suspens : 1re phrase du guide quand le temps est épuisé.
  bool _teaserTried = false;

  /// Messages dont le tirage n'a pas encore été montré (animation unique).
  final Set<_ChatMessage> _animateTirage = Set.identity();

  /// Messages dont le texte attend la fin du retournement des cartes.
  final Set<_ChatMessage> _tirageTextHidden = Set.identity();

  void _revealTirageText(_ChatMessage m) {
    if (!mounted || !_tirageTextHidden.contains(m)) return;
    setState(() => _tirageTextHidden.remove(m));
    _scrollToEnd();
  }

  String? _teaserId;
  String? _teaserSentence;

  /// Amorces propres au sujet du quiz de découverte (sinon les 4 thèmes).
  List<(String, IconData?, String)>? _quizStarters;

  /// Amorce du premier message : pré-remplit le champ, sans envoyer.
  void _useStarter(String text) {
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {});
    _inputFocus.requestFocus();
  }

  KeyEventResult _onInputKey(FocusNode node, KeyEvent event) {
    if (!isSendShortcut(
      event,
      shift: HardwareKeyboard.instance.isShiftPressed,
    )) {
      return KeyEventResult.ignored;
    }
    if (_canSend) unawaited(_onSendPressed());
    return KeyEventResult.handled;
  }

  bool get _canSend {
    if (_sending || _noCredit) return false;
    return _pending != null || _input.text.trim().isNotEmpty;
  }

  Future<void> _onSendPressed() async {
    if (_sending || _noCredit) return;
    final text = _pending ?? _input.text.trim();
    if (text.isEmpty) return;

    // Capturé avant tout `await` : aucun usage de `context` après une frontière async.
    final auth = AuthScope.of(context);
    final consultation = ConsultationScope.maybeReadOf(context);

    // Confirmation avant le TOUT PREMIER message d'une session.
    if (_consultation == null && !_firstMessageConfirmed) {
      final ok = await _confirmFirstMessage();
      if (ok != true) return; // Annuler -> aucun POST, texte conservé
      _firstMessageConfirmed = true;
    }
    if (!mounted) return;

    if (kIsWeb && _firstSendAt == null) {
      _firstSendAt = DateTime.now();
      _remainingAtFirstSend = consultation?.time?.totalRemainingSeconds;
    }
    if (_pending == null) {
      _pending = text;
      // Clé opaque, stable pour cette tentative et indépendante du contenu
      // sensible du message. Elle est conservée sur retry/timeout/402.
      _pendingIdempotencyKey = generateIdempotencyKey('consultation_message');
      _input.clear();
    }
    setState(() {
      _sending = true;
      _networkError = null;
    });
    _scrollToEnd();

    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) {
        await _goToLogin(auth);
        return;
      }
      final res = await auth.consultationApi.sendMessage(
        bearer: token,
        message: text,
        // J6-F2 — chemin multi-consultations : chaque envoi cible le fil exact.
        // Chemin hérité (consultationId null) : body inchangé.
        consultationId: widget.consultationId,
        tirageId: _pendingTirageId,
        explorerContextId: _pendingExplorerContextId,
        idempotencyKey: _pendingIdempotencyKey,
        rewardedMicro: _pendingRewardedMicro,
        teaserId: _teaserId,
      );
      if (!mounted) return;
      await _waitBeforeShowingReply(res.reply);
      if (!mounted) return;
      final showCreditChoices =
          _pendingRewardedMicro && (res.time?.totalRemainingSeconds ?? 0) <= 0;
      // F4 — l'état renvoyé alimente aussi le state partagé de l'app.
      consultation?.updateFromMessageResponse(res);
      setState(() {
        _messages.add(
          _ChatMessage(fromUser: true, text: displayMessageContent(_pending!)),
        );
        _messages.add(
          _ChatMessage(
            fromUser: false,
            text: res.tirage?.displayText(res.reply) ?? res.reply,
            messageId: res.replyMessageId,
            recommendation: res.recommendation,
            tirage: res.tirage,
          ),
        );
        // Première apparition : les cartes se retournent une par une.
        if (res.tirage != null) {
          final m = _messages.last;
          _animateTirage.add(m);
          // Le texte de la lecture vient APRÈS les cartes retournées
          // (filet : au plus la durée de l'animation + 1 s).
          _tirageTextHidden.add(m);
          Timer(
            ChatTirageRow.flipTotal(res.tirage!.cards.length) +
                const Duration(seconds: 1),
            () => _revealTirageText(m),
          );
        }
        _consultation = res.consultation ?? _consultation;
        _repliedThisVisit = true;
        _pending = null;
        _pendingIdempotencyKey = null;
        _pendingRewardedMicro = false;
        _teaserId = null;
        _teaserSentence = null;
        _sending = false;
        _noCredit = showCreditChoices;
        _noCreditQuota = showCreditChoices ? res.quota : null;
        _noCreditDistress = showCreditChoices && res.quota.distress;
        // T3 — le tirage a été rattaché : plus jamais renvoyé sur cette session.
        _pendingTirageId = null;
        _pendingExplorerContextId = null;
      });
      // Web : la question est partie, plus rien à reprendre après paiement.
      if (kIsWeb) unawaited(const PendingQuestionStore().clear());
      // Web, iPhone pas installé : après 10 min, le guide propose l'ajout.
      if (kIsWeb) unawaited(_maybeShowInstallNudge(res));
      // Série de jours : un message au guide valide la journée.
      unawaited(StreakSync.instance.record(StreakAction.chat));
      // Parcours : 1er message (une fois par installation), réponse reçue.
      _repliesThisVisit++;
      Journey.once('first_message_sent');
      Journey.log('guide_reply_received', {'replies': _repliesThisVisit});
      if (showCreditChoices && !res.quota.isPremium) {
        Journey.once('free_time_ended');
      }
      if (!_firstRealUserMessageTracked) {
        _firstRealUserMessageTracked = true;
        unawaited(
          FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
            'first_real_user_message_sent',
            properties: {'advisor_id': _headerAdvisor.guideKey},
            idempotencyKey:
                'first_real_user_message_sent:${_threadId ?? 'new'}',
          ),
        );
      }
      _scrollToEnd();
      final remaining = res.time?.totalRemainingSeconds;
      if (!_giftWheelTried &&
          res.quota.isPremium == false &&
          !res.quota.distress &&
          remaining != null &&
          remaining <= 20) {
        // Dernières secondes gratuites : la roue cadeau passe avant la
        // demande de notifications (jamais deux fenêtres empilées).
        unawaited(_maybeOfferGiftWheel(quota: res.quota));
      } else {
        // Autorisation des notifications proposée APRÈS un vrai échange avec
        // le guide (jamais à l'ouverture), une seule fois.
        unawaited(
          MorningPermissionPrompt.afterGuideReply(
            context,
            guideName: _headerAdvisor.name,
          ),
        );
      }
    } on ApiUnauthorizedException {
      await _goToLogin(auth);
    } on ApiNoCreditException catch (e) {
      if (!mounted) return;
      // TIMER-D.1 — 402 : cas principal `time_exhausted` (l'ancien `no_credit`
      // reste supporté, même chemin HTTP). On resynchronise `time` + `quota`
      // depuis le corps SANS fabriquer de session.
      final quota = _quotaFrom(e.body);
      final distress = e.body['distress'] == true || quota?.distress == true;
      final time = ConsultationTimeState.maybeFromJson(e.body['time']);
      consultation?.applyExhausted(time: time, quota: quota);
      setState(() {
        _sending = false;
        // Le brouillon et sa clé restent associés à cette tentative : après
        // un droit confirmé, l'utilisateur pourra appuyer explicitement sur
        // Envoyer, sans recréer une intention ni perdre son texte.
        _pending = text;
        _noCredit = true;
        _noCreditQuota = quota;
        _noCreditDistress = distress;
      });
      if (quota?.isPremium != true) Journey.once('free_time_ended');
      // Détresse : ni roue, ni aperçu, ni relance (garde-fou serveur doublé
      // côté app).
      if (distress) return;
      // Roue cadeau : une seule fois, si le serveur l'autorise. Gagnée -> le
      // message bloqué repart tout seul avec les minutes offertes.
      if (!_giftWheelTried && quota?.isPremium == false) {
        final won = await _maybeOfferGiftWheel(quota: quota);
        if (won && mounted) {
          setState(() {
            _noCredit = false;
            _noCreditQuota = null;
          });
          unawaited(_onSendPressed());
          return;
        }
      }
      // Réponse en suspens : le guide a préparé sa réponse, on en montre la
      // 1re phrase (une fois par jour, jamais en détresse : décidé serveur).
      if (quota?.isPremium == false) await _maybeShowTeaser(text);
    } on ApiForbiddenException catch (e) {
      if (!mounted) return;
      final code = e.code ?? e.body['error']?.toString();
      if (code == kMinorDeclaredCode) {
        // Message du serveur déjà affiché (fenêtre sobre) : rien d'autre,
        // ni écran d'âge, ni offre, ni « le serveur n'a pas répondu ».
        setState(() {
          _sending = false;
          _networkError = null;
        });
        return;
      }
      if (code == 'age_verification_required' || code == 'adult_required') {
        // Ce N'EST PAS une panne serveur : aucun « le serveur n'a pas
        // répondu », aucun retry. On renvoie vers le parcours 18+ existant
        // (AdultGate), qui refait autorité serveur et route vers `needsDob`
        // (`age_verification_required`) ou l'écran bloqué (`adult_required`).
        _routeToAgeGate();
      } else {
        // Autre 403 (hors périmètre de ce lot) : comportement inchangé.
        _failNetwork('Le serveur n’a pas répondu. Réessaie dans un instant.');
      }
    } on ApiNetworkException {
      _failNetwork('Connexion impossible. Ton message n’a pas été envoyé.');
    } on ApiException catch (e) {
      if (e.code == 'consultation_request_processing') {
        _failNetwork(
          'Ta demande est encore en cours. Réessaie dans un instant.',
        );
        return;
      }
      if (e.statusCode == 404 && e.code == 'tirage_not_found') {
        // T3 — le tirage rattaché n'existe plus côté serveur. Aucun crédit n'a
        // été consommé (garanti backend). On abandonne le contexte tirage et on
        // laisse l'utilisateur réessayer / continuer sans lui — pas de crash,
        // pas de boucle.
        if (!mounted) return;
        setState(() {
          _sending = false;
          _pendingTirageId = null;
          _networkError =
              "Ce tirage n'est plus disponible. Tu peux revenir à ton "
              'tirage ou continuer la conversation.';
        });
        return;
      }
      _failNetwork('Le serveur n’a pas répondu. Réessaie dans un instant.');
    } catch (_) {
      _failNetwork('Une erreur est survenue. Réessaie.');
    }
  }

  Future<void> _waitBeforeShowingReply(String reply) {
    final delay = consultationReplyPresentationDelay(reply);
    final completer = Completer<void>();
    _replyDelayTimer?.cancel();
    _replyDelayCompleter?.complete();
    _replyDelayCompleter = completer;
    _replyDelayTimer = Timer(delay, () {
      _replyDelayTimer = null;
      _replyDelayCompleter = null;
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }

  /// Roue cadeau (09/10/2026) : proposée une seule fois quand le temps
  /// gratuit s'épuise. Le serveur décide de l'éligibilité (gratuit, jamais
  /// utilisée, pas de détresse) et crédite les minutes. `true` si crédité.
  Future<bool> _maybeOfferGiftWheel({required QuotaDto? quota}) async {
    if (_giftWheelTried || quota == null || quota.isPremium) return false;
    _giftWheelTried = true;
    final auth = AuthScope.of(context);
    final consultation = ConsultationScope.maybeReadOf(context);
    final api = auth.rewardsApi;
    if (api == null) return false;
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty || !mounted) return false;
      final check = await api.checkGiftWheel(token);
      if (!check.eligible || !mounted) return false;
      // Clavier fermé AVANT la fenêtre : sur le web, le champ encore actif
      // absorbait le 1er appui dans la roue (« Continuer » sans effet).
      FocusManager.instance.primaryFocus?.unfocus();
      final result = await GiftWheelDialog.show(
        context,
        guideName: _headerAdvisor.name,
        onSpin: () async {
          try {
            return await api.spinGiftWheel(token);
          } catch (_) {
            return null;
          }
        },
      );
      if (result == null || !result.credited || !mounted) return false;
      final q = result.quota;
      consultation?.applyExhausted(
        time: ConsultationTimeState.maybeFromJson(result.time),
        quota: q == null ? null : QuotaDto.fromJson(q),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _maybeShowTeaser(String text) async {
    if (_teaserTried || _teaserSentence != null || !mounted) return;
    _teaserTried = true;
    final auth = AuthScope.of(context);
    setState(() => _sending = true);
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) return;
      final t = await auth.consultationApi.fetchTeaser(
        bearer: token,
        message: text,
      );
      if (!mounted || !t.eligible) return;
      setState(() {
        _teaserId = t.teaserId;
        _teaserSentence = t.firstSentence;
      });
      _scrollToEnd();
    } catch (_) {
      // Aperçu facultatif : l'écran de fin de temps reste affiché.
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  QuotaDto? _quotaFrom(Map<String, dynamic> body) {
    final q = body['quota'];
    if (q is! Map<String, dynamic>) return null;
    // Le 402 porte le solde Rewarded au niveau racine pour préserver le
    // contrat historique de `quota`. On le fusionne uniquement pour l'UX :
    // la décision d'accorder le droit reste serveur.
    final extra = <String, dynamic>{};
    final rewarded = body['rewarded'];
    if (rewarded is Map<String, dynamic> &&
        !q.containsKey('questions_available')) {
      extra['rewarded'] = rewarded;
    }
    // `distress` est porté au niveau racine du 402 : on le reporte dans le
    // quota pour que tout l'app (accueil, Premium) masque les promotions.
    if (body['distress'] == true && q['distress'] != true) {
      extra['distress'] = true;
    }
    return QuotaDto.fromJson(extra.isEmpty ? q : {...q, ...extra});
  }

  void _failNetwork(String message) {
    if (!mounted) return;
    setState(() {
      _sending = false;
      _networkError = message; // _pending conservé -> retry sans duplication
    });
  }

  Future<void> _openCreditPath(
    Widget destination, {
    bool rewarded = false,
  }) async {
    await _rememberPendingForPayment();
    if (!mounted) return;
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => destination));
    if (!mounted) return;
    final consultation = ConsultationScope.maybeReadOf(context);
    final rewards = RewardsScope.maybeReadOf(context);
    await consultation?.refresh();
    await rewards?.refresh();
    if (!mounted) return;
    final seconds = consultation?.time?.totalRemainingSeconds ?? 0;
    final questions =
        rewards?.questionsAvailable ??
        consultation?.quota?.questionsAvailable ??
        0;
    if (seconds > 0 || questions > 0) {
      setState(() {
        _noCredit = false;
        if (rewarded) _pendingRewardedMicro = true;
        _noCreditQuota = null;
        _networkError = null;
      });
    }
  }

  Future<void> _goToLogin(AuthController auth) async {
    await auth.invalidateSession();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
      (route) => false,
    );
  }

  /// Refus 403 lié à l'âge sur une mutation de consultation. Le message n'est
  /// PAS parti (aucune bulle). On réutilise [AdultGate] — pas de second système
  /// d'âge : `forceServerCheck` lui fait refaire autorité serveur, puis il
  /// route lui-même vers `needsDob` (`age_verification_required`) ou vers
  /// l'écran bloqué (`adult_required`).
  void _routeToAgeGate() {
    setState(() {
      _sending = false;
      _pending = null; // le message n'a pas été envoyé
      _networkError = null;
    });
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const AdultGate(forceServerCheck: true),
      ),
      (route) => false,
    );
  }

  Future<bool?> _confirmFirstMessage() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AuryelColors.surface,
        title: Text(
          'Ouvrir une consultation',
          style: AuryelText.display(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'Ce premier message ouvre ta consultation. Le temps se décompte '
          'ensuite de ton temps disponible.',
          style: AuryelText.body(
            fontSize: 13.5,
            color: AuryelColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Annuler',
              style: AuryelText.body(color: AuryelColors.textMuted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Commencer',
              style: AuryelText.body(
                color: AuryelColors.goldLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Signalement d'UNE réponse conseiller/IA (jamais un message utilisateur).
  /// La feuille ne confirme qu'en cas de 2xx serveur réel ; sinon elle reste
  /// ouverte avec un message d'erreur (aucun faux succès).
  ///
  /// [messageId] : identifiant stable de la réponse ciblée quand le backend
  /// l'a fourni. `null` pour une réponse ancienne -> le signalement reste
  /// exploitable via `consultation_id` seul (jamais de `message_id` inventé).
  Future<void> _reportResponse(String? messageId) async {
    final auth = AuthScope.maybeOf(context);
    final api = widget.aiReportApi ?? auth?.aiReportApi;
    final consultationId =
        _threadId ?? ConsultationScope.maybeReadOf(context)?.active?.id;
    final messenger = ScaffoldMessenger.of(context);

    final submitted = await showAiReportSheet(
      context,
      onSubmit: (reason, comment) async {
        if (api == null || auth == null) return false; // pas de faux succès
        final token = await auth.currentToken();
        if (token == null || token.isEmpty) return false;
        try {
          await api.report(
            bearer: token,
            reason: reason,
            // `message_id` cible la réponse exacte quand il existe ; sinon
            // `AiReportApi` l'omet et `consultation_id` sert de contexte.
            messageId: messageId,
            consultationId: consultationId,
            comment: comment,
          );
          return true;
        } catch (_) {
          return false;
        }
      },
    );
    if (!mounted || !submitted) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Merci. Ton signalement a bien été transmis.'),
      ),
    );
  }

  void _scrollToEnd() {
    void settle(int attempt) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // History insertion can trigger more than one layout pass. Do not
        // commit to an extent of zero while the restored children are still
        // being laid out.
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        if (!_scroll.hasClients && attempt < 4) {
          settle(attempt + 1);
          return;
        }
        if (!_scroll.hasClients) return;
        if (_scroll.position.maxScrollExtent == 0 && attempt < 4) {
          settle(attempt + 1);
          return;
        }
        await _scroll.animateTo(
          _scroll.position.minScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    }

    settle(0);
  }

  /// TIMER-D.1/D.2 — `seconds` = portefeuille de temps TOTAL (`time.total`).
  /// « 7 h 42 min disponibles » / « Temps de consultation épuisé ». Jamais de
  /// countdown seconde par seconde.
  static String formatRemaining(int seconds) {
    if (seconds <= 0) return 'Temps de consultation épuisé';
    return '${ConsultationController.formatTotalTime(seconds)} disponibles';
  }

  /// TIMER-D.2 — statut d'en-tête (le temps est dans la pastille) :
  ///  - fenêtre active  -> « Consultation en cours »
  ///  - hors fenêtre    -> « Répond tout de suite » (jamais « expirée »)
  ///  - temps épuisé    -> « Temps de consultation épuisé »
  ///  - pas de consultation -> invite d'ouverture.
  String _statusLine() {
    if (_sending || _introTyping) return '${_headerAdvisor.name} écrit…';
    final c = _consultation;
    if (c == null) return 'Ton guide t’écoute';
    final controller = ConsultationScope.maybeReadOf(context);
    final total = controller?.time?.totalRemainingSeconds ?? c.secondsRemaining;
    // Le temps lui-même est dans la pastille dorée à droite (01/11/2026).
    if (total <= 0) return formatRemaining(total);
    if (controller?.windowActive ?? false) return 'Consultation en cours';
    return 'Répond tout de suite';
  }

  /// Pastille de l'en-tête (01/11/2026) : temps disponible court
  /// (« 18 min », « Épuisé ») ; `null` tant que le temps est inconnu.
  String? _headerTimeLabel() {
    // Temps du compte (serveur), connu même avant le premier message d'un
    // fil repris ; à défaut celui de la consultation ouverte.
    final controller = ConsultationScope.maybeReadOf(context);
    final total =
        controller?.time?.totalRemainingSeconds ??
        _consultation?.secondsRemaining;
    if (total == null) return null;
    if (total <= 0) return 'Épuisé';
    return ConsultationController.formatTotalTime(total);
  }

  /// « + » de la pastille : feuille « Ajouter du temps » sans quitter la
  /// discussion (question en suspens gardée pour le paiement web).
  Future<void> _openRechargeSheet() async {
    await _rememberPendingForPayment();
    if (!mounted) return;
    await showRechargeSheet(context);
    if (!mounted) return;
    await ConsultationScope.maybeReadOf(context)?.refresh();
    if (mounted) setState(() {});
  }

  bool get _distress =>
      _noCreditDistress ||
      (ConsultationScope.maybeReadOf(context)?.distress ?? false);

  /// Réponses rapides : la personne a déjà écrit, le dernier message est
  /// celui du guide, rien en cours, champ vide, jamais en détresse.
  bool get _showQuickReplies =>
      _messages.isNotEmpty &&
      !_messages.last.fromUser &&
      _messages.any((m) => m.fromUser) &&
      _pending == null &&
      !_sending &&
      !_introTyping &&
      !_noCredit &&
      !_distress &&
      _input.text.trim().isEmpty;

  /// « Tirer une carte » : l'Explorer (onglet), en quittant la discussion.
  void _drawCard() {
    final nav = MainNavScope.maybeOf(context);
    if (nav == null) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    nav.goToTab(kTabExplorer);
  }

  Future<void> _leaveChat() async {
    Journey.log('chat_exit', {'replies': _repliesThisVisit});
    // Fin de séance : « Ce qu'on retient » + « Ça t'a aidé ? », une fois par
    // fil et par jour, jamais en détresse.
    final threadId = _threadId;
    if (_repliedThisVisit &&
        !_endSheetDone &&
        !_distress &&
        threadId != null &&
        threadId.isNotEmpty) {
      _endSheetDone = true;
      if (await SessionEndSheet.shouldShow(threadId) && mounted) {
        await SessionEndSheet.show(
          context,
          advisor: _headerAdvisor,
          consultationId: threadId,
        );
      }
      if (!mounted) return;
    }
    _endSheetDone = true;
    final navigator = Navigator.of(context);
    if (widget.onboardingIntro) {
      // The first consultation is presented above the navigation shell. Move
      // that shell to Home before popping ChatScreen so the user lands in the
      // app, rather than back on the Consultation tab that opened this chat.
      final exitToHome = widget.onFirstConsultationExitToHome;
      if (exitToHome != null) {
        exitToHome();
      } else {
        MainNavScope.maybeOf(context)?.goToTab(kTabHome);
      }
    }
    // Leaving is navigation-only: do not reopen the thread, send a message,
    // clear its draft/history, or alter the server-owned consultation time.
    navigator.maybePop();
  }

  @override
  Widget build(BuildContext context) {
    // Geste retour d'Android : même sortie que la flèche (fin de séance).
    return PopScope(
      canPop: !_repliedThisVisit || _endSheetDone || _distress,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leaveChat());
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      body: Stack(
        children: [
          // Ciel étoilé discret, assombri vers le bas : les bulles restent
          // parfaitement lisibles.
          const Positioned.fill(child: NightSkyBackground()),
          const Positioned.fill(child: _ChatSkyScrim()),
          SafeArea(
            child: Column(
              children: [
                _Header(
                  advisor: _headerAdvisor,
                  portraitVariantId: widget.portraitVariantId,
                  statusLine: _statusLine(),
                  timeLabel: _headerTimeLabel(),
                  onRecharge: _distress ? null : _openRechargeSheet,
                  onBack: _leaveChat,
                  backTooltip: widget.onboardingIntro
                      ? 'Aller à l’accueil'
                      : 'Retour',
                ),
                // Transparence IA — toujours visible, jamais masquée (exigence
                // Google Play : contenu généré par IA).
                const AiTransparencyNote(
                  padding: EdgeInsets.fromLTRB(18, 4, 18, 2),
                ),
                if (_historyLoading || _historyError)
                  _HistoryNotice(
                    error: _historyError,
                    onRetry: _historyError ? _retryHistory : null,
                  ),
                Expanded(child: _messageList()),
                if (_noCredit)
                  _NoCreditPanel(
                    advisorName: _headerAdvisor.name,
                    quota: _noCreditQuota,
                    distress:
                        _noCreditDistress ||
                        (_noCreditQuota?.distress ?? false),
                    onClose: () => setState(() => _noCredit = false),
                    onPremium: () => _openCreditPath(const PremiumScreen()),
                    onExtraHour: () =>
                        _openCreditPath(const ExtraHourPurchaseScreen()),
                    onUseQuestion: () => setState(() => _noCredit = false),
                    onRewarded: () => _openCreditPath(
                      const RewardsWalletScreen(),
                      rewarded: true,
                    ),
                  )
                else ...[
                  if (_lowTimeSeconds() case final seconds?)
                    _LowTimeBanner(
                      advisorName: _headerAdvisor.name,
                      seconds: seconds,
                      onPremium: () => _openCreditPath(const PremiumScreen()),
                    ),
                  _InputBar(
                    controller: _input,
                    focusNode: _inputFocus,
                    enabled: _pending == null && !_sending,
                    canSend: _canSend,
                    sending: _sending,
                    error: _networkError,
                    onSend: _onSendPressed,
                    onChanged: () => setState(() {}),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Secondes restantes à annoncer (5 dernières minutes, compte NON
  /// Premium) ; null sinon. Lecture seule : aucun calcul de temps local.
  int? _lowTimeSeconds() {
    if (_consultation == null) return null;
    final controller = ConsultationScope.maybeReadOf(context);
    if (controller?.quota?.isPremium ?? true) return null;
    final total =
        controller?.time?.totalRemainingSeconds ??
        _consultation!.secondsRemaining;
    if (total <= 0 || total > 5 * 60) return null;
    return total;
  }

  void _recordRecommendationEvent(
    ContentRecommendation recommendation,
    String event,
  ) {
    final auth = _auth;
    if (auth == null) return;
    unawaited(() async {
      try {
        final token = await auth.currentToken();
        if (token == null || token.isEmpty) return;
        await auth.consultationApi.recordRecommendationEvent(
          bearer: token,
          recommendationId: recommendation.recommendationId,
          event: event,
        );
      } catch (_) {
        // Tracking is best effort and never blocks reading or navigation.
      }
    }());
  }

  Future<void> _openRecommendation(ContentRecommendation recommendation) async {
    _recordRecommendationEvent(recommendation, 'opened');
    if (!mounted) return;
    if (recommendation.isEbook) {
      final url = recommendation.pdfUrl;
      if (url == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ce guide est momentanément indisponible.'),
          ),
        );
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              EbookReaderScreen(title: recommendation.title, url: url),
        ),
      );
      return;
    }
    if (recommendation.isMeditation) {
      await openVideoMeditationLibrary(context);
      return;
    }
    final exercise = recommendation.asExercise();
    if (exercise == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExerciseDetailScreen(exercise: exercise),
      ),
    );
  }

  Future<void> _downloadRecommendation(
    ContentRecommendation recommendation,
  ) async {
    if (!recommendation.isEbook ||
        _recommendationBusy.contains(recommendation.recommendationId)) {
      return;
    }
    final url = recommendation.pdfUrl;
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Le téléchargement est momentanément indisponible.'),
          ),
        );
      }
      return;
    }
    setState(() => _recommendationBusy.add(recommendation.recommendationId));
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          response.bodyBytes.isEmpty) {
        throw const HttpException('download');
      }
      final safeName = recommendation.title
          .replaceAll(RegExp(r'[^a-zA-Z0-9À-ÿ]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '')
          .toLowerCase();
      if (kIsWeb) {
        // Web : pas de système de fichiers, partage/téléchargement en mémoire.
        _recordRecommendationEvent(recommendation, 'download_requested');
        if (!mounted) return;
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                response.bodyBytes,
                mimeType: 'application/pdf',
                name: '${safeName.isEmpty ? 'auryel_ebook' : safeName}.pdf',
              ),
            ],
            text: recommendation.title,
          ),
        );
        return;
      }
      final directory = await getTemporaryDirectory();
      final file = File(
        '${directory.path}/${safeName.isEmpty ? 'auryel_ebook' : safeName}.pdf',
      );
      await file.writeAsBytes(response.bodyBytes, flush: true);
      _recordRecommendationEvent(recommendation, 'download_requested');
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: recommendation.title),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible de télécharger ce PDF pour le moment.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(
          () => _recommendationBusy.remove(recommendation.recommendationId),
        );
      }
    }
  }

  Widget _messageList() {
    final items = <Widget>[
      for (final m in _messages)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!m.fromUser && m.tirage != null)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.min(
                    MediaQuery.of(context).size.width - 36,
                    360,
                  ),
                ),
                child: ChatTirageRow(
                  tirage: m.tirage!,
                  animate: _animateTirage.remove(m),
                  onRevealed: () => _revealTirageText(m),
                ),
              ),
            if (!_tirageTextHidden.contains(m))
              _Bubble(
                fromUser: m.fromUser,
                text: m.text,
                // Signalement possible UNIQUEMENT sur une réponse conseiller/IA.
                onReport: m.fromUser
                    ? null
                    : () => _reportResponse(m.messageId),
              ),
            if (!m.fromUser && m.recommendation != null)
              RecommendationCard(
                recommendation: m.recommendation!,
                busy: _recommendationBusy.contains(
                  m.recommendation!.recommendationId,
                ),
                onOpen: () => _openRecommendation(m.recommendation!),
                onDownload: () => _downloadRecommendation(m.recommendation!),
              ),
          ],
        ),
      // Amorces gardées sous l'accueil du guide tant que la personne n'a
      // rien écrit (avant : visibles seulement fil vide, donc disparues
      // dès l'arrivée des messages d'accueil, sans le temps de les toucher).
      if (_messages.isNotEmpty &&
          !_messages.any((m) => m.fromUser) &&
          _pending == null &&
          !_sending &&
          !_introTyping &&
          !_noCredit)
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: _FirstMessageStarters(
            onPick: _useStarter,
            title: 'RÉPONDS EN UN TOUCHER',
            starters: _quizStarters ?? kFirstMessageStarters,
          ),
        ),
      if (_showQuickReplies)
        _QuickReplies(
          onPick: _useStarter,
          onDrawCard: MainNavScope.maybeOf(context) == null ? null : _drawCard,
        ),
      if (_installNudgeVisible) _installNudgeBubble(),
      if (_pending != null)
        _Bubble(
          fromUser: true,
          text: displayMessageContent(_pending!),
          pending: true,
        ),
      if (_pending != null && _teaserSentence != null)
        LockedReplyBubble(
          key: const Key('chat-locked-reply'),
          guideName: _headerAdvisor.name,
          firstSentence: _teaserSentence!,
          onUnlock: () => _openCreditPath(const PremiumScreen()),
        ),
      if (_sending || _introTyping)
        _TypingIndicator(
          slowHint: _sending
              ? '${_headerAdvisor.name} réfléchit encore…'
              : null,
        ),
    ];
    if (items.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Écris ton premier message pour commencer.',
                textAlign: TextAlign.center,
                style: AuryelText.body(
                  fontSize: 13,
                  color: AuryelColors.textMuted,
                ),
              ),
              if (!_noCredit) ...[
                const SizedBox(height: 18),
                _FirstMessageStarters(onPick: _useStarter),
              ],
            ],
          ),
        ),
      );
    }
    return ListView(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
      children: items.reversed.toList(growable: false),
    );
  }
}

/// Amorces du premier message (11/10/2026) : Amour, Travail, Argent, Famille.
/// Un appui pré-remplit le champ avec une phrase naturelle, jamais d'envoi
/// automatique. Visibles tant que la personne n'a rien écrit.
const List<(String, IconData?, String)> kFirstMessageStarters = [
  (
    'Amour',
    PhosphorIconsRegular.heart,
    'J’aimerais que tu regardes ma situation amoureuse… ',
  ),
  (
    'Travail',
    PhosphorIconsRegular.briefcase,
    'J’aimerais que tu regardes ma situation au travail… ',
  ),
  (
    'Argent',
    PhosphorIconsRegular.coins,
    'J’aimerais que tu regardes ma situation financière… ',
  ),
  (
    'Famille',
    PhosphorIconsRegular.usersThree,
    'J’aimerais que tu regardes ce qui se passe dans ma famille… ',
  ),
];

class _FirstMessageStarters extends StatelessWidget {
  const _FirstMessageStarters({
    required this.onPick,
    this.title = 'OU COMMENCE PAR',
    this.starters = kFirstMessageStarters,
  });

  final ValueChanged<String> onPick;
  final String title;

  /// (libellé, icône facultative, texte pré-rempli).
  final List<(String, IconData?, String)> starters;

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('chat-first-starters'),
    children: [
      Text(
        title,
        style: AuryelText.overline(color: AuryelColors.goldLight)
            .copyWith(fontSize: 9.5, letterSpacing: 2.2),
      ),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (label, icon, phrase) in starters)
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: Key('chat-starter-$label'),
                borderRadius: BorderRadius.circular(999),
                onTap: () => onPick(phrase),
                child: Ink(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AuryelColors.glassSurface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AuryelColors.hairlineGold),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        PhosphorIcon(
                          icon,
                          size: 16,
                          color: AuryelColors.goldLight,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        label,
                        style: AuryelText.body(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AuryelColors.textCream,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ],
  );
}

// ---------------------------------------------------------------------------

class _Header extends StatelessWidget {
  const _Header({
    required this.advisor,
    required this.statusLine,
    required this.onBack,
    required this.backTooltip,
    this.portraitVariantId,
    this.timeLabel,
    this.onRecharge,
  });

  final AdvisorInfo advisor;
  final String statusLine;
  final VoidCallback onBack;
  final String backTooltip;
  final String? portraitVariantId;

  /// Temps disponible (valeur serveur, jamais un décompte local) dans une
  /// pastille dorée à droite ; `null` : pas de pastille.
  final String? timeLabel;

  /// « + » de la pastille : tarifs. `null` en détresse (aucune offre).
  final VoidCallback? onRecharge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 6, 16, 12),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AuryelColors.hairlineGold, width: 1),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('chat-back-button'),
            tooltip: backTooltip,
            onPressed: onBack,
            icon: const PhosphorIcon(
              PhosphorIconsRegular.arrowLeft,
              size: 21,
              color: AuryelColors.textSecondary,
            ),
          ),
          // Avatar doré : anneau or + liseré extérieur fin + lueur violette.
          Container(
            width: 50,
            height: 50,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AuryelColors.hairlineGold),
              boxShadow: [
                BoxShadow(
                  color: AuryelColors.haloViolet.withValues(alpha: 0.55),
                  blurRadius: 18,
                ),
              ],
            ),
            child: Container(
              padding: const EdgeInsets.all(1.6),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: AuryelColors.goldGradient,
              ),
              child: ClipOval(
                child: Image.asset(
                  portraitVariantFor(
                        advisor.guideKey,
                        portraitVariantId,
                      )?.assetPath ??
                      advisor.assetPath,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  advisor.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AuryelText.guideName(fontSize: 25),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AuryelColors.available,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        statusLine,
                        key: const Key('chat-status-line'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AuryelText.body(
                          fontSize: 11.5,
                          color: AuryelColors.goldLight,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (timeLabel != null) ...[
            const SizedBox(width: 8),
            _HeaderTimePill(label: timeLabel!, onRecharge: onRecharge),
          ],
        ],
      ),
    );
  }
}

/// Pastille du temps disponible dans l'en-tête du chat (même dessin que
/// sur l'accueil) : toujours visible pendant la consultation.
class _HeaderTimePill extends StatelessWidget {
  const _HeaderTimePill({required this.label, required this.onRecharge});

  final String label;
  final VoidCallback? onRecharge;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onRecharge != null,
    label: 'Temps disponible : $label',
    excludeSemantics: true,
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        key: const Key('chat-time-pill'),
        borderRadius: BorderRadius.circular(999),
        onTap: onRecharge,
        child: Ink(
          padding: EdgeInsets.fromLTRB(9, 5, onRecharge == null ? 10 : 5, 5),
          decoration: BoxDecoration(
            color: AuryelColors.gold.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AuryelColors.hairlineGold),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const PhosphorIcon(
                PhosphorIconsLight.hourglass,
                size: 13,
                color: AuryelColors.goldLight,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                key: const Key('chat-time-value'),
                style: AuryelText.body(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AuryelColors.goldLight,
                ),
              ),
              if (onRecharge != null) ...[
                const SizedBox(width: 5),
                Container(
                  width: 17,
                  height: 17,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: AuryelColors.goldMetalGradient,
                  ),
                  alignment: Alignment.center,
                  child: const PhosphorIcon(
                    PhosphorIconsBold.plus,
                    size: 10,
                    color: AuryelColors.backgroundDeep,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Réponses rapides sous la dernière réponse du guide (01/11/2026) : un
/// appui met la phrase en brouillon dans le champ (jamais d'envoi auto).
/// « Tirer une carte » mène à l'Explorer : le guide ne tire jamais lui-même.
const List<String> kChatQuickReplies = [
  'Que dois-je faire maintenant ?',
  'Et dans les semaines à venir ?',
  'Explique-moi un peu plus',
];

class _QuickReplies extends StatelessWidget {
  const _QuickReplies({required this.onPick, required this.onDrawCard});

  final ValueChanged<String> onPick;
  final VoidCallback? onDrawCard;

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, VoidCallback onTap, {Key? key, IconData? icon}) =>
        Material(
          color: Colors.transparent,
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(999),
            onTap: onTap,
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                color: AuryelColors.gold.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AuryelColors.hairlineGold),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    PhosphorIcon(icon, size: 14, color: AuryelColors.goldLight),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.body(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AuryelColors.textCream,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    return Padding(
      key: const Key('chat-quick-replies'),
      padding: const EdgeInsets.only(top: 2, bottom: 8),
      child: Wrap(
        spacing: 7,
        runSpacing: 7,
        children: [
          for (var i = 0; i < kChatQuickReplies.length; i++)
            chip(
              kChatQuickReplies[i],
              () => onPick(kChatQuickReplies[i]),
              key: Key('chat-quick-reply-$i'),
            ),
          if (onDrawCard != null)
            chip(
              'Tirer une carte',
              onDrawCard!,
              key: const Key('chat-quick-draw'),
              icon: PhosphorIconsRegular.cardsThree,
            ),
        ],
      ),
    );
  }
}

/// Bandeau discret sous l'en-tête : chargement de l'historique en cours, ou
/// échec rejouable. Ne remplace jamais la saisie — le chat reste utilisable.
class _HistoryNotice extends StatelessWidget {
  const _HistoryNotice({required this.error, this.onRetry});

  final bool error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
      color: AuryelColors.backgroundDeep.withValues(alpha: 0.6),
      child: Row(
        children: [
          if (!error) ...[
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.6,
                color: AuryelColors.gold,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              error
                  ? 'Historique indisponible pour le moment.'
                  : 'Chargement de ta conversation…',
              style: AuryelText.body(
                fontSize: 11.5,
                color: AuryelColors.textMuted,
              ),
            ),
          ),
          if (error && onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Réessayer',
                style: AuryelText.body(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.fromUser,
    required this.text,
    this.pending = false,
    this.onReport,
  });

  final bool fromUser;
  final String text;
  final bool pending;

  /// Non nul UNIQUEMENT sur une réponse conseiller/IA -> action « ⋯ » discrète.
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final bubble = Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.76,
      ),
      decoration: BoxDecoration(
        // Guide : verre sombre à liseré doré. Utilisateur : doré sombre.
        // Fonds quasi opaques : le ciel ne gêne jamais la lecture.
        color: fromUser
            ? Color.alphaBlend(
                AuryelColors.goldDark.withValues(alpha: pending ? 0.14 : 0.26),
                AuryelColors.backgroundMid,
              )
            : AuryelColors.backgroundMid.withValues(alpha: 0.92),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(fromUser ? 18 : 6),
          bottomRight: Radius.circular(fromUser ? 6 : 18),
        ),
        border: Border.all(
          color: fromUser
              ? AuryelColors.gold.withValues(alpha: 0.45)
              : AuryelColors.hairlineGold,
        ),
      ),
      child: Text(
        text,
        style: AuryelText.body(
          fontSize: 14.5,
          height: 1.45,
          color: pending ? AuryelColors.textMuted : AuryelColors.textCream,
        ),
      ),
    );

    if (onReport == null) {
      return Align(
        alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
        child: bubble,
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(child: bubble),
          _ReportMenuButton(onReport: onReport!),
        ],
      ),
    );
  }
}

/// Bouton « ⋯ » discret sur une réponse IA -> menu « Signaler cette réponse ».
class _ReportMenuButton extends StatelessWidget {
  const _ReportMenuButton({required this.onReport});

  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Options de la réponse',
      icon: const PhosphorIcon(
        PhosphorIconsRegular.dotsThree,
        size: 18,
        color: AuryelColors.textMuted,
      ),
      color: AuryelColors.surface,
      onSelected: (v) {
        if (v == 'report') onReport();
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          value: 'report',
          child: Text(
            'Signaler cette réponse',
            style: AuryelText.body(fontSize: 13, color: AuryelColors.textCream),
          ),
        ),
      ],
    );
  }
}

class RecommendationCard extends StatelessWidget {
  const RecommendationCard({
    super.key,
    required this.recommendation,
    required this.onOpen,
    required this.onDownload,
    required this.busy,
  });

  final ContentRecommendation recommendation;
  final VoidCallback onOpen;
  final VoidCallback onDownload;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final isEbook = recommendation.isEbook;
    final isMeditationNavigation =
        recommendation.isMeditation && recommendation.navigationOnly;
    final image = recommendation.coverUrl ?? recommendation.imageUrl;
    return Container(
      margin: const EdgeInsets.only(left: 2, right: 34, top: 2, bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AuryelColors.surface.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AuryelColors.gold.withValues(alpha: 0.38)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _RecommendationImage(url: image, ebook: isEbook),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  recommendation.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AuryelText.body(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (recommendation.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    recommendation.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AuryelText.body(
                      fontSize: 11,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    OutlinedButton(
                      onPressed: onOpen,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AuryelColors.goldLight,
                        side: const BorderSide(color: AuryelColors.gold),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        isEbook
                            ? 'Lire dans Auryel'
                            : recommendation.isMeditation
                            ? isMeditationNavigation
                                  ? 'Voir les méditations'
                                  : 'Écouter'
                            : "Faire l'exercice",
                      ),
                    ),
                    if (isEbook)
                      TextButton.icon(
                        onPressed: busy ? null : onDownload,
                        icon: busy
                            ? const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 16),
                        label: const Text('Télécharger le PDF'),
                        style: TextButton.styleFrom(
                          foregroundColor: AuryelColors.textMuted,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecommendationImage extends StatelessWidget {
  const _RecommendationImage({this.url, required this.ebook});
  final String? url;
  final bool ebook;

  @override
  Widget build(BuildContext context) {
    final child = url == null
        ? Icon(
            ebook ? Icons.menu_book_rounded : Icons.self_improvement_rounded,
            color: AuryelColors.goldLight,
            size: 28,
          )
        : Image.network(
            url!,
            fit: BoxFit.cover,
            errorBuilder: (_, error, stack) => Icon(
              ebook ? Icons.menu_book_rounded : Icons.self_improvement_rounded,
              color: AuryelColors.goldLight,
              size: 28,
            ),
          );
    return Container(
      width: ebook ? 62 : 58,
      height: 78,
      decoration: BoxDecoration(
        color: AuryelColors.backgroundDeep,
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: child,
    );
  }
}

/// « En train d'écrire » façon messagerie : trois points qui ondulent.
class _TypingIndicator extends StatefulWidget {
  const _TypingIndicator({this.slowHint});

  /// Phrase douce affichée sous les points si la réponse tarde (réseau 4G
  /// lent, génération longue) : l'utilisateur sait que rien n'est perdu.
  final String? slowHint;

  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  Timer? _slowTimer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _slowTimer = Timer(kChatSlowReplyHintDelay, () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hint = widget.slowHint;
    final dots = _dots();
    if (!_slow || hint == null) return dots;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        dots,
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Text(
            hint,
            key: const Key('chat-typing-slow-hint'),
            style: AuryelText.body(
              fontSize: 12,
              color: AuryelColors.textMuted,
            ).copyWith(fontStyle: FontStyle.italic),
          ),
        ),
      ],
    );
  }

  Widget _dots() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const Key('chat-typing-indicator'),
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AuryelColors.backgroundMid.withValues(alpha: 0.92),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(6),
            bottomRight: Radius.circular(18),
          ),
          border: Border.all(color: AuryelColors.hairlineGold),
        ),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 5),
                _dot(i),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(int index) {
    // Chaque point monte puis redescend, décalé d'un tiers de cycle.
    final phase = (_controller.value - index / 3) % 1.0;
    final lift = phase < 0.5 ? math.sin(phase * 2 * math.pi) : 0.0;
    return Transform.translate(
      offset: Offset(0, -3.5 * lift),
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: AuryelColors.goldLight.withValues(alpha: 0.55 + 0.45 * lift),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    this.focusNode,
    required this.enabled,
    required this.canSend,
    required this.sending,
    required this.error,
    required this.onSend,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool enabled;
  final bool canSend;
  final bool sending;
  final String? error;
  final VoidCallback onSend;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
      decoration: BoxDecoration(
        color: AuryelColors.backgroundDeep.withValues(alpha: 0.94),
        border: const Border(top: BorderSide(color: AuryelColors.hairlineGold)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (error != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      error!,
                      style: AuryelText.body(
                        fontSize: 12,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: sending ? null : onSend,
                    child: Text(
                      'Réessayer',
                      style: AuryelText.body(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    enabled: enabled,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    style: AuryelText.body(
                      fontSize: 14,
                      color: AuryelColors.textCream,
                    ),
                    cursorColor: AuryelColors.gold,
                    onChanged: (_) => onChanged(),
                    onSubmitted: (_) {
                      if (canSend) onSend();
                    },
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: AuryelColors.glassSurface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      hintText: 'Écris ton message…',
                      hintStyle: AuryelText.body(
                        fontSize: 14,
                        color: AuryelColors.textMuted,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(
                          color: AuryelColors.glassBorder,
                        ),
                      ),
                      disabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(
                          color: AuryelColors.glassBorder,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(
                          color: AuryelColors.hairlineGold,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(
                          color: AuryelColors.goldLight,
                          width: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Bouton d'envoi : disque or (dégradé métal) + avion Phosphor.
                // Dans la zone du champ (TextFieldTapRegion) : un appui ne
                // ferme pas d'abord le clavier (sur le web mobile, la page se
                // redimensionnait et le 1er appui était perdu).
                TextFieldTapRegion(
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: canSend ? AuryelColors.goldMetalGradient : null,
                      color: canSend ? null : AuryelColors.surfaceLight,
                      border: Border.all(
                        color: canSend
                            ? AuryelColors.goldLight
                            : AuryelColors.glassBorder,
                      ),
                    ),
                    child: IconButton(
                      key: const Key('chat-send-button'),
                      tooltip: 'Envoyer',
                      padding: EdgeInsets.zero,
                      onPressed: canSend ? onSend : null,
                      icon: PhosphorIcon(
                        PhosphorIconsFill.paperPlaneRight,
                        size: 19,
                        color: canSend
                            ? AuryelColors.backgroundDeep
                            : AuryelColors.textMuted.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Rappel discret des dernières minutes offertes, au-dessus de la saisie.
class _LowTimeBanner extends StatelessWidget {
  const _LowTimeBanner({
    required this.advisorName,
    required this.seconds,
    required this.onPremium,
  });

  final String advisorName;
  final int seconds;
  final VoidCallback onPremium;

  @override
  Widget build(BuildContext context) {
    final minutes = (seconds / 60).ceil();
    return Container(
      key: const Key('chat-low-time'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 4, 8, 4),
      decoration: BoxDecoration(
        color: AuryelColors.gold.withValues(alpha: 0.10),
        border: const Border(top: BorderSide(color: AuryelColors.hairlineGold)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Il te reste $minutes min avec $advisorName',
              style: AuryelText.body(
                fontSize: 13,
                color: AuryelColors.textCream,
              ),
            ),
          ),
          TextButton(
            onPressed: onPremium,
            child: Text(
              'Voir Premium',
              style: AuryelText.body(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoCreditPanel extends StatelessWidget {
  const _NoCreditPanel({
    required this.advisorName,
    required this.quota,
    this.distress = false,
    required this.onClose,
    required this.onPremium,
    required this.onExtraHour,
    required this.onUseQuestion,
    required this.onRewarded,
  });

  final String advisorName;
  final QuotaDto? quota;

  /// Détresse signalée par le serveur : aucune offre ni prix barré, une
  /// ligne d'aide (3114 / 112) à la place.
  final bool distress;
  final VoidCallback onClose;
  final VoidCallback onPremium;
  final VoidCallback onExtraHour;
  final VoidCallback onUseQuestion;
  final VoidCallback onRewarded;

  @override
  Widget build(BuildContext context) {
    final product = PurchaseScope.maybeOf(context)?.premiumProduct;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
      decoration: BoxDecoration(
        color: AuryelColors.surface,
        border: const Border(top: BorderSide(color: AuryelColors.hairlineGold)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Continue avec $advisorName',
              style: AuryelText.display(
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Ton temps de consultation est épuisé. $advisorName garde le fil '
              'de ton histoire : choisis comment continuer.',
              style: AuryelText.body(
                fontSize: 13,
                color: AuryelColors.textMuted,
              ),
            ),
            const SizedBox(height: 18),
            AuryelGoldButton(
              key: const Key('no-credit-premium'),
              label: 'Passer Premium',
              onTap: onPremium,
            ),
            const SizedBox(height: 8),
            if (distress)
              Text(
                // Même repère que l'écran Aide (support_screen.dart).
                'Si ça ne va pas, appelle le 3114 (prévention du suicide, '
                'gratuit, 24 h/24) ou le 112 en cas de danger immédiat.',
                key: const Key('no-credit-help-3114'),
                style: AuryelText.body(
                  fontSize: 12.5,
                  height: 1.4,
                  color: AuryelColors.textSecondary,
                ),
              )
            else if (showPremiumStrikePrice(product))
              Text.rich(
                key: const Key('no-credit-offer'),
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Offre exceptionnelle · ',
                      style: AuryelText.body(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                    TextSpan(
                      text: kPremiumStrikePriceLabel,
                      style: AuryelText.body(
                        fontSize: 12.5,
                        color: AuryelColors.textMuted,
                      ).copyWith(decoration: TextDecoration.lineThrough),
                    ),
                    TextSpan(
                      text: '  ${premiumPriceLabel(product)}',
                      style: AuryelText.body(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                  ],
                ),
              )
            else
              Text(
                premiumPriceLabel(product),
                key: const Key('no-credit-price'),
                style: AuryelText.body(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AuryelColors.goldLight,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              adsEnabled
                  ? '4 h par mois avec $advisorName • Sans publicité'
                  : '4 h par mois avec $advisorName',
              style: AuryelText.body(
                fontSize: 12,
                color: AuryelColors.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: onExtraHour,
                child: const Text('Ajouter 1 heure'),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '+1 h de consultation',
              style: AuryelText.body(
                fontSize: 12,
                color: AuryelColors.textMuted,
              ),
            ),
            // Détresse ou publicités coupées : pas de publicité proposée (une
            // question déjà acquise — roue, gift_question — reste utilisable).
            if ((!distress && adsEnabled) ||
                (quota?.questionsAvailable ?? 0) > 0) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: (quota?.questionsAvailable ?? 0) > 0
                      ? onUseQuestion
                      : onRewarded,
                  child: Text(
                    (quota?.questionsAvailable ?? 0) > 0
                        ? 'Utiliser ma question'
                        : 'Regarder une publicité',
                  ),
                ),
              ),
              if ((quota?.questionsAvailable ?? 0) == 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Une courte publicité pour poser 1 question à $advisorName.',
                    style: AuryelText.body(
                      fontSize: 12,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${quota!.questionsAvailable} question${quota!.questionsAvailable > 1 ? 's' : ''} disponible${quota!.questionsAvailable > 1 ? 's' : ''}.',
                    style: AuryelText.body(
                      fontSize: 12,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onClose,
                child: Text(
                  'Retour',
                  style: AuryelText.body(color: AuryelColors.textMuted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Voile du chat : le ciel reste visible en haut, puis s'assombrit derrière
/// les bulles et la saisie (lisibilité d'abord).
class _ChatSkyScrim extends StatelessWidget {
  const _ChatSkyScrim();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.35, 1],
          colors: [
            AuryelColors.backgroundDeep.withValues(alpha: 0.10),
            AuryelColors.backgroundDeep.withValues(alpha: 0.45),
            AuryelColors.backgroundDeep.withValues(alpha: 0.75),
          ],
        ),
      ),
    ),
  );
}

/// Web sur ordinateur (Mac, Windows, Linux) : pas les navigateurs de
/// téléphone ni les applis mobiles.
bool isDesktopWeb({bool? web, TargetPlatform? platform}) {
  if (!(web ?? kIsWeb)) return false;
  return switch (platform ?? defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => false,
  };
}

/// Entrée (sans Maj, sans composition IME) = envoyer.
bool isSendShortcut(KeyEvent event, {required bool shift}) {
  if (event is! KeyDownEvent) return false;
  final key = event.logicalKey;
  if (key != LogicalKeyboardKey.enter &&
      key != LogicalKeyboardKey.numpadEnter) {
    return false;
  }
  return !shift;
}
