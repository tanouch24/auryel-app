import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import '../api/account_api.dart';
import '../api/ai_report_api.dart';
import '../api/api_client.dart';
import '../api/auth_api.dart';
import '../api/consultation_api.dart';
import '../api/memory_api.dart';
import '../api/mini_game_api.dart';
import '../api/support_api.dart';
import '../api/profile_api.dart';
import '../api/readings_api.dart';
import '../api/rewards_api.dart';
import '../api/tirage_api.dart';
import '../api/crystal_ball_api.dart';
import '../api/structured_explorer_api.dart';
import '../api/wellbeing_api.dart';
import '../api/avis_compte_api.dart';
import '../data/account.dart';
import '../data/app_profile.dart';
import '../data/auth_repository.dart';
import '../data/installation_id_store.dart';
import '../data/local_user_data.dart';
import '../services/apple_identity.dart';
import '../services/google_identity.dart';
import '../web/wa_code.dart';

/// Résultat de « Continuer avec Google ».
enum GoogleSignInOutcome {
  /// L'utilisateur a fermé le sélecteur Google : rien n'a changé.
  cancelled,

  /// Compte Auryel créé à l'instant (aucun profil serveur encore).
  newAccount,

  /// Compte existant relié par e-mail (son profil serveur fait autorité).
  existingAccount,
}

enum AuthStatus {
  /// Restauration pas encore tentée.
  unknown,

  /// Pas de session (jamais connecté, ou déconnecté).
  signedOut,

  /// Session valide (jeton accepté par le backend).
  signedIn,

  /// Le jeton stocké a été rejeté (401) et purgé — il faut se reconnecter.
  sessionExpired,

  /// Session probablement valide mais backend injoignable au démarrage
  /// (jeton conservé, mode dégradé).
  networkError,
}

/// Issue d'une tentative de suppression de compte (B10).
enum AccountDeletionOutcome {
  /// Serveur a confirmé : compte supprimé, données locales purgées, `signedOut`.
  ok,

  /// Endpoint non câblé (aucun [AccountApi]) — rien tenté, rien touché.
  unavailable,

  /// 401 pendant le DELETE : jeton mort, session purgée + `sessionExpired`.
  unauthorized,

  /// Réseau / 5xx : RIEN touché, session conservée, réessai possible.
  retryable,
}

/// Issue d'une récupération du profil serveur réel (`GET /api/app/profile`)
/// pour un compte déjà authentifié — restauration multi-appareil / changement
/// de compte / profil local perdu.
enum ProfileRestoreOutcome {
  /// Profil serveur récupéré. Peut être PARTIEL (prénom / date / guide vides) —
  /// l'appelant ne remplace jamais une valeur locale par un vide serveur.
  ok,

  /// 401 pendant le GET : jeton mort — session purgée + `sessionExpired`
  /// (politique 401 UNIQUE, identique au reste de l'auth). L'appelant renvoie
  /// au login.
  unauthorized,

  /// Réseau KO / 5xx / 404 / jeton absent : session CONSERVÉE, l'appelant
  /// garde le profil local existant du même compte (ou un profil vide honnête).
  retryable,
}

/// Retour de [AuthController.fetchServerProfile] : l'issue + le profil (non
/// `null` uniquement sur [ProfileRestoreOutcome.ok]).
typedef ProfileRestoreResult = ({
  ProfileRestoreOutcome outcome,
  AppProfile? profile,
});

/// Résultat de la synchro du profil onboarding vers le backend (B4.3).
enum ProfileSyncOutcome {
  /// PATCH accepté — on peut clôturer l'onboarding et entrer dans l'app.
  ok,

  /// 401 pendant le PATCH : session invalidée (jeton purgé) — retour au login.
  unauthorized,

  /// Réseau KO / 5xx : jeton CONSERVÉ, l'utilisateur peut réessayer sans
  /// redemander de code.
  retryable,
}

