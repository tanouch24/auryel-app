import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../state/auryel_state.dart';
import '../../state/auth_controller.dart';
import '../../state/consultation_controller.dart';
import '../../state/profile_restore.dart';
import '../../state/session_profile_gate.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/auth_fields.dart';
import '../adult_gate.dart';
import '../../widgets/onboarding_scaffold.dart';
import 'first_name_screen.dart';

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
  const EmailAuthScreen({super.key, this.returnToOnboarding = false});

  final bool returnToOnboarding;

  @override
  State<EmailAuthScreen> createState() => _EmailAuthScreenState();
}

class _EmailAuthScreenState extends State<EmailAuthScreen> {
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
    final state = AuryelStateScope.of(context);
    setState(() {
      _loading = true;
      _error = null;
      _needsPasswordSetup = false;
    });
    try {
      await auth.loginWithPassword(_emailCtrl.text.trim(), _passwordCtrl.text);
      _passwordCtrl.clear(); // le mot de passe n'est plus nécessaire
      if (!mounted) return;
      // CHANGEMENT DE COMPTE : si un AUTRE utilisateur se connecte sur cet
      // appareil (userId authentifié ≠ userId local), on efface l'identité
      // locale de l'utilisateur précédent (prénom / conseiller / DOB) — jamais
      // affichée au nouvel utilisateur. Même utilisateur -> on conserve.
      final newUserId = auth.account?.userId;
      final accountChanged = SessionProfileGate.mustForgetLocalIdentity(
        accountUserId: newUserId ?? '',
        localUserId: state.userId,
      );
      if (accountChanged) {
        await state.forgetLocalIdentity();
        if (!mounted) return;
      }

      // AUDIT ABONNEMENT — un statut Premium/quota d'un compte PRÉCÉDENT ne
      // doit jamais fuiter vers celui qui vient de se connecter. Un vrai
      // changement de compte vide d'abord tout état connu (comme
      // `forgetLocalIdentity` le fait déjà pour le profil) ; dans tous les
      // cas, on relance un resync pour le compte qui vient de s'authentifier
      // — même logique que `SplashScreen._boot` (lecture seule, non bloquant :
      // ne retarde jamais l'entrée dans l'app, les écrans consommateurs sont
      // tous réactifs à `ConsultationController`).
      final consultation = ConsultationScope.maybeOf(context);
      if (accountChanged) consultation?.reset();
      unawaited(consultation?.refreshAll());

      // MULTI-APPAREIL — récupère le profil serveur réel (prénom / date de
      // naissance / conseiller). Sur 401 : session déjà purgée -> retour login.
      // Sur réseau KO / 5xx / 404 : session CONSERVÉE, on garde ce qu'on a
      // (profil local du même compte, ou vide honnête après un changement de
      // compte) — jamais les données de l'ancien compte.
      final restore = await auth.fetchServerProfile();
      if (!mounted) return;
      if (restore.outcome == ProfileRestoreOutcome.unauthorized) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
          (route) => false,
        );
        return;
      }
      final profile = restore.profile;
      if (widget.returnToOnboarding) {
        if (profile == null ||
            !await applyExistingAccountForOnboarding(state, profile)) {
          _fail('Le guide de ton compte n’a pas pu être confirmé. Réessaie.');
          return;
        }
      } else if (profile != null) {
        await applyServerProfileToState(state, profile);
        if (!mounted) return;
      }

      await state.completeOnboarding(userId: newUserId);
      if (!mounted) return;
      if (widget.returnToOnboarding) {
        Navigator.of(context).pop(true);
        return;
      }
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AdultGate()),
        (route) => false,
      );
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

  void _fail(String message, {bool needsPasswordSetup = false}) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message;
      _needsPasswordSetup = needsPasswordSetup;
    });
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

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 5,
      totalSteps: 5,
      showProgress: !widget.returnToOnboarding,
      title: widget.returnToOnboarding ? 'Retrouve ton guide.' : 'Bon retour',
      subtitle: widget.returnToOnboarding
          ? 'Connecte-toi pour retrouver ton guide et continuer.'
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
          AuthEmailField(
            controller: _emailCtrl,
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
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'La définition d’un mot de passe pour les anciens comptes '
                      'arrive très bientôt.',
                    ),
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 18),
          AuthSecondaryLink(
            label: 'Créer un compte',
            onTap: _loading ? null : _goCreateAccount,
          ),
        ],
      ),
    );
  }
}
