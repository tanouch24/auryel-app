import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../state/auth_controller.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/auth_fields.dart';
import '../../widgets/onboarding_scaffold.dart';
import 'email_auth_screen.dart';

/// Mot de passe oublié (09/11/2026) : le serveur envoie un lien valable
/// 30 minutes vers la version web, où l'on choisit le nouveau mot de passe.
/// La réponse est la même que l'adresse ait un compte ou non.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final TextEditingController _email = TextEditingController(
    text: widget.initialEmail,
  );
  bool _loading = false;
  bool _sent = false;
  String? _error;

  bool get _valid {
    final v = _email.text.trim();
    return v.contains('@') && v.contains('.') && v.length >= 5;
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_valid || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AuthScope.of(context).requestPasswordReset(_email.text.trim());
      if (!mounted) return;
      setState(() {
        _loading = false;
        _sent = true;
      });
    } on ApiException catch (e) {
      _fail(
        e.statusCode == 429
            ? 'Trop de demandes. Patiente un peu avant de réessayer.'
            : e.statusCode == 400
            ? 'Adresse email invalide.'
            : 'Service temporairement indisponible. Réessaie.',
      );
    } on ApiNetworkException {
      _fail('Connexion impossible. Vérifie ta connexion et réessaie.');
    } catch (_) {
      _fail('Une erreur est survenue. Réessaie.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return OnboardingScaffold(
        key: const Key('forgot-sent'),
        step: 1,
        totalSteps: 1,
        showProgress: false,
        title: 'Regarde tes e-mails',
        subtitle:
            'Si un compte existe avec cette adresse, un e-mail vient de '
            'partir. Le lien est valable 30 minutes. Pense à regarder dans '
            'les indésirables.',
        ctaLabel: 'Retour à la connexion',
        onCta: () => Navigator.of(context).pop(),
        child: const SizedBox.shrink(),
      );
    }
    return OnboardingScaffold(
      step: 1,
      totalSteps: 1,
      showProgress: false,
      title: 'Mot de passe oublié',
      subtitle:
          'Indique ton adresse : nous t’envoyons un lien pour choisir un '
          'nouveau mot de passe.',
      ctaLabel: _loading ? 'Envoi…' : 'Recevoir le lien',
      ctaEnabled: _valid && !_loading,
      onCta: _submit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthEmailField(
            controller: _email,
            enabled: !_loading,
            onChanged: () => setState(() => _error = null),
            onSubmitted: _submit,
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(
              _error!,
              key: const Key('forgot-error'),
              style: AuryelText.body(
                fontSize: 12.5,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Ouvert par le lien de l'e-mail (version web, `?reset=…`).
class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key, required this.token});

  final String token;

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final FocusNode _confirmFocus = FocusNode();
  bool _obscure = true;
  bool _loading = false;
  bool _done = false;
  String? _error;

  bool get _valid =>
      _password.text.length >= 8 && _password.text == _confirm.text;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (_password.text.length < 8) {
      setState(() => _error = 'Au moins 8 caractères.');
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _error = 'Les deux mots de passe sont différents.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AuthScope.of(context).resetPassword(widget.token, _password.text);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _done = true;
      });
    } on ApiException catch (e) {
      _fail(
        e.code == 'invalid_or_expired'
            ? 'Ce lien n’est plus valable. Demande un nouvel e-mail.'
            : e.code == 'weak_password'
            ? 'Au moins 8 caractères.'
            : e.statusCode == 429
            ? 'Trop de tentatives. Patiente un peu avant de réessayer.'
            : 'Service temporairement indisponible. Réessaie.',
      );
    } on ApiNetworkException {
      _fail('Connexion impossible. Vérifie ta connexion et réessaie.');
    } catch (_) {
      _fail('Une erreur est survenue. Réessaie.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message;
    });
  }

  void _goLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return OnboardingScaffold(
        key: const Key('reset-done'),
        step: 1,
        totalSteps: 1,
        showBack: false,
        showProgress: false,
        title: 'Mot de passe changé',
        subtitle:
            'Connecte-toi avec ton nouveau mot de passe, ici ou dans '
            'l’application.',
        ctaLabel: 'Me connecter',
        onCta: _goLogin,
        child: const SizedBox.shrink(),
      );
    }
    return OnboardingScaffold(
      step: 1,
      totalSteps: 1,
      showBack: false,
      showProgress: false,
      title: 'Nouveau mot de passe',
      subtitle: 'Choisis un mot de passe d’au moins 8 caractères.',
      ctaLabel: _loading ? 'Un instant…' : 'Enregistrer',
      ctaEnabled: _valid && !_loading,
      onCta: _submit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthPasswordField(
            key: const Key('reset-password'),
            controller: _password,
            enabled: !_loading,
            obscure: _obscure,
            newPassword: true,
            onToggleObscure: () => setState(() => _obscure = !_obscure),
            onChanged: () => setState(() => _error = null),
            onSubmitted: _confirmFocus.requestFocus,
          ),
          const SizedBox(height: 22),
          AuthPasswordField(
            key: const Key('reset-confirm'),
            controller: _confirm,
            focusNode: _confirmFocus,
            enabled: !_loading,
            obscure: _obscure,
            newPassword: true,
            onToggleObscure: () => setState(() => _obscure = !_obscure),
            onChanged: () => setState(() => _error = null),
            onSubmitted: _submit,
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(
              _error!,
              key: const Key('reset-error'),
              style: AuryelText.body(
                fontSize: 12.5,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
          const SizedBox(height: 18),
          AuthSecondaryLink(
            label: 'Recevoir un nouveau lien',
            onTap: _loading
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ForgotPasswordScreen(),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
