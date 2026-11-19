// Champs privés injectés par des paramètres nommés publics -> pas d'initializing
// formal possible sans exposer `_api` / `_auth` comme noms de paramètres.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../analytics/meta_events.dart';
import '../api/api_client.dart';
import '../api/consultation_api.dart';
import '../data/consultation.dart';
import '../data/consultation_recap.dart';
import '../data/consultation_state_cache.dart';
import 'auth_controller.dart';

/// État global d'une consultation, partagé dans toute l'app (F4 / TIMER-D.1).
///
/// Règles :
///  - Le serveur est SEULE source de vérité. On ne décrémente JAMAIS le temps
///    localement.
///  - SOURCE DE VÉRITÉ DU TEMPS : le bloc `time` (`ConsultationTimeState`) —
///    `time.totalRemainingSeconds` + les 3 buckets. On ne dérive PLUS le temps
///    de `expiresAt - now` ; `expiresAt` n'est qu'une valeur de compat backend.
///  - SOURCE DE VÉRITÉ FENÊTRE ACTIVE : `time.windowActive` /
///    `time.windowExpiresAt` (fenêtre de facturation de 5 min). Elle NE
///    détermine PAS si la consultation est « finie » : hors fenêtre,
///    l'historique reste visible et l'utilisateur peut reprendre.
///  - Fallback backend ANCIEN (bloc `time` absent, avant déploiement
///    coordonné) : on retombe sur `consultation.secondsRemaining` (que le
///    nouveau backend remplit déjà avec le total). Isolé dans [_walletSeconds].
///  - Un [Timer.periodic] d'1 s sert UNIQUEMENT à `notifyListeners()` pendant
///    une fenêtre active — il ne modifie aucune donnée.
class ConsultationController extends ChangeNotifier {
  ConsultationController({
    required ConsultationApi api,
    required AuthController auth,
    MetaEvents metaEvents = const NoopMetaEvents(),
    ConsultationStateCache? stateCache,
    String? Function()? userIdProvider,
  }) : _api = api,
       _auth = auth,
       _meta = metaEvents,
       _stateCache = stateCache ?? ConsultationStateCache(),
       _userIdProvider = userIdProvider;

  final ConsultationApi _api;
  final AuthController _auth;
  final MetaEvents _meta;
  final ConsultationStateCache _stateCache;
  final String? Function()? _userIdProvider;

  ConsultationDto? _active;
  QuotaDto? _quota;
  ConsultationTimeState? _time;
  bool _refreshing = false;
  Object? _refreshError;
  Timer? _ticker;
  bool _disposed = false;

  // J6 — LISTE des fils de discussion (un par conseiller). Séparée du snapshot
  // `_active` (compat `/state`). C'est cette liste que consommera la nouvelle
  // UI « Consultations en cours » (J6-F2). Jamais persistée : l'utilisateur
  // revient toujours sur la liste et choisit lui-même son fil.
  List<ConsultationSummaryDto> _consultations = const [];
  bool _consultationsLoading = false;
  Object? _consultationsError;

  ConsultationDto? get active => _active;
  QuotaDto? get quota => _quota;

  /// Dernier quota connu marqué « détresse » par le serveur : aucune
  /// promotion ne doit alors être affichée (offre, prix barré, badge).
  bool get distress => _quota?.distress ?? false;

  /// J6 — tous les fils connus, ordre backend (« le plus récemment actif
  /// d'abord »). Copie non modifiable.
  List<ConsultationSummaryDto> get consultations =>
      List.unmodifiable(_consultations);
  bool get hasConsultations => _consultations.isNotEmpty;
  bool get consultationsLoading => _consultationsLoading;

  /// Dernier échec de [refreshConsultations] (réseau / 5xx / 401). N'entraîne
  /// JAMAIS de déconnexion et NE vide PAS la liste connue.
  Object? get consultationsError => _consultationsError;

  /// SOURCE DE VÉRITÉ DU TEMPS. `null` tant que le backend distant est ancien
  /// (aucun bloc `time` reçu) — les getters ci-dessous appliquent alors le
  /// fallback [_walletSeconds].
  ConsultationTimeState? get time => _time;

  bool get refreshing => _refreshing;
  Object? get refreshError => _refreshError;

  String? get _cacheUserId => _userIdProvider?.call() ?? _auth.account?.userId;

