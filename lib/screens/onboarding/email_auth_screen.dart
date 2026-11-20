import '../../analytics/journey.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../state/auryel_state.dart';
import '../../state/auth_controller.dart';
import '../../state/consultation_controller.dart';
import '../../state/post_login.dart';
import '../../state/session_profile_gate.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/auth_fields.dart';
import '../../widgets/google_sign_in_button.dart';
import '../adult_gate.dart';
import '../../widgets/onboarding_scaffold.dart';
import 'first_name_screen.dart';
import 'password_reset_screens.dart';
import '../../config/app_mode.dart';

/// Connexion AUTH V2 — email + mot de passe, AUCUN code OTP.
///
/// Écran de retour : splash (session absente / expirée), déconnexion, 401
/// rencontré en cours d'usage, ou lien « J'ai déjà un compte » depuis la
/// création. En cas de succès : jeton stocké (comme avant), onboarding local
/// marqué terminé, entrée dans l'app.
///
/// Cas legacy : un ancien compte créé par code OTP n'a pas encore de mot de
/// passe -> le backend répond 409 `password_not_set`. On l'explique sans jargon
/// et on propose un SEAM « Définir mon mot de passe » — l'endpoint public
/// correspondant n'existe pas encore côté backend (cf. rapport). On ne relance
/// JAMAIS l'OTP en douce.
class EmailAuthScreen extends StatefulWidget {
  const EmailAuthScreen({
    super.key,
    this.returnToOnboarding = false,
    this.notice,
  });

  final bool returnToOnboarding;

  /// Consigne mise en avant en haut (web : arrivée par « Ouvrir dans
  /// Safari », le compte a été créé dans WhatsApp).
  final String? notice;

  @override
  State<EmailAuthScreen> createState() => _EmailAuthScreenState();
}

class _EmailAuthScreenState extends State<EmailAuthScreen> {
  @override
  void initState() {
    super.initState();
    Journey.step('email', 23);
  }

  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _passwordFocus = FocusNode();