/// État d'authentification partagé. Séparé de `AuryelState` (onboarding métier)
/// pour ne pas mélanger les responsabilités.
class AuthController extends ChangeNotifier {
  // Champs privés -> pas d'« initializing formal » possible.
  // ignore_for_file: prefer_initializing_formals
  AuthController({
    required AuthRepository repository,
    required ProfileApi profileApi,
    required ConsultationApi consultationApi,
    required TirageApi tirageApi,
    CrystalBallApi? crystalBallApi,
    StructuredExplorerApi? structuredExplorerApi,
    AiReportApi? aiReportApi,
    AccountApi? accountApi,
    RewardsApi? rewardsApi,
    WellbeingApi? wellbeingApi,
    MemoryApi? memoryApi,
    MiniGameApi? miniGameApi,
    SupportApi? supportApi,
    ReadingsApi? readingsApi,
    AvisCompteApi? avisCompteApi,
    LocalUserData? localUserData,
    InstallationIdStore? installationIdStore,
    Future<void> Function()? pushUnregister,
    GoogleIdentity? googleIdentity,
    AppleIdentity? appleIdentity,
  }) : _repo = repository,
       _googleIdentity = googleIdentity,
       _appleIdentity =
           appleIdentity ??
           (appleSignInSupported ? PluginAppleIdentity() : null),
       _pushUnregister = pushUnregister,
       _profileApi = profileApi,
       _consultationApi = consultationApi,
       _tirageApi = tirageApi,
       _crystalBallApi = crystalBallApi,
       _structuredExplorerApi = structuredExplorerApi,
       _aiReportApi = aiReportApi,
       _accountApi = accountApi,
       _rewardsApi = rewardsApi,
       _wellbeingApi = wellbeingApi,
       _memoryApi = memoryApi,
       _miniGameApi = miniGameApi,
       _supportApi = supportApi,
       _readingsApi = readingsApi,
       _avisCompteApi = avisCompteApi,
       _localUserData = localUserData ?? LocalUserData(),
       _installationIdStore = installationIdStore;

  final AuthRepository _repo;

  /// `null` (tests hérités, plateformes sans Google) -> bouton Google masqué,
  /// aucun appel à `/api/app/auth/google/config`.
  final GoogleIdentity? _googleIdentity;
  GoogleAuthConfig? _googleConfig;

  /// « Se connecter avec Apple » : iPhone seulement (`null` ailleurs).
  final AppleIdentity? _appleIdentity;

  /// `true` si le bouton Apple doit être proposé (iPhone).
  bool get appleSignInAvailable => _appleIdentity != null;

  bool? _appleConfig;