  /// Restaure uniquement le dernier état quota/Premium vérifié pour le même
  /// compte. Cela rend le démarrage hors ligne lisible sans transformer le
  /// cache en autorité : toute réponse serveur ultérieure le remplace.
  Future<void> restoreLastKnownState() async {
    if (_disposed || _quota != null) return;
    final userId = _cacheUserId;
    if (userId == null || userId.isEmpty) return;
    final cached = await _stateCache.load(userId: userId);
    if (_disposed || cached == null || _quota != null) return;
    _quota = cached.quota;
    _time = cached.time;
    _syncTimer();
    notifyListeners();
  }

  Future<void> _saveLastKnownState() async {
    final userId = _cacheUserId;
    final quota = _quota;
    if (userId == null || userId.isEmpty || quota == null) return;
    try {
      await _stateCache.save(userId: userId, quota: quota, time: _time);
    } catch (_) {
      // Une panne du stockage local ne doit jamais interrompre la session.
    }
  }

  void _clearLastKnownState() {
    final userId = _cacheUserId;
    if (userId == null || userId.isEmpty) return;
    unawaited(_stateCache.clear(userId: userId));
  }

  /// Secondes de temps disponible. Priorité au bloc `time` du serveur ;
  /// fallback backend ancien = `consultation.secondsRemaining` (le nouveau
  /// backend y met déjà le total). Jamais négatif.
  int get _walletSeconds {
    final t = _time?.totalRemainingSeconds;
    if (t != null) return t < 0 ? 0 : t;
    final s = _active?.secondsRemaining ?? 0;
    return s < 0 ? 0 : s;
  }

  /// `true` quand le portefeuille de temps est vide alors qu'une consultation
  /// existe. N'a plus rien à voir avec `expiresAt` : c'est « plus de temps »,
  /// pas « 2 h écoulées ».
  bool get isExpired => _active != null && !_aDuCredit;

  /// Réponses du guide restantes (étape 5, 11/11/2026).
  int get repliesRemaining => _time?.repliesTotal ?? 0;

  /// Du temps OU des réponses.
  bool get _aDuCredit => _walletSeconds > 0 || repliesRemaining > 0;

  /// Il existe une consultation logique à reprendre (indépendant de la fenêtre
  /// de 5 min et de `expiresAt`). Sert au chargement de l'historique.
  bool get hasResumableConsultation => _active != null;

  /// Session exploitable maintenant : consultation présente ET du temps
  /// disponible. Pilote la bannière « Reprendre ma consultation » et l'entrée
  /// directe dans le chat.
  bool get hasActiveSession => _active != null && _aDuCredit;

  /// Fenêtre de facturation de 5 min en cours (statut « consultation en
  /// cours »). Hors fenêtre, la consultation N'est PAS finie.
  bool get windowActive => _time?.windowActive ?? false;
  DateTime? get windowExpiresAt => _time?.windowExpiresAt;

  /// Temps total restant, jamais négatif.
  Duration get remaining => Duration(seconds: _walletSeconds);

  /// Libellé UNIQUE du « temps disponible » — MÊME vérité que l'Accueil
  /// (`HomeScreen._timeValueFor(_deriveState(...))`). Le serveur reste
  /// autoritaire : on ne fait que PRÉSENTER, aucun nouveau calcul métier.
  ///   session active                          -> portefeuille formaté
  ///   portefeuille réel disponible (`t.hasTime`) -> portefeuille formaté
  ///     (PRIORITAIRE sur `first_free_available`, qui peut rester vrai par
  ///      construction même une fois le bucket bienvenue réellement crédité —
  ///      GROS CHANTIER ÉCONOMIQUE Prompt 1/5 : jamais de durée figée en dur
  ///      ici, ex-« 1 h offerte » alors que la bienvenue est désormais 20 min
  ///      (1200 s, Migration v48 backend) et pourrait encore changer)
  ///   bienvenue pas encore ouverte (`first_free_available`, buckets à 0)
  ///     -> libellé neutre sans durée (le backend ne crédite le bucket
  ///        qu'à l'ouverture de la 1re consultation : on ne connaît pas
  ///        encore le montant réel côté portefeuille)
  ///   portefeuille vide                       -> « 0 min »
  ///   sinon (fallback backend ancien, bloc `time` absent) -> idem
  String get availableTimeLabel {
    // 19/11/2026 (Nathanyel) : plus jamais d'heures à l'écran. L'ancien
    // temps encore en compte est montré en réponses (même règle que le
    // serveur : 1 réponse ~ 4 min, affichage seulement).
    final n = repliesDisplayed;
    if (n > 0) return formatReplies(n);
    final q = _quota;
    if (q?.firstFreeAvailable == true) return '3 réponses offertes';
    if (_time != null) return kAucuneReponse;
    // Fallback backend ancien (bloc `time` absent).
    if (q == null) return '3 réponses offertes';
    return kAucuneReponse;
  }