  bool _obscure = true;
  bool _loading = false;
  String? _error;
  bool _needsPasswordSetup = false;

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  bool get _formValid =>
      _emailRe.hasMatch(_emailCtrl.text.trim()) &&
      _passwordCtrl.text.isNotEmpty;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formValid || _loading) return;
    FocusScope.of(context).unfocus();
    final auth = AuthScope.of(context);
    setState(() {
      _loading = true;
      _error = null;
      _needsPasswordSetup = false;
    });
    try {
      await auth.loginWithPassword(_emailCtrl.text.trim(), _passwordCtrl.text);
      _passwordCtrl.clear(); // le mot de passe n'est plus nécessaire
      if (!mounted) return;
      await _afterExistingAccountLogin();
    } on ApiUnauthorizedException {
      _fail('Email ou mot de passe incorrect.');
    } on ApiException catch (e) {
      if (e.statusCode == 409 && e.code == 'password_not_set') {
        _passwordCtrl.clear();
        _fail(
          'Ton compte Auryel existe déjà, mais aucun mot de passe n’y est '
          'encore associé.',
          needsPasswordSetup: true,
        );
      } else if (e.statusCode == 429) {
        _fail(
          'Trop de tentatives. Patiente quelques minutes avant de réessayer.',
        );
      } else if (e.statusCode == 503) {
        _fail(
          'Service temporairement indisponible. Réessaie dans quelques '
          'instants.',
        );
      } else {
        _fail('Connexion impossible pour le moment. Réessaie.');
      }
    } on ApiNetworkException {
      _fail('Connexion impossible. Vérifie ta connexion et réessaie.');
    } catch (_) {
      _fail('Une erreur est survenue. Réessaie.');
    }
  }

  /// Suite commune e-mail / Google pour un compte EXISTANT : changement de
  /// compte, resynchro, profil serveur réel (multi-appareil), clôture locale.
  /// Sur 401 : session déjà purgée -> retour connexion. Réseau KO / 5xx :
  /// session CONSERVÉE, jamais les données de l'ancien compte.
  Future<void> _afterExistingAccountLogin() async {
    final outcome = await finishExistingAccountLogin(
      auth: AuthScope.of(context),
      state: AuryelStateScope.of(context),
      consultation: ConsultationScope.maybeOf(context),
      forOnboarding: widget.returnToOnboarding,
    );
    if (!mounted) return;
    switch (outcome) {
      case PostLoginOutcome.unauthorized:
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
          (route) => false,
        );
      case PostLoginOutcome.guideMissing:
        // Compte créé puis abandonné (aucun guide) : session gardée, retour à
        // l'étape compte qui relance la synchro du profil d'inscription.
        Navigator.of(context).pop(false);
      case PostLoginOutcome.ready:
        if (widget.returnToOnboarding) {
          Navigator.of(context).pop(true);
          return;
        }
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AdultGate()),
          (route) => false,
        );
    }
  }

  /// « Continuer avec Google » depuis la connexion. Compte existant -> même
  /// suite que l'e-mail. Compte NEUF (aucun profil) -> l'inscription courte
  /// (prénom + date, 18+, accord IA) ; la session est gardée et le profil est
  /// envoyé à l'étape compte.
  Future<void> _onGoogleSignedIn(GoogleSignInOutcome outcome) async {
    if (outcome == GoogleSignInOutcome.existingAccount) {
      setState(() => _loading = true);
      await _afterExistingAccountLogin();
      return;
    }
    final auth = AuthScope.of(context);
    final state = AuryelStateScope.of(context);
    if (SessionProfileGate.mustForgetLocalIdentity(
      accountUserId: auth.account?.userId ?? '',
      localUserId: state.userId,
    )) {
      await state.forgetLocalIdentity();
    }
    if (!mounted) return;
    ConsultationScope.maybeOf(context)?.reset();
    if (widget.returnToOnboarding) {
      // Déjà dans l'inscription : l'étape compte enverra le profil local.
      Navigator.of(context).pop(false);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const FirstNameScreen()),
      (route) => false,
    );
  }

  void _fail(String message, {bool needsPasswordSetup = false}) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message;
      _needsPasswordSetup = needsPasswordSetup;
    });
  }

  /// Lien par e-mail (aussi pour un ancien compte sans mot de passe).
  void _openForgot() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ForgotPasswordScreen(initialEmail: _emailCtrl.text.trim()),
      ),
    );
  }

  void _goCreateAccount() {
    if (widget.returnToOnboarding) {
      Navigator.of(context).pop(false);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const FirstNameScreen()),
      (route) => false,
    );
  }

  Future<void> _continuerSansCompte() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final auth = AuthScope.of(context);
    try {
      await auth.continueAsGuest();
    } on ApiNetworkException {
      return _fail('Pas de connexion. Vérifie ton réseau et réessaie.');
    } on Object {
      return _fail('Un souci de notre côté. Réessaie dans un instant.');
    }
    if (!mounted) return;
    final state = AuryelStateScope.of(context);
    if (SessionProfileGate.mustForgetLocalIdentity(
      accountUserId: auth.account?.userId ?? '',
      localUserId: state.userId,
    )) {
      await state.forgetLocalIdentity();
    }
    if (!mounted) return;
    ConsultationScope.maybeOf(context)?.reset();
    // L'âge est vérifié par AdultGate (autorité serveur), comme au retour
    // d'une connexion.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AdultGate()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 5,
      totalSteps: 5,
      showProgress: !widget.returnToOnboarding,
      title: widget.returnToOnboarding
          ? coachText('Retrouve ton guide.')
          : 'Bon retour',
      subtitle: widget.returnToOnboarding
          ? coachText('Connecte-toi pour retrouver ton guide et continuer.')
          : 'Connecte-toi avec ton email et ton mot de passe.',
      ctaLabel: _loading
          ? 'Connexion…'
          : widget.returnToOnboarding
          ? 'Se connecter et continuer'
          : 'Se connecter',
      ctaEnabled: _formValid && !_loading,
      onCta: _submit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.notice != null)
            Container(
              key: const Key('email-auth-notice'),
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AuryelColors.glassSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AuryelColors.goldLight),
              ),
              child: Text(
                widget.notice!,
                style: AuryelText.body(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          GoogleSignInButton(
            enabled: !_loading,
            onSignedIn: _onGoogleSignedIn,
            onError: (m) => _fail(m),
          ),
          AuthEmailField(
            controller: _emailCtrl,
            // 12/11/2026 : pas de clavier d'office, il cachait « Créer un
            // compte » (après déconnexion, on croyait ne pas pouvoir).
            autofocus: false,
            enabled: !_loading,
            onChanged: () => setState(() => _error = null),
            onSubmitted: _passwordFocus.requestFocus,
          ),
          const SizedBox(height: 22),
          AuthPasswordField(
            controller: _passwordCtrl,
            focusNode: _passwordFocus,
            enabled: !_loading,
            obscure: _obscure,
            newPassword: false,
            onToggleObscure: () => setState(() => _obscure = !_obscure),
            onChanged: () => setState(() => _error = null),
            onSubmitted: _submit,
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
          if (_needsPasswordSetup) ...[
            const SizedBox(height: 12),
            AuthSecondaryLink(
              label: 'Définir mon mot de passe',
              onTap: _openForgot,
            ),
          ],
          const SizedBox(height: 12),
          AuthSecondaryLink(
            key: const Key('email-auth-forgot'),
            label: 'Mot de passe oublié ?',
            onTap: _loading ? null : _openForgot,
          ),
          const SizedBox(height: 6),
          AuthSecondaryLink(
            label: 'Créer un compte',
            onTap: _loading ? null : _goCreateAccount,
          ),
          // iPhone (20/11/2026, règle Apple 5.1.1(v)) : l'appli reste
          // utilisable sans compte, avec le compte invisible du téléphone.
          // Seulement après l'entrée (case 18 ans, guide) déjà faite ici.
          if (entreeSansCompte &&
              !widget.returnToOnboarding &&
              AuryelStateScope.of(context).onboardingCompleted) ...[
            const SizedBox(height: 6),
            AuthSecondaryLink(
              key: const Key('email-auth-sans-compte'),
              label: 'Continuer sans compte',
              onTap: _loading ? null : _continuerSansCompte,
            ),
          ],
        ],
      ),
    );
  }
}

/// Web, arrivée par « Ouvrir dans Safari » : le compte existe déjà.
const String kSafariLoginNotice =
    'Te voilà dans Safari. Connecte-toi avec ton e-mail et ton mot de '
    'passe.';