  /// APPLE — le serveur propose-t-il la connexion Apple ? (`GET
  /// /api/app/auth/apple/config`, 02/12/2026). `available: false` ou route
  /// absente (404) -> bouton masqué. Réseau ou autre erreur : le bouton
  /// reste affiché, comme avant (le serveur tranchera à la connexion).
  Future<bool> appleConfigAvailable() async {
    if (_appleIdentity == null) return false;
    final cached = _appleConfig;
    if (cached != null) return cached;
    try {
      final ok = await _repo.appleAvailable();
      _appleConfig = ok;
      return ok;
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        _appleConfig = false;
        return false;
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  /// Renseigné après une connexion Google / Apple faite depuis le compte
  /// invisible : `true` si l'historique sans compte n'a PAS été rattaché
  /// (il reste sur le compte sans compte de ce téléphone). Lu puis remis à
  /// `false` par l'écran qui l'annonce.
  bool guestLeftBehind = false;
  final ProfileApi _profileApi;
  final ConsultationApi _consultationApi;
  final TirageApi _tirageApi;
  final CrystalBallApi? _crystalBallApi;
  final StructuredExplorerApi? _structuredExplorerApi;
  final AiReportApi? _aiReportApi;
  final AccountApi? _accountApi;
  final RewardsApi? _rewardsApi;
  final WellbeingApi? _wellbeingApi;
  final MemoryApi? _memoryApi;
  final MiniGameApi? _miniGameApi;
  final SupportApi? _supportApi;
  final ReadingsApi? _readingsApi;

  /// Avis de recherche depuis l'onglet Tirages (18/11/2026).
  final AvisCompteApi? _avisCompteApi;
  final LocalUserData _localUserData;
  final InstallationIdStore? _installationIdStore;

  /// Désenregistrement du jeton push de CET appareil, exécuté AVANT de perdre
  /// le Bearer (logout / suppression de compte). Best effort : ne bloque
  /// jamais, n'échoue jamais l'opération. `null` dans les tests hérités.
  ///
  /// Peut être fourni au constructeur ou rattaché après coup (le
  /// `NotificationCoordinator` est construit après l'`AuthController`).
  Future<void> Function()? _pushUnregister;

  // ignore: use_setters_to_change_properties
  void attachPushUnregister(Future<void> Function() hook) {
    _pushUnregister = hook;
  }

  Future<void> _runPushUnregister() async {
    final hook = _pushUnregister;
    if (hook == null) return;
    try {
      await hook();
    } catch (_) {
      /* le push ne bloque jamais un logout / une suppression */
    }
  }

  /// Exposé pour les écrans qui appellent le backend consultation (F3+).
  ConsultationApi get consultationApi => _consultationApi;

  /// Exposé pour l'écran Tirage (T3) et la Bibliothèque — save + historique.
  TirageApi get tirageApi => _tirageApi;

  /// Boule de cristal Explorer. Null dans les fixtures qui ne câblent pas
  /// encore cette expérience.
  CrystalBallApi? get crystalBallApi => _crystalBallApi;
  StructuredExplorerApi? get structuredExplorerApi => _structuredExplorerApi;

  /// Signalement d'une réponse IA (ChatScreen). `null` tant qu'aucune instance
  /// n'est câblée (tests hérités) — l'appelant affiche alors l'état d'erreur,
  /// jamais un faux succès.
  AiReportApi? get aiReportApi => _aiReportApi;

  /// Récompenses côté app (progression partage 30 jours). `null` si non câblé.
  RewardsApi? get rewardsApi => _rewardsApi;

  /// Parcours bien-être (missions quotidiennes + récompense par cycle de 30
  /// journées). `null` si non câblé (tests hérités).
  WellbeingApi? get wellbeingApi => _wellbeingApi;

  /// Jeu Auryel (Memory) + récompenses de temps de consultation. `null` si non
  /// câblé (tests hérités) — le jeu reste jouable, sans récompense.
  MemoryApi? get memoryApi => _memoryApi;

  /// Suite intuitive / Carte cachée (Prompt 3/5) — session serveur générique,
  /// même règle de récompense partagée que Memory. `null` si non câblé (tests
  /// hérités) — le jeu reste jouable, sans récompense.
  MiniGameApi? get miniGameApi => _miniGameApi;

  /// « Signaler un problème » (POST /api/app/support). `null` si non câblé.
  SupportApi? get supportApi => _supportApi;

  /// Lectures approfondies (11/10/2026).
  ReadingsApi? get readingsApi => _readingsApi;
  AvisCompteApi? get avisCompteApi => _avisCompteApi;

  /// `true` si la suppression réelle de compte est disponible (endpoint câblé).
  bool get accountDeletionAvailable => _accountApi != null;

  /// Anti-abus temps offert — identifiant d'INSTALLATION (pas de
  /// compte), conservé au logout / changement de compte / suppression.
  ///
  /// Envoyé à l'inscription et à la connexion : le serveur le hache et refuse
  /// une 2e inscription sur la même installation. Il décide seul du temps
  /// offert — cf. `docs/installation_id_anti_abuse.md`.
  Future<String?> installationId() async => _installationIdStore?.getOrCreate();

  /// Jeton Bearer courant (ou null). Passthrough vers le stockage sécurisé.
  Future<String?> currentToken() => _repo.currentToken();

  /// Invalidation de session sur 401 rencontré hors login (ex. chat) :
  /// purge locale + statut sessionExpired. L'appelant renvoie au login.
  Future<void> invalidateSession() async {
    await _repo.clearSession();
    _set(AuthStatus.sessionExpired, null);
  }

  AuthStatus _status = AuthStatus.unknown;
  Account? _account;

  AuthStatus get status => _status;
  Account? get account => _account;
  bool get isSignedIn =>
      _status == AuthStatus.signedIn || _status == AuthStatus.networkError;

  /// Au lancement de l'app.
  Future<void> restore() async {
    final result = await _repo.restoreSession();
    switch (result.outcome) {
      case RestoreOutcome.noToken:
        _set(AuthStatus.signedOut, null);
      case RestoreOutcome.valid:
        _set(AuthStatus.signedIn, result.account);
      case RestoreOutcome.expired:
        _set(AuthStatus.sessionExpired, null);
      case RestoreOutcome.networkError:
        _set(AuthStatus.networkError, null);
    }
  }

  /// Restauration optimiste au lancement : la présence d'un jeton sécurisé
  /// suffit à rendre l'interface utilisable. La validation serveur continue
  /// immédiatement en arrière-plan ; un 401 purge le jeton et passe l'état à
  /// [AuthStatus.sessionExpired]. Aucun écran authentifié n'est présenté sans
  /// jeton local.
  Future<void> restoreFast() async {
    final token = await _repo.currentToken();
    if (token == null || token.isEmpty) {
      _set(AuthStatus.signedOut, null);
      return;
    }

    _set(AuthStatus.networkError, null);
    unawaited(_validateRestoredSession());
  }

  Future<void> _validateRestoredSession() async {
    try {
      final account = await _repo.fetchAccount().timeout(
        const Duration(seconds: 4),
      );
      _set(AuthStatus.signedIn, account);
    } on ApiUnauthorizedException {
      _set(AuthStatus.sessionExpired, null);
    } on TimeoutException {
      // Le jeton reste conservé : l'app continue en mode dégradé.
      _set(AuthStatus.networkError, null);
    } on ApiNetworkException {
      _set(AuthStatus.networkError, null);
    } on ApiException {
      _set(AuthStatus.networkError, null);
    }
  }

  /// AUTH V2 — crée le compte (email + mot de passe), stocke le jeton, confirme
  /// via `GET /api/account`. Mêmes règles post-jeton que [verifyCode] :
  /// - erreurs métier (400/409/503) -> lèvent [ApiException] (aucun jeton écrit) ;
  /// - jeton OK mais réseau KO sur /account -> session ouverte en mode dégradé.
  ///
  /// J3 (30/11/2026) : si la session en cours est celle du compte invisible
  /// (personne entrée sans compte), on le CONVERTIT au lieu d'en créer un
  /// second : sinon le serveur répond « un compte existe déjà sur ce
  /// téléphone » à quelqu'un qui n'a ni e-mail ni mot de passe.
  Future<void> registerWithPassword(String email, String password) async {
    if (await _sessionIsGuest()) {
      await convertGuest(email, password);
      return;
    }
    await _authWithToken(
      () async => _repo.registerWithPasswordAndStore(
        email,
        password,
        installationId: await installationId(),
      ),
    );
  }

  /// `true` si la session ouverte est celle du compte invisible.
  bool get isGuest => _account?.isGuest ?? false;

  /// Entrée sans inscription (règle Apple 5.1.1(v), 20/11/2026) : ouvre la
  /// session du compte invisible de ce téléphone. Lève [ApiException] /
  /// [ApiNetworkException] ; aucun jeton écrit en cas d'échec.
  Future<void> continueAsGuest() async {
    final id = await installationId();
    if (id == null) {
      throw ApiException(
        503,
        code: 'installation_unavailable',
        message: 'Identifiant indisponible',
      );
    }
    await _authWithToken(() => _repo.guestSessionAndStore(id));
  }

  /// Crée le compte à partir du compte invisible : mêmes discussions, mêmes
  /// crédits. Lève [ApiException] (400/409/503) ou [ApiNetworkException].
  Future<void> convertGuest(String email, String password) async {
    await _repo.convertGuest(email, password);
    try {
      final account = await _repo.fetchAccount();
      _set(AuthStatus.signedIn, account);
    } on ApiNetworkException {
      // Conversion faite côté serveur : on le dit tout de suite à l'écran.
      final a = _account;
      if (a != null) {
        _set(
          AuthStatus.signedIn,
          Account(
            userId: a.userId,
            email: email.trim(),
            createdAt: a.createdAt,
            lastLoginAt: a.lastLoginAt,
          ),
        );
      }
    }
  }

  /// AUTH V2 — connexion (email + mot de passe). Voir [registerWithPassword].
  Future<void> loginWithPassword(String email, String password) =>
      _authWithToken(
        () async => _repo.loginWithPasswordAndStore(
          email,
          password,
          installationId: await installationId(),
        ),
      );

  /// Mot de passe oublié (aucune session requise).
  Future<void> requestPasswordReset(String email) =>
      _repo.requestPasswordReset(email);

  Future<void> resetPassword(String token, String password) =>
      _repo.resetPassword(token, password);

  /// Socle commun register/login/verify-code : obtient+stocke un jeton via
  /// [obtainToken], puis résout le compte. Ne touche jamais au mot de passe.
  Future<void> _authWithToken(Future<String> Function() obtainToken) async {
    await obtainToken();
    try {
      final account = await _repo.fetchAccount();
      _set(AuthStatus.signedIn, account);
    } on ApiUnauthorizedException {
      _set(AuthStatus.sessionExpired, null);
      rethrow;
    } on ApiNetworkException {
      _set(AuthStatus.networkError, null);
    }
  }

  /// GOOGLE — configuration du bouton. Jamais d'exception : toute erreur
  /// (réseau, serveur non configuré, ancienne version) -> indisponible, et le
  /// bouton reste masqué. Une configuration disponible est mise en cache.
  Future<GoogleAuthConfig> googleConfig() async {
    if (_googleIdentity == null) return GoogleAuthConfig.unavailable;
    final cached = _googleConfig;
    if (cached != null) return cached;
    try {
      final config = await _repo.googleConfig();
      if (config.available) _googleConfig = config;
      return config;
    } catch (_) {
      return GoogleAuthConfig.unavailable;
    }
  }

  /// GOOGLE — sélecteur de compte Google -> jeton d'identité -> vérification
  /// serveur -> MÊME session que l'e-mail. Lève [ApiException] (401/409/503),
  /// [ApiNetworkException], ou l'erreur du plugin (configuration).
  Future<GoogleSignInOutcome> signInWithGoogle() async {
    final identity = _googleIdentity;
    final config = await googleConfig();
    final clientId = config.serverClientId;
    if (identity == null || !config.available || clientId == null) {
      throw ApiException(
        503,
        code: 'google_unavailable',
        message: 'Connexion Google indisponible',
      );
    }
    final idToken = await identity.obtainIdToken(serverClientId: clientId);
    if (idToken == null) return GoogleSignInOutcome.cancelled;
    return _socialSignIn(
      (installation, guestBearer) => _repo.loginWithGoogleAndStore(
        idToken,
        installationId: installation,
        guestBearer: guestBearer,
      ),
    );
  }

  /// APPLE — fenêtre Apple -> jeton d'identité -> vérification serveur ->
  /// MÊME session que l'e-mail. Mêmes erreurs que Google ; 404 si la route
  /// n'est pas encore déployée.
  Future<GoogleSignInOutcome> signInWithApple() async {
    final identity = _appleIdentity;
    if (identity == null) {
      throw ApiException(
        503,
        code: 'apple_unavailable',
        message: 'Connexion Apple indisponible',
      );
    }
    final credential = await identity.obtainCredential();
    if (credential == null) return GoogleSignInOutcome.cancelled;
    return _socialSignIn(
      (installation, guestBearer) => _repo.loginWithAppleAndStore(
        credential.identityToken,
        prenom: credential.givenName,
        installationId: installation,
        guestBearer: guestBearer,
      ),
    );
  }

  /// Socle commun Google / Apple. Si la session en cours est celle du compte
  /// invisible, son jeton est transmis au serveur pour un rattachement ; si
  /// le serveur ne confirme pas ce rattachement et qu'un NOUVEAU compte est
  /// créé, [guestLeftBehind] passe à `true` (l'historique sans compte reste
  /// sur le compte sans compte de ce téléphone).
  Future<GoogleSignInOutcome> _socialSignIn(
    Future<SocialLoginResult> Function(
      String? installation,
      String? guestBearer,
    )
    login,
  ) async {
    final installation = await installationId();
    final wasGuest = await _sessionIsGuest();
    final guestBearer = wasGuest ? await _repo.currentToken() : null;
    SocialLoginResult? result;
    await _authWithToken(() async {
      result = await login(installation, guestBearer);
      return result!.token;
    });
    final r = result!;
    guestLeftBehind = wasGuest && r.isNewAccount && r.guestMerged != true;
    return r.isNewAccount
        ? GoogleSignInOutcome.newAccount
        : GoogleSignInOutcome.existingAccount;
  }

  /// `true` si la session en cours est celle du compte invisible. Relit le
  /// compte si l'état local n'est pas encore connu (démarrage hors ligne).
  Future<bool> _sessionIsGuest() async {
    final known = _account;
    if (known != null) return known.isGuest;
    final token = await _repo.currentToken();
    if (token == null || token.isEmpty) return false;
    try {
      final account = await _repo.fetchAccount().timeout(
        const Duration(seconds: 4),
      );
      return account.isGuest;
    } catch (_) {
      return false;
    }
  }

  /// LEGACY (OTP) — étape 1. Hors parcours actif (conservé pour le futur
  /// « définir un mot de passe » d'un ancien compte).
  Future<void> requestCode(String email) => _repo.requestCode(email);

  /// LEGACY (OTP) — étape 2 : vérifie le code, stocke le jeton, confirme via
  /// `GET /api/account`. Hors parcours actif.
  Future<void> verifyCode(String email, String code) =>
      _authWithToken(() => _repo.verifyCodeAndStore(email, code));

  /// B4.3 — pousse le profil onboarding vers `PATCH /api/app/profile` avec le
  /// jeton courant. Applique les mêmes règles 401 que le reste de l'auth
  /// (purge + sessionExpired). Ne clôt PAS l'onboarding : c'est l'appelant qui
  /// le fait, uniquement sur [ProfileSyncOutcome.ok].
  Future<ProfileSyncOutcome> syncProfile({
    required String guide,
    required String prenom,
    required String dateNaissance,
    String? portraitVariantId,
    String? personInMind,
    String? genre,
  }) async {
    final token = await _repo.currentToken();
    if (token == null || token.isEmpty) {
      _set(AuthStatus.signedOut, null);
      return ProfileSyncOutcome.unauthorized;
    }
    try {
      await _profileApi.patchProfile(
        token,
        guide: guide,
        prenom: prenom,
        dateNaissance: dateNaissance,
        portraitVariantId: portraitVariantId,
        prenomEnTete: (personInMind?.trim().isEmpty ?? true)
            ? null
            : personInMind!.trim(),
        genre: genre,
      );
      return ProfileSyncOutcome.ok;
    } on ApiUnauthorizedException {
      await _repo.clearSession();
      _set(AuthStatus.sessionExpired, null);
      return ProfileSyncOutcome.unauthorized;
    } on ApiNetworkException {
      return ProfileSyncOutcome.retryable;
    } on ApiException {
      return ProfileSyncOutcome.retryable;
    }
  }

  /// B10.1 — édition d'un ou plusieurs champs de profil depuis « Mon espace »
  /// (`prenom`, `date_naissance`). PATCH PARTIEL : seuls les champs non nuls
  /// sont transmis. Mêmes règles 401 que le reste de l'auth (purge +
  /// sessionExpired). N'ouvre aucune consultation, ne consomme aucun crédit.
  ///
  /// L'appelant ne met à jour l'état local QU'APRÈS un [ProfileSyncOutcome.ok]
  /// — aucune divergence local/serveur, aucun faux succès.
  Future<ProfileSyncOutcome> syncProfileFields({
    String? prenom,
    String? dateNaissance,
    String? genre,
    bool adultConfirmed = false,
  }) async {
    if (prenom == null &&
        dateNaissance == null &&
        genre == null &&
        !adultConfirmed) {
      return ProfileSyncOutcome.ok;
    }
    final token = await _repo.currentToken();
    if (token == null || token.isEmpty) {
      _set(AuthStatus.signedOut, null);
      return ProfileSyncOutcome.unauthorized;
    }
    try {
      await _profileApi.patchProfile(
        token,
        prenom: prenom,
        dateNaissance: dateNaissance,
        genre: genre,
        adultConfirmed: adultConfirmed,
      );
      return ProfileSyncOutcome.ok;
    } on ApiUnauthorizedException {
      await _repo.clearSession();
      _set(AuthStatus.sessionExpired, null);
      return ProfileSyncOutcome.unauthorized;
    } on ApiNetworkException {
      return ProfileSyncOutcome.retryable;
    } on ApiException {
      return ProfileSyncOutcome.retryable;
    }
  }

  /// Quiz de découverte -> mémoire du guide (`POST
  /// /api/app/onboarding-answers`). `true` seulement si le serveur a accepté.
  /// Jamais d'exception, jamais bloquant : sans réseau, route absente (404)
  /// ou refus, on renvoie `false` et l'onboarding continue. Un 401 ne
  /// déconnecte pas ici (le reste de l'app s'en chargera).
  Future<bool> sendOnboardingAnswers(Map<String, dynamic> payload) async {
    try {
      final token = await _repo.currentToken();
      if (token == null || token.isEmpty) return false;
      await _profileApi.postOnboardingAnswers(token, payload);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// UX-B §6/§8 — change UNIQUEMENT le conseiller préféré côté backend
  /// (`PATCH /api/app/profile { guide }`). Aucun autre champ n'est renvoyé :
  /// pas besoin de re-transmettre prénom / date de naissance. Ne consomme
  /// aucun crédit, ne crée aucune consultation (endpoint profil pur).
  ///
  /// Mêmes règles 401 que le reste de l'auth (purge + sessionExpired).
  Future<ProfileSyncOutcome> syncGuide({required String guide}) async {
    final token = await _repo.currentToken();
    if (token == null || token.isEmpty) {
      _set(AuthStatus.signedOut, null);
      return ProfileSyncOutcome.unauthorized;
    }
    try {
      await _profileApi.patchProfile(token, guide: guide);
      return ProfileSyncOutcome.ok;
    } on ApiUnauthorizedException {
      await _repo.clearSession();
      _set(AuthStatus.sessionExpired, null);
      return ProfileSyncOutcome.unauthorized;
    } on ApiNetworkException {
      return ProfileSyncOutcome.retryable;
    } on ApiException {
      return ProfileSyncOutcome.retryable;
    }
  }

  /// PROFIL MULTI-APPAREIL — récupère le profil serveur réel (prénom, date de
  /// naissance, conseiller préféré) d'un compte connecté, via
  /// `GET /api/app/profile` et le jeton courant.
  ///
  /// À appeler APRÈS un login réussi, et au démarrage quand le profil local est
  /// absent / incomplet / rattaché à un autre `userId`. Aucune consultation
  /// ouverte, aucun crédit consommé (endpoint profil pur).
  ///
  /// - 401  -> purge + `sessionExpired` (politique 401 unique) ->
  ///   [ProfileRestoreOutcome.unauthorized].
  /// - réseau / 5xx / 404 / jeton absent -> session CONSERVÉE ->
  ///   [ProfileRestoreOutcome.retryable] (l'appelant garde le profil local).
  /// - succès -> [ProfileRestoreOutcome.ok] + [AppProfile] (éventuellement
  ///   partiel).
  ///
  /// Ne touche PAS au quota / Premium / temps de consultation / historique /
  /// Billing : ces données ont leurs propres sources serveur.
  Future<ProfileRestoreResult> fetchServerProfile() async {
    final token = await _repo.currentToken();
    if (token == null || token.isEmpty) {
      return (outcome: ProfileRestoreOutcome.retryable, profile: null);
    }
    try {
      final profile = await _profileApi.getProfile(token);
      return (outcome: ProfileRestoreOutcome.ok, profile: profile);
    } on ApiUnauthorizedException {
      await _repo.clearSession();
      _set(AuthStatus.sessionExpired, null);
      return (outcome: ProfileRestoreOutcome.unauthorized, profile: null);
    } on ApiNetworkException {
      return (outcome: ProfileRestoreOutcome.retryable, profile: null);
    } on ApiException {
      return (outcome: ProfileRestoreOutcome.retryable, profile: null);
    }
  }

  Future<void> logout() async {
    // AVANT de perdre le Bearer : désenregistrer le jeton push de cet appareil
    // (best effort — ne désactive JAMAIS les autres appareils du compte).
    await _runPushUnregister();
    await _repo.logout();
    if (kIsWeb) {
      // Navigateur partagé : rien du compte précédent ne reste en attente.
      WaCodeStore.current = null;
      await _localUserData.clearWebSession();
    }
    _set(AuthStatus.signedOut, null);
  }

  /// B10 — suppression RÉELLE du compte.
  ///
  /// Ordre STRICT (aucun faux succès, aucune suppression locale prématurée) :
  ///  1. jeton courant requis ;
  ///  2. `DELETE /api/app/account` authentifié ;
  ///  3. SUR SUCCÈS SERVEUR seulement -> purge des données locales personnelles
  ///     ([LocalUserData]) + purge du jeton + état `signedOut` ;
  ///  4. SUR ÉCHEC (réseau / 5xx) -> RIEN n'est touché, session conservée,
  ///     l'appelant peut réessayer ;
  ///  5. SUR 401 -> le jeton est de toute façon mort : purge locale + état
  ///     `sessionExpired` (retour login), mais on NE prétend PAS avoir supprimé.
  Future<AccountDeletionOutcome> deleteAccount() async {
    final api = _accountApi;
    if (api == null) return AccountDeletionOutcome.unavailable;
    final token = await _repo.currentToken();
    if (token == null || token.isEmpty) {
      _set(AuthStatus.signedOut, null);
      return AccountDeletionOutcome.unauthorized;
    }
    try {
      await api.deleteAccount(token);
    } on ApiUnauthorizedException {
      await _repo.clearSession();
      _set(AuthStatus.sessionExpired, null);
      return AccountDeletionOutcome.unauthorized;
    } on ApiNetworkException {
      return AccountDeletionOutcome.retryable; // session CONSERVÉE
    } on ApiException {
      return AccountDeletionOutcome.retryable; // session CONSERVÉE
    }
    // Succès serveur confirmé -> on nettoie, dans cet ordre.
    // Désenregistrement push best-effort AVANT la purge du jeton (le serveur
    // purge de toute façon push_devices dans la transaction de suppression).
    await _runPushUnregister();
    await _localUserData.clearPersonal();
    if (kIsWeb) WaCodeStore.current = null;
    await _repo.clearSession();
    _set(AuthStatus.signedOut, null);
    return AccountDeletionOutcome.ok;
  }

  void _set(AuthStatus status, Account? account) {
    _status = status;
    _account = account;
    notifyListeners();
  }
}

/// Fournit [AuthController] à l'arbre de widgets (rebuild sur `notifyListeners`).
class AuthScope extends InheritedNotifier<AuthController> {
  const AuthScope({
    super.key,
    required AuthController controller,
    required super.child,
  }) : super(notifier: controller);

  static AuthController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AuthScope>();
    assert(scope != null, 'AuthScope introuvable dans l’arbre de widgets.');
    return scope!.notifier!;
  }

  /// Variante nullable : `null` si aucun [AuthScope] n'est présent (utile pour
  /// les écrans montés isolément dans des tests sans pile d'auth complète).
  static AuthController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AuthScope>()?.notifier;
}