  /// Réponses à afficher : réponses du compte + ancien temps converti.
  /// Arrondi poste par poste (comme le détail du Profil), pour que le total
  /// soit toujours la somme des lignes affichées.
  int get repliesDisplayed {
    final t = _time;
    if (t == null) return repliesRemaining + reponsesPour(_walletSeconds);
    return repliesRemaining +
        reponsesPour(t.firstFreeRemainingSeconds) +
        reponsesPour(t.premiumRemainingSeconds) +
        reponsesPour(t.earnedRemainingSeconds) +
        reponsesPour(t.purchasedRemainingSeconds);
  }

  /// Règle d'affichage du serveur (`_SECONDES_AFFICHAGE_PAR_REPONSE`).
  static const int kSecondesParReponse = 240;

  /// Ancien temps (secondes) -> réponses, arrondi au-dessus.
  static int reponsesPour(int seconds) => seconds <= 0
      ? 0
      : (seconds + kSecondesParReponse - 1) ~/ kSecondesParReponse;

  /// Ancien temps montré en réponses : « 15 réponses ».
  static String formatEnReponses(int seconds) =>
      formatReplies(reponsesPour(seconds));

  /// Libellé quand il ne reste ni réponse ni temps (11/11/2026).
  static const String kAucuneReponse = 'Aucune réponse';

  /// « 1 réponse », « 3 réponses ».
  static String formatReplies(int n) => n <= 1 ? '$n réponse' : '$n réponses';

  /// Portefeuille d'heures : « 8 h », « 7 h 42 min », « 42 min », « < 1 min »,
  /// « 0 min ». Pas de countdown seconde par seconde sur ce total.
  static String formatTotalTime(int seconds) {
    final s = seconds < 0 ? 0 : seconds;
    if (s == 0) return '0 min';
    if (s < 60) return '< 1 min';
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    if (h == 0) return '$m min';
    if (m == 0) return '$h h';
    return '$h h ${m.toString().padLeft(2, '0')} min';
  }

  /// COMPAT — ancienne signature `Duration`. Redirige vers [formatTotalTime].
  static String formatRemaining(Duration d) =>
      formatTotalTime(d.isNegative ? 0 : d.inSeconds);

