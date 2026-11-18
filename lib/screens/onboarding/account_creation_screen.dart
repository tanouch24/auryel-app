import '../../analytics/journey.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/gender_prefs.dart';
import '../auryel_experience_screen.dart';

import '../../api/api_client.dart';
import '../../data/birth_date_parser.dart';
import '../../state/auryel_state.dart';
import '../../state/auth_controller.dart';
import '../../state/consultation_controller.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/advisors_carousel.dart';
import '../../widgets/auth_fields.dart';
import '../../widgets/google_sign_in_button.dart';
import '../../widgets/partner_code_field.dart';
import '../../state/post_login.dart';
import '../adult_gate.dart';
import '../../widgets/onboarding_scaffold.dart';
import 'meta_consent_onboarding_screen.dart';
import 'wake_onboarding_screen.dart';
import 'email_auth_screen.dart';
import '../wake_after_screen.dart';
import '../../config/app_mode.dart';

/// Étape 5/5 — création de compte AUTH V2 : email + mot de passe, AUCUN code OTP.
///
/// Succès `POST /api/app/auth/register` -> jeton stocké (comme avant) ->
/// `PATCH /api/app/profile` (guide révélé + prénom + date issus de l'onboarding)
/// -> clôture locale puis première consultation. Aucun guide de repli n'est
/// choisi si l'attribution révélée manque.
///
/// Google : bouton « Continuer avec Google » au-dessus du formulaire, affiché
/// seulement si le serveur l'annonce (cf. docs/auth/GOOGLE_SIGN_IN_SETUP.md).
/// Apple : lot séparé.
class AccountCreationScreen extends StatefulWidget {
  const AccountCreationScreen({super.key, this.returnToAssignment = false});

  /// Le Lot 4 doit créer le compte avant l'écriture de l'attribution, sans
  /// clôturer l'onboarding. Le parcours historique conserve son comportement
  /// par défaut.
  final bool returnToAssignment;

  @override
  State<AccountCreationScreen> createState() => _AccountCreationScreenState();
}

enum AccountCreationResult { created, existingAccount }

enum _Phase { form, syncing, syncRetry, syncBlocked }