  /// Resynchronisation depuis `GET /api/consultation/state`.
  ///  - pas de jeton -> aucun appel.
  ///  - 200 -> `active` + `quota` remplacés par les valeurs serveur
  ///    (`consultation: null` => plus de session active).
  ///  - 401 -> `active` vidé + [AuthController.invalidateSession].
  ///  - réseau / 5xx -> on CONSERVE `active` + `quota` connus, on note
  ///    `refreshError`, on ne purge rien.
  Future<void> refresh() async {
    if (_refreshing || _disposed) return;

    final token = await _auth.currentToken();
    if (token == null || token.isEmpty || _disposed) return;

    _refreshing = true;
    _refreshError = null;
    notifyListeners();

    try {
      final res = await _api.getState(bearer: token);
      _active = res.consultation;
      _quota = res.quota;
      _time = res.time; // null si backend ancien -> fallback [_walletSeconds]
      _refreshError = null;
      _syncTimer();
      unawaited(_saveLastKnownState());
    } on ApiUnauthorizedException {
      _active = null;
      _time = null;
      _syncTimer();
      await _auth.invalidateSession();
    } on ApiNetworkException catch (e) {
      _refreshError = e;
    } on ApiException catch (e) {
      _refreshError = e;
    } catch (e) {
      _refreshError = e;
    } finally {
      _refreshing = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// J6 — recharge la LISTE des fils (`GET /api/consultation/list`). Distinct de
  /// [refresh] (qui ne synchronise que le portefeuille via `/state`).
  ///
  ///  - pas de jeton -> aucun appel.
  ///  - 200 -> `consultations` remplacée par la liste serveur.
  ///  - réseau / 5xx / 401 -> on CONSERVE la liste connue, on note
  ///    [consultationsError] et on ne purge/ne déconnecte JAMAIS (un `/list`
  ///    indisponible ne doit pas sortir l'utilisateur de l'app).
  Future<void> refreshConsultations() async {
    if (_consultationsLoading || _disposed) return;

    final token = await _auth.currentToken();
    if (token == null || token.isEmpty || _disposed) return;

    _consultationsLoading = true;
    _consultationsError = null;
    notifyListeners();

    try {
      final list = await _api.listConsultations(bearer: token);
      if (_disposed) return;
      _consultations = list;
      _consultationsError = null;
    } on ApiUnauthorizedException catch (e) {
      // Volontaire : un échec de /list ne déconnecte pas (cf. J6-F1 §E).
      _consultationsError = e;
    } on ApiNetworkException catch (e) {
      _consultationsError = e;
    } on ApiException catch (e) {
      _consultationsError = e;
    } catch (e) {
      _consultationsError = e;
    } finally {
      _consultationsLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Accueil (22/10/2026) : dernier message conversationnel (guide ou
  /// utilisatrice) du fil [consultationId], pour l'aperçu de la carte du
  /// guide. Lecture seule (`GET /messages`), aucun crédit, aucun LLM.
  /// `ok == false` sans session ou en cas d'erreur (l'accueil garde alors
  /// son dernier état connu) ; `ok == true` et `last == null` : fil vide.
  Future<({bool ok, ConsultationMessageDto? last})> lastMessageOf(
    String consultationId,
  ) async {
    const failed = (ok: false, last: null);
    if (_disposed || consultationId.isEmpty) return failed;
    try {
      final token = await _auth.currentToken();
      if (token == null || token.isEmpty || _disposed) return failed;
      final res = await _api.getMessages(
        bearer: token,
        consultationId: consultationId,
      );
      for (final m in res.messages.reversed) {
        if (m.content.trim().isEmpty) continue;
        if (m.role == 'user' || m.role == 'assistant') {
          return (ok: true, last: m);
        }
      }
      return (ok: true, last: null);
    } catch (_) {
      return failed;
    }
  }

  /// « Ce qu'on retient » du fil (séance du jour) ; `null` si rien à
  /// montrer ou en cas d'erreur (jamais bloquant).
  Future<ConsultationRecap?> recapOf(String consultationId) async {
    if (_disposed || consultationId.isEmpty) return null;
    try {
      final token = await _auth.currentToken();
      if (token == null || token.isEmpty || _disposed) return null;
      return await _api.getRecap(bearer: token, consultationId: consultationId);
    } catch (_) {
      return null;
    }
  }

  /// Journal des séances ; `null` en cas d'erreur (réseau, ancien serveur).
  Future<List<ConsultationRecap>?> journal() async {
    if (_disposed) return null;
    try {
      final token = await _auth.currentToken();
      if (token == null || token.isEmpty || _disposed) return null;
      return await _api.getJournal(bearer: token);
    } catch (_) {
      return null;
    }
  }

  /// Note « c'est arrivé ? » ; `false` si l'envoi a échoué.
  Future<bool> setRecapOutcome(String recapId, String? outcome) async {
    try {
      final token = await _auth.currentToken();
      if (token == null || token.isEmpty) return false;
      await _api.setRecapOutcome(
        bearer: token,
        recapId: recapId,
        outcome: outcome,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// « Ça t'a aidé ? » ; silencieux en cas d'échec.
  Future<void> sendFeedback(
    String consultationId, {
    required bool helpful,
  }) async {
    try {
      final token = await _auth.currentToken();
      if (token == null || token.isEmpty) return;
      await _api.sendFeedback(
        bearer: token,
        consultationId: consultationId,
        helpful: helpful,
      );
    } catch (_) {
      // Retour facultatif : jamais d'erreur affichée.
    }
  }

  /// J6 — synchronise le portefeuille (`/state`) PUIS la liste (`/list`). Un
  /// échec de l'un n'annule pas l'autre. Pratique pour un « pull-to-refresh »
  /// unique côté UI ; `refresh()` seul reste inchangé pour les appelants
  /// existants.
  Future<void> refreshAll() async {
    await refresh();
    await refreshConsultations();
  }

  /// J6 — ouvre / reprend la discussion avec [advisorId] via
  /// `POST /api/consultation/open`, puis rafraîchit [consultations]. Retourne le
  /// [ConsultationDto] du fil — EXISTANT (backend renvoie le fil du conseiller)
  /// OU neuf (`openedNow`).
  ///
  /// Ne modifie PAS `AuryelState.selectedAdvisor`, ne PATCH aucun profil, ne
  /// consomme aucun temps, ne crée aucun timer local. Lève une
  /// [ApiUnauthorizedException] s'il n'y a pas de jeton ; propage les autres
  /// erreurs API à l'appelant (l'UI décidera de l'affichage).
  Future<ConsultationDto> openAdvisor(String advisorId) async {
    final token = await _auth.currentToken();
    if (token == null || token.isEmpty) {
      throw ApiUnauthorizedException();
    }
    final dto = await _api.openConsultation(
      bearer: token,
      advisorId: advisorId,
    );
    await refreshConsultations();
    return dto;
  }

  /// Injection immédiate de l'état après un `POST /api/consultation/message`
  /// réussi (le ChatScreen a déjà la réponse en main : pas de re-GET).
  void updateFromMessageResponse(ConsultationMessageResponse res) {
    final hadSession = _active != null;
    if (res.consultation != null) {
      _active = res.consultation;
    }
    // Meta : « consultation démarrée » — le serveur vient de créer la session
    // (transition « aucune session » -> session active au 1er message accepté).
    // No-op sans consentement. Aucune donnée : ni message, ni conseiller, ni id.
    if (!hadSession && _active != null) {
      unawaited(_meta.logConsultationStarted());
    }
    _quota = res.quota;
    if (res.time != null) _time = res.time;
    _refreshError = null;
    _syncTimer();
    unawaited(_saveLastKnownState());
    notifyListeners();
  }

  /// Resynchro après un 402 (`time_exhausted` — cas principal — ou l'ancien
  /// `no_credit`). Met à jour `time` + `quota` du corps du 402 SANS jamais
  /// fabriquer de session active.
  void applyExhausted({ConsultationTimeState? time, QuotaDto? quota}) {
    if (time != null) _time = time;
    if (quota != null) _quota = quota;
    _syncTimer();
    unawaited(_saveLastKnownState());
    notifyListeners();
  }

  /// COMPAT — ancien point d'entrée `no_credit` (quota seul).
  void applyNoCredit(QuotaDto? quota) => applyExhausted(quota: quota);

  /// AUDIT ABONNEMENT — à appeler explicitement sur DÉCONNEXION, AVANT toute
  /// navigation vers l'écran de connexion. Vide tout état connu (session,
  /// quota/Premium, temps, liste des fils) pour qu'un statut Premium de
  /// l'ancien compte ne puisse jamais s'afficher — même un instant — pour le
  /// compte suivant qui se connectera sur cet appareil. Le prochain
  /// [refresh] / [refreshAll] (déclenché par le flux de connexion) repart
  /// donc de zéro, jamais d'un résidu de l'ancienne session. N'appelle aucun
  /// réseau, ne touche pas le jeton (déjà purgé par `AuthController.logout`).
  void reset() {
    if (_disposed) return;
    _active = null;
    _quota = null;
    _time = null;
    _refreshError = null;
    _consultations = const [];
    _consultationsError = null;
    _syncTimer();
    _clearLastKnownState();
    notifyListeners();
  }

  void _syncTimer() {
    _ticker?.cancel();
    _ticker = null;
    if (_disposed) return;
    // Le tick ne sert QU'au rafraîchissement du statut « fenêtre active » :
    // inutile hors fenêtre (le total d'heures ne descend pas côté client).
    if (windowActive) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_disposed || !windowActive) {
          _ticker?.cancel();
          _ticker = null;
          return;
        }
        notifyListeners();
      });
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ticker?.cancel();
    _ticker = null;
    super.dispose();
  }
}

/// Fournit [ConsultationController] à l'arbre (rebuild sur `notifyListeners`).
class ConsultationScope extends InheritedNotifier<ConsultationController> {
  const ConsultationScope({
    super.key,
    required ConsultationController controller,
    required super.child,
  }) : super(notifier: controller);

  static ConsultationController of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<ConsultationScope>();
    assert(scope != null, 'ConsultationScope introuvable dans l’arbre.');
    return scope!.notifier!;
  }

  static ConsultationController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ConsultationScope>()?.notifier;

  /// Récupère le contrôleur SANS créer de dépendance de rebuild (l'appelant
  /// gère lui-même son abonnement, ex. via un [ListenableBuilder]). Évite de
  /// reconstruire tout l'écran hôte à chaque tick d'1 s.
  static ConsultationController readOf(BuildContext context) {
    final controller = maybeReadOf(context);
    assert(controller != null, 'ConsultationScope introuvable dans l’arbre.');
    return controller!;
  }

  /// Variante nullable de [readOf] : renvoie `null` si aucun scope n'est
  /// présent (utile pour les écrans montés isolément dans les tests).
  static ConsultationController? maybeReadOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ConsultationScope>()?.notifier;
}