class _AccountCreationScreenState extends State<AccountCreationScreen> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _passwordFocus = FocusNode();
  final _partnerCodeCtrl = TextEditingController();

  /// Champ « code partenaire » replié par défaut.
  bool _partnerCodeOpen = false;

  _Phase _phase = _Phase.form;
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  /// `true` sur 409 email_taken -> on propose « Se connecter ».
  bool _emailTaken = false;

  static const _minPassword = 8;
  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  bool get _formValid =>
      _emailRe.hasMatch(_emailCtrl.text.trim()) &&
      _passwordCtrl.text.length >= _minPassword;

  @override
  void initState() {
    super.initState();
    Journey.step('creation_compte', 22);
    // Session déjà ouverte (ex. « Continuer avec Google » depuis l'écran de
    // connexion, compte neuf) : pas de formulaire, on envoie directement le
    // profil de l'inscription à ce compte.
    if (widget.returnToAssignment) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (AuthScope.maybeOf(context)?.isSignedIn ?? false) _runSync();
      });
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _passwordFocus.dispose();
    _partnerCodeCtrl.dispose();
    super.dispose();
  }

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Future<void> _register() async {
    if (!_formValid || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _emailTaken = false;
    });
    final auth = AuthScope.of(context);
    final password = _passwordCtrl.text;
    try {
      await auth.registerWithPassword(_emailCtrl.text.trim(), password);
      _passwordCtrl.clear(); // le mot de passe n'est plus nécessaire
    } on ApiUnauthorizedException {
      return _failForm('Une erreur est survenue. Réessaie.');
    } on ApiException catch (e) {
      if (e.statusCode == 400 && e.code == 'invalid_email') {
        return _failForm('Adresse email invalide.');
      }
      if (e.statusCode == 400 && e.code == 'weak_password') {
        return _failForm(
          'Le mot de passe doit contenir au moins 8 caractères.',
        );
      }
      if (e.statusCode == 409 && e.code == 'email_taken') {
        return _failForm(
          'Un compte existe déjà avec cette adresse email.',
          emailTaken: true,
        );
      }
      if (e.statusCode == 409 && e.code == 'installation_already_registered') {
        return _failForm(
          'Un compte existe déjà sur ce téléphone. Connecte-toi avec ce compte.',
          emailTaken: true,
        );
      }
      if (e.statusCode == 429) {
        return _failForm(
          'Trop de tentatives. Patiente quelques minutes avant de réessayer.',
        );
      }
      if (e.statusCode == 503) {
        return _failForm(
          'Service temporairement indisponible. Réessaie dans '
          'quelques instants.',
        );
      }
      return _failForm('Création impossible pour le moment. Réessaie.');
    } on ApiNetworkException {
      return _failForm(
        'Connexion impossible. Vérifie ta connexion et réessaie.',
      );
    } catch (_) {
      return _failForm('Une erreur est survenue. Réessaie.');
    }
    // Authentifié -> synchro du profil onboarding.
    await _runSync();
  }

  /// Identique à l'ancien flux OTP : PATCH profil, puis clôture d'onboarding
  /// UNIQUEMENT sur succès. Rejouable si réseau/5xx, bloquant si donnée locale
  /// manquante (edge — l'onboarding remplit tout avant l'étape 5).
  Future<void> _runSync() async {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.syncing;
      _busy = true;
      _error = null;
    });
    final auth = AuthScope.of(context);
    final state = AuryelStateScope.of(context);

    // Le guide est déjà révélé dans le flux actuel : ne jamais le remplacer
    // silencieusement par un conseiller de repli.
    final advisor = advisorByNameOrNull(state.selectedAdvisor);
    final prenom = (state.firstName ?? '').trim();
    final birth = state.birthDate;
    if (advisor == null || prenom.isEmpty || birth == null) {
      return _failSync(
        _Phase.syncBlocked,
        'Ton profil d’onboarding est incomplet. Reviens en arrière pour le '
        'compléter avant de continuer.',
      );
    }
    // Garde-fou 18+ (filet — la règle est déjà appliquée à l'étape 2). Une
    // date < 18 ans ne doit jamais aboutir à un profil synchronisé.
    if (!meetsMinimumAge(birth)) {
      return _failSync(_Phase.syncBlocked, kMinimumAgeMessage);
    }

    final outcome = await auth.syncProfile(
      guide: advisor.guideKey,
      prenom: prenom,
      dateNaissance: _isoDate(birth),
      portraitVariantId: state.portraitVariantId,
      personInMind: state.profileSignals.personInMind,
      genre: await GenderPrefs.load(),
    );
    if (!mounted) return;

    switch (outcome) {
      case ProfileSyncOutcome.ok:
        await _applyPartnerCode(auth);
        if (!mounted) return;
        if (widget.returnToAssignment) {
          await state.completeOnboarding(userId: auth.account?.userId);
          if (!mounted) return;
          Navigator.of(context).pop(AccountCreationResult.created);
          return;
        }
        // Le parcours d'inscription rejoint directement l'expérience et
        // contourne le SplashScreen. Synchroniser ici le portefeuille temps
        // afin que la Home affiche immédiatement la bienvenue serveur
        // (1200 s pour un compte neuf), au lieu de son état initial à zéro.
        await ConsultationScope.maybeOf(context)?.refresh();
        if (!mounted) return;
        // Compte créé + profil synchronisé : on clôt l'onboarding local, puis
        // on suit le parcours court : Réveil -> Notifications -> découverte.
        await state.completeOnboarding(userId: auth.account?.userId);
        if (!mounted) return;
        // Web : ni Réveil ni notifications -> accord à la mesure Meta (une
        // fois, rien de pré-coché), puis découverte directe.
        if (kIsWeb) {
          await MetaConsentOnboardingScreen.maybeShowOnce(
            context,
            afterSignup: true,
          );
          if (!mounted) return;
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const AuryelExperienceScreen()),
            (route) => false,
          );
          return;
        }
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            settings: const RouteSettings(
              name: WakeAfterScreen.onboardingRouteName,
            ),
            builder: (_) => const WakeOnboardingScreen(),
          ),
          (route) => false,
        );
      case ProfileSyncOutcome.unauthorized:
        if (widget.returnToAssignment) {
          _failSync(
            _Phase.syncRetry,
            coachText('Reconnecte-toi pour rencontrer ton guide.'),
          );
          final loggedIn = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => const EmailAuthScreen(returnToOnboarding: true),
            ),
          );
          if (mounted && loggedIn == true) {
            Navigator.of(context).pop(AccountCreationResult.existingAccount);
          }
        } else {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
            (route) => false,
          );
        }
      case ProfileSyncOutcome.retryable:
        _failSync(
          _Phase.syncRetry,
          'La synchronisation de ton profil a échoué. Vérifie ta connexion '
          'puis réessaie.',
        );
    }
  }

  /// Code partenaire saisi dans le formulaire : envoyé une fois le compte
  /// créé. Ne bloque jamais l'inscription ; un refus renvoie vers le Profil.
  Future<void> _applyPartnerCode(AuthController auth) async {
    final code = normalizePartnerCode(_partnerCodeCtrl.text);
    final api = auth.rewardsApi;
    if (code == null || api == null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    String message;
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) return;
      final result = await api.applyReferralCode(token, code);
      message = partnerCodeSuccessMessage(result.code);
    } catch (e) {
      message =
          '${partnerCodeErrorMessage(e)} Tu peux le saisir dans Profil, '
          'avant ton premier achat.';
    }
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  void _failForm(String message, {bool emailTaken = false}) {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.form;
      _busy = false;
      _error = message;
      _emailTaken = emailTaken;
    });
  }

  void _failSync(_Phase phase, String message) {
    if (!mounted) return;
    setState(() {
      _phase = phase;
      _busy = false;
      _error = message;
    });
  }

  Future<void> _goLogin() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const EmailAuthScreen(returnToOnboarding: true),
      ),
    );
    if (!mounted || !widget.returnToAssignment) return;
    if (result == true) {
      Navigator.of(context).pop(AccountCreationResult.existingAccount);
      return;
    }
    // Compte Google NEUF ouvert depuis « J'ai déjà un compte » : on envoie
    // le profil de l'inscription.
    if (AuthScope.of(context).isSignedIn) await _runSync();
  }

  /// « Continuer avec Google ». Compte neuf -> même synchro que l'e-mail
  /// (profil d'inscription, garde-fou 18+). Compte existant -> son profil
  /// serveur fait autorité ; s'il n'a pas encore de guide, on lui envoie le
  /// profil de l'inscription.
  Future<void> _onGoogleSignedIn(GoogleSignInOutcome outcome) async {
    if (outcome == GoogleSignInOutcome.newAccount) {
      await _runSync();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await finishExistingAccountLogin(
      auth: AuthScope.of(context),
      state: AuryelStateScope.of(context),
      consultation: ConsultationScope.maybeOf(context),
      forOnboarding: true,
    );
    if (!mounted) return;
    switch (result) {
      case PostLoginOutcome.ready:
        if (widget.returnToAssignment) {
          Navigator.of(context).pop(AccountCreationResult.existingAccount);
        } else {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const AdultGate()),
            (route) => false,
          );
        }
      case PostLoginOutcome.guideMissing:
        await _runSync();
      case PostLoginOutcome.unauthorized:
        _failForm('Une erreur est survenue. Réessaie.');
    }
  }

  // --- CTA selon la phase ------------------------------------------------
  String get _ctaLabel {
    switch (_phase) {
      case _Phase.form:
        return _busy
            ? 'Création…'
            : widget.returnToAssignment
            ? 'Créer mon espace'
            : 'Créer mon compte';
      case _Phase.syncing:
        return 'Synchronisation…';
      case _Phase.syncRetry:
        return 'Réessayer';
      case _Phase.syncBlocked:
        return 'Revenir en arrière';
    }
  }

  bool get _ctaEnabled {
    switch (_phase) {
      case _Phase.form:
        return _formValid && !_busy;
      case _Phase.syncing:
        return false;
      case _Phase.syncRetry:
      case _Phase.syncBlocked:
        return true;
    }
  }

  void _onCta() {
    switch (_phase) {
      case _Phase.form:
        _register();
      case _Phase.syncing:
        break;
      case _Phase.syncRetry:
        _runSync();
      case _Phase.syncBlocked:
        Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Quiz de découverte : le guide est déjà connu, on le nomme.
    final state = AuryelStateScope.of(context);
    final quizGuide = state.quizAnswers != null && state.guideRevealed
        ? advisorByNameOrNull(state.selectedAdvisor)?.name
        : null;
    return OnboardingScaffold(
      step: 3,
      totalSteps: 6,
      showProgress: !widget.returnToAssignment,
      onBack: widget.returnToAssignment
          ? () async {
              await AuryelStateScope.of(context).setOnboardingStep('revealed');
              if (context.mounted) Navigator.of(context).pop();
            }
          : null,
      title: widget.returnToAssignment
          ? (quizGuide == null
                ? coachText('Crée ton espace pour rencontrer ton guide.')
                : 'Crée ton espace pour retrouver $quizGuide.')
          : 'Ton compte',
      subtitle: widget.returnToAssignment
          ? coachText(
              'Ton guide se souviendra de toi et du fil de ton histoire, à chaque retour.',
            )
          : coachText('Pour retrouver ton guide et tes échanges.'),
      ctaLabel: _ctaLabel,
      ctaEnabled: _ctaEnabled,
      onCta: _onCta,
      child: _phase == _Phase.form ? _formBody() : _statusBody(),
    );
  }

  Widget _formBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GoogleSignInButton(
          enabled: !_busy,
          onSignedIn: _onGoogleSignedIn,
          onError: (m) => _failForm(m),
        ),
        AuthEmailField(
          controller: _emailCtrl,
          enabled: !_busy,
          onChanged: () => setState(() => _error = null),
          onSubmitted: _passwordFocus.requestFocus,
        ),
        const SizedBox(height: 22),
        AuthPasswordField(
          controller: _passwordCtrl,
          focusNode: _passwordFocus,
          enabled: !_busy,
          obscure: _obscure,
          newPassword: true,
          onToggleObscure: () => setState(() => _obscure = !_obscure),
          onChanged: () => setState(() => _error = null),
          onSubmitted: _register,
        ),
        const SizedBox(height: 8),
        Text(
          'Au moins 8 caractères.',
          style: AuryelText.body(fontSize: 11.5, color: AuryelColors.textMuted),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(
            _error!,
            style: AuryelText.body(
              fontSize: 12.5,
              color: AuryelColors.goldLight,
            ),
          ),
        ],
        const SizedBox(height: 14),
        AuthSecondaryLink(
          label: _emailTaken ? 'Se connecter' : 'J’ai déjà un compte',
          onTap: _busy ? null : _goLogin,
        ),
        if (_partnerCodeOpen)
          PartnerCodeInput(
            key: const Key('onboarding-partner-code'),
            controller: _partnerCodeCtrl,
            enabled: !_busy,
          )
        else
          AuthSecondaryLink(
            key: const Key('onboarding-partner-code-link'),
            label: 'Tu as un code partenaire ?',
            onTap: _busy ? null : () => setState(() => _partnerCodeOpen = true),
          ),
      ],
    );
  }

  Widget _statusBody() {
    final syncing = _phase == _Phase.syncing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (syncing) ...[
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AuryelColors.gold,
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                syncing
                    ? 'On prépare ton espace…'
                    : 'On n’a pas pu finaliser ton profil.',
                style: AuryelText.body(
                  fontSize: 14,
                  color: AuryelColors.textCream,
                ),
              ),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(
            _error!,
            style: AuryelText.body(
              fontSize: 12.5,
              color: AuryelColors.goldLight,
            ),
          ),
        ],
      ],
    );
  }
}
